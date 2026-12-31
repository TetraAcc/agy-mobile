"""Controlled self-update service for AGY Node Agent."""

from __future__ import annotations

import asyncio
import base64
import hashlib
import os
import re
import subprocess
import sys
import tempfile
import time
from collections.abc import Callable
from pathlib import Path

import httpx

from agy_hub import __version__
from agy_hub.common.schemas import NodeUpdateApplyResponse, NodeUpdateStatusResponse

_VERSION_RE = re.compile(r'__version__\s*=\s*["\']([^"\']+)["\']')
_TRANSIENT_GIT_NET_KEYWORDS = (
    "connection was reset",
    "connection reset",
    "recv failure",
    "unexpected eof",
    "early eof",
    "ssl",
    "tls",
    "http/2",
    "http2",
    "curl 56",
    "curl 35",
    "curl 28",
    "curl 52",
    "timed out",
    "timeout",
    "unable to access",
    "could not resolve",
    "empty reply",
)


def _default_repo_dir() -> Path:
    # server/agy_hub/agent/updater.py -> repo root is 4 levels up
    return Path(__file__).resolve().parents[3]


def _sha256_file(path: Path) -> str:
    if not path.is_file():
        return ""
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _read_disk_version(repo_dir: Path) -> str:
    init_py = repo_dir / "server" / "agy_hub" / "__init__.py"
    if not init_py.is_file():
        return __version__
    try:
        text = init_py.read_text(encoding="utf-8", errors="replace")
        m = _VERSION_RE.search(text)
        if m:
            return m.group(1).strip()
    except Exception:
        pass
    return __version__


def _build_portable_update_ps_script(
    *,
    zip_path: Path,
    app_dir: Path,
    agent_exe: Path,
    kill_processes: bool = True,
    relaunch_agent: bool = True,
    parent_pid: int | None = None,
) -> str:
    """Build PowerShell script for atomic portable ZIP extraction and safe restart."""

    def _esc(val: Path) -> str:
        return str(val).replace("'", "''")

    log_setup = (
        "$logDir = Join-Path $env:APPDATA 'TetraSync\\logs'\n"
        "$logFile = Join-Path $logDir 'updater.log'\n"
        "function Write-UpdaterLog([string]$msg) {\n"
        "  try {\n"
        "    New-Item -ItemType Directory -Force -Path $logDir | Out-Null\n"
        "    Add-Content -Path $logFile -Value ('[' + (Get-Date -Format 's') + '] ' + $msg) -Encoding UTF8\n"
        "  } catch {}\n"
        "}\n"
        "Write-UpdaterLog ('Agent portable update started: zip=' + $zipPath + ', app=' + $appDir)\n"
    )

    kill_block = ""
    if kill_processes:
        wait_pid_block = ""
        if parent_pid is not None and parent_pid > 0:
            wait_pid_block = (
                f"$parentPid = {int(parent_pid)}\n"
                "for ($w = 0; $w -lt 25; $w++) {\n"
                "  if (-not (Get-Process -Id $parentPid -ErrorAction SilentlyContinue)) { break }\n"
                "  Start-Sleep -Milliseconds 200\n"
                "}\n"
            )
        kill_block = (
            "$hadGui = [bool](Get-Process -Name 'TetraSync' -ErrorAction SilentlyContinue)\n"
            f"{wait_pid_block}"
            "Start-Sleep -Milliseconds 600\n"
            "Get-Process -Name 'TetraSync' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue\n"
            "Get-Process -Name 'TetraSyncAgent' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue\n"
            "Start-Sleep -Milliseconds 700\n"
        )
    else:
        kill_block = "$hadGui = $false\n"

    relaunch_block = ""
    if relaunch_agent:
        relaunch_block = (
            "  $startedViaTask = $false\n"
            "  $task = Get-ScheduledTask -TaskName 'TetraSync_TrayAgent' -ErrorAction SilentlyContinue\n"
            "  if ($task -and $task.State -ne 'Disabled') {\n"
            "    for ($tw = 0; $tw -lt 10; $tw++) {\n"
            "      $cur = Get-ScheduledTask -TaskName 'TetraSync_TrayAgent' -ErrorAction SilentlyContinue\n"
            "      if (-not $cur -or $cur.State -ne 'Running') { break }\n"
            "      Start-Sleep -Milliseconds 400\n"
            "    }\n"
            "    try {\n"
            "      Start-ScheduledTask -TaskName 'TetraSync_TrayAgent' -ErrorAction Stop\n"
            "      Start-Sleep -Milliseconds 2000\n"
            "      if (Get-Process -Name 'TetraSyncAgent' -ErrorAction SilentlyContinue) {\n"
            "        $startedViaTask = $true\n"
            "        Write-UpdaterLog 'Relaunched TetraSyncAgent via TetraSync_TrayAgent'\n"
            "      }\n"
            "    } catch {}\n"
            "  }\n"
            "  if (-not $startedViaTask -and (Test-Path -LiteralPath $agentExe)) {\n"
            "    Start-Process -FilePath $agentExe -WorkingDirectory $appDir\n"
            "    Write-UpdaterLog 'Relaunched TetraSyncAgent via Start-Process fallback'\n"
            "  }\n"
            "  $guiExe = Join-Path $appDir 'TetraSync.exe'\n"
            "  if ($hadGui -and (Test-Path -LiteralPath $guiExe)) {\n"
            "    Start-Process -FilePath $guiExe -WorkingDirectory $appDir\n"
            "    Write-UpdaterLog 'Relaunched TetraSync GUI'\n"
            "  }\n"
        )

    return (
        "$ErrorActionPreference = 'Stop'\n"
        "$ProgressPreference = 'SilentlyContinue'\n"
        f"$zipPath = '{_esc(zip_path)}'\n"
        f"$appDir = '{_esc(app_dir)}'\n"
        f"$agentExe = '{_esc(agent_exe)}'\n"
        "$fullAppDir = [System.IO.Path]::GetFullPath($appDir).TrimEnd('\\') + '\\'\n"
        f"{log_setup}"
        f"{kill_block}"
        "try {\n"
        "  Add-Type -AssemblyName System.IO.Compression.FileSystem\n"
        "  $archive = [System.IO.Compression.ZipFile]::OpenRead($zipPath)\n"
        "  try {\n"
        "    foreach ($entry in $archive.Entries) {\n"
        "      $rel = ($entry.FullName -replace '/', '\\\\').TrimStart('\\\\')\n"
        "      if ([string]::IsNullOrWhiteSpace($rel)) { continue }\n"
        "      $destPath = Join-Path $appDir $rel\n"
        "      $fullDest = [System.IO.Path]::GetFullPath($destPath)\n"
        "      if (-not $fullDest.StartsWith($fullAppDir, [System.StringComparison]::OrdinalIgnoreCase)) {\n"
        "        throw ('Unsafe archive entry blocked (Zip Slip): ' + $entry.FullName)\n"
        "      }\n"
        "      if ([string]::IsNullOrEmpty($entry.Name)) {\n"
        "        New-Item -ItemType Directory -Force -Path $fullDest | Out-Null\n"
        "        continue\n"
        "      }\n"
        "      $parent = Split-Path -Parent $fullDest\n"
        "      if ($parent -and -not (Test-Path -LiteralPath $parent)) {\n"
        "        New-Item -ItemType Directory -Force -Path $parent | Out-Null\n"
        "      }\n"
        "      for ($attempt = 0; $attempt -lt 12; $attempt++) {\n"
        "        try {\n"
        "          $inStream = $entry.Open()\n"
        "          try {\n"
        "            $outStream = [System.IO.File]::Create($fullDest)\n"
        "            try {\n"
        "              $inStream.CopyTo($outStream)\n"
        "            } finally {\n"
        "              $outStream.Dispose()\n"
        "            }\n"
        "          } finally {\n"
        "            $inStream.Dispose()\n"
        "          }\n"
        "          break\n"
        "        } catch {\n"
        "          if ($attempt -eq 11) { throw }\n"
        "          Start-Sleep -Milliseconds 400\n"
        "        }\n"
        "      }\n"
        "    }\n"
        "  } finally {\n"
        "    $archive.Dispose()\n"
        "  }\n"
        "  Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue\n"
        "  Write-UpdaterLog 'Agent portable update extracted successfully'\n"
        "} catch {\n"
        "  Write-UpdaterLog ('Agent portable update failed: ' + $_.Exception.ToString())\n"
        "} finally {\n"
        f"{relaunch_block}"
        "  try {\n"
        "    if (Get-ScheduledTask -TaskName 'TetraSync_SelfUpdater' -ErrorAction SilentlyContinue) {\n"
        "      Unregister-ScheduledTask -TaskName 'TetraSync_SelfUpdater' -Confirm:$false -ErrorAction SilentlyContinue\n"
        "    }\n"
        "  } catch {}\n"
        "}\n"
    )


def _build_portable_update_encoded_command(
    *,
    zip_path: Path,
    app_dir: Path,
    agent_exe: Path,
    kill_processes: bool = True,
    relaunch_agent: bool = True,
    parent_pid: int | None = None,
) -> str:
    """Encode portable update PowerShell script as Base64 UTF-16LE for non-ASCII paths."""
    script = _build_portable_update_ps_script(
        zip_path=zip_path,
        app_dir=app_dir,
        agent_exe=agent_exe,
        kill_processes=kill_processes,
        relaunch_agent=relaunch_agent,
        parent_pid=parent_pid,
    )
    return base64.b64encode(script.encode("utf-16-le")).decode("ascii")


def _spawn_detached_powershell(script_path: Path) -> None:
    """Launch PowerShell updater outside Task Scheduler's KILL_ON_JOB_CLOSE Job Object."""
    ps_escaped = str(script_path).replace("'", "''")
    task_cmd = (
        "$ErrorActionPreference = 'Stop'; "
        "$taskName = 'TetraSync_SelfUpdater'; "
        f"$arg = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File \"{ps_escaped}\"'; "
        "$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arg; "
        "$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries "
        "-ExecutionTimeLimit (New-TimeSpan -Minutes 10); "
        "Register-ScheduledTask -TaskName $taskName -Action $action -Settings $settings -Force | Out-Null; "
        "Start-ScheduledTask -TaskName $taskName"
    )
    try:
        res = subprocess.run(
            [
                "powershell.exe",
                "-NoProfile",
                "-NonInteractive",
                "-ExecutionPolicy",
                "Bypass",
                "-WindowStyle",
                "Hidden",
                "-Command",
                task_cmd,
            ],
            capture_output=True,
            text=True,
            timeout=15.0,
            check=False,
        )
        if res.returncode == 0:
            return
    except Exception:
        pass

    no_window = getattr(subprocess, "CREATE_NO_WINDOW", 0x08000000)
    new_group = getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0x00000200)
    breakaway = getattr(subprocess, "CREATE_BREAKAWAY_FROM_JOB", 0x01000000)
    cmd = [
        "powershell.exe",
        "-NoProfile",
        "-NonInteractive",
        "-ExecutionPolicy",
        "Bypass",
        "-WindowStyle",
        "Hidden",
        "-File",
        str(script_path),
    ]
    for flags in (breakaway | new_group | no_window, new_group | no_window):
        try:
            subprocess.Popen(
                cmd,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                close_fds=True,
                creationflags=flags,
            )
            return
        except OSError:
            continue
    subprocess.Popen(
        cmd,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        close_fds=True,
    )


class NodeSelfUpdater:
    """Safely checks and fast-forwards the local git checkout for Node Agent."""

    _fetch_retry_delays: tuple[float, ...] = (0.6, 1.2)

    def __init__(
        self,
        repo_dir: Path | None = None,
        python_executable: str | None = None,
        exit_callback: Callable[[], None] | None = None,
    ) -> None:
        self.repo_dir = (repo_dir or _default_repo_dir()).resolve()
        self.python_executable = python_executable or sys.executable
        self._exit_callback = exit_callback or (lambda: os._exit(0))
        self._lock = asyncio.Lock()

    @staticmethod
    def _github_auth_git_env(args: list[str]) -> dict[str, str]:
        """Inject ephemeral Basic auth via GIT_CONFIG_* env vars (never via command-line args)."""
        token = (os.environ.get("AGY_GITHUB_TOKEN") or os.environ.get("GITHUB_TOKEN") or "").strip()
        if not token:
            return {}
        if not any(a in ("fetch", "pull", "ls-remote", "clone") for a in args):
            return {}
        encoded = base64.b64encode(f"x-access-token:{token}".encode("utf-8")).decode("ascii")
        return {
            "GIT_CONFIG_COUNT": "1",
            "GIT_CONFIG_KEY_0": "http.https://github.com/.extraheader",
            "GIT_CONFIG_VALUE_0": f"AUTHORIZATION: basic {encoded}",
        }

    def _run_git(self, args: list[str], timeout: float = 25.0) -> subprocess.CompletedProcess[str]:
        env = {**os.environ, "GIT_TERMINAL_PROMPT": "0", **self._github_auth_git_env(args)}
        return subprocess.run(
            ["git", *args],
            cwd=str(self.repo_dir),
            env=env,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
            check=False,
        )

    def _is_git_repo(self) -> bool:
        if not (self.repo_dir / ".git").exists():
            return False
        res = self._run_git(["rev-parse", "--is-inside-work-tree"], timeout=8.0)
        return res.returncode == 0 and res.stdout.strip().lower() == "true"

    @staticmethod
    def _is_transient_network_error(err: str) -> bool:
        low = err.lower()
        return any(kw in low for kw in _TRANSIENT_GIT_NET_KEYWORDS)

    def _fetch_origin(self) -> str:
        attempts: list[tuple[list[str], float]] = [
            (["fetch", "--quiet", "origin"], 20.0),
            (["-c", "http.version=HTTP/1.1", "fetch", "--quiet", "origin"], 20.0),
            (
                [
                    "-c",
                    "http.version=HTTP/1.1",
                    "-c",
                    "http.lowSpeedLimit=0",
                    "-c",
                    "http.lowSpeedTime=999999",
                    "fetch",
                    "--quiet",
                    "origin",
                ],
                25.0,
            ),
        ]
        last_err = ""
        for idx, (args, timeout) in enumerate(attempts):
            timed_out = False
            try:
                res = self._run_git(args, timeout=timeout)
                if res.returncode == 0:
                    return ""
                last_err = (res.stderr or res.stdout).strip()
            except subprocess.TimeoutExpired:
                timed_out = True
                last_err = "git fetch 超时"

            has_more = idx + 1 < len(attempts)
            if has_more and (timed_out or self._is_transient_network_error(last_err)):
                delay = self._fetch_retry_delays[min(idx, len(self._fetch_retry_delays) - 1)]
                if delay > 0:
                    time.sleep(delay)
                continue
            break
        return last_err

    def _get_branch_and_commits(self, fetch: bool) -> dict[str, object]:
        branch_res = self._run_git(["rev-parse", "--abbrev-ref", "HEAD"], timeout=8.0)
        branch = branch_res.stdout.strip() if branch_res.returncode == 0 else ""

        local_res = self._run_git(["rev-parse", "--short", "HEAD"], timeout=8.0)
        local_commit = local_res.stdout.strip() if local_res.returncode == 0 else ""

        status_res = self._run_git(["status", "--porcelain", "--untracked-files=no"], timeout=8.0)
        dirty = bool(status_res.stdout.strip()) if status_res.returncode == 0 else True

        fetch_error = self._fetch_origin() if fetch else ""

        upstream_ref = "@{u}"
        up_res = self._run_git(["rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"], timeout=8.0)
        if up_res.returncode == 0 and up_res.stdout.strip():
            upstream_ref = up_res.stdout.strip()
        elif branch and branch != "HEAD":
            upstream_ref = f"origin/{branch}"
        else:
            upstream_ref = "origin/main"

        remote_res = self._run_git(["rev-parse", "--short", upstream_ref], timeout=8.0)
        remote_commit = remote_res.stdout.strip() if remote_res.returncode == 0 else ""

        behind_count = 0
        if remote_commit:
            cnt_res = self._run_git(["rev-list", "--count", f"HEAD..{upstream_ref}"], timeout=8.0)
            if cnt_res.returncode == 0:
                try:
                    behind_count = int(cnt_res.stdout.strip())
                except ValueError:
                    behind_count = 0

        return {
            "branch": branch,
            "local_commit": local_commit,
            "remote_commit": remote_commit,
            "upstream_ref": upstream_ref,
            "behind_count": behind_count,
            "dirty": dirty,
            "fetch_error": fetch_error,
        }

    def _detect_portable_root(self) -> Path | None:
        if sys.platform != "win32":
            return None
        candidates: list[Path] = []
        if getattr(sys, "frozen", False):
            exe_dir = Path(sys.executable).resolve().parent
            candidates.extend([exe_dir.parent, exe_dir])
        else:
            candidates.extend([self.repo_dir, Path(sys.executable).resolve().parent])
        for cand in candidates:
            if (cand / "TetraSync.exe").is_file() and (cand / "agent" / "TetraSyncAgent.exe").is_file():
                return cand
        return None

    @staticmethod
    def _semver_tuple(ver: str) -> tuple[int, ...]:
        clean = (ver or "").strip().lstrip("vV").split("+", 1)[0].split("-", 1)[0]
        parts: list[int] = []
        for seg in clean.split("."):
            try:
                parts.append(int(seg))
            except ValueError:
                parts.append(0)
        return tuple(parts)

    def _fetch_latest_portable_release(self) -> tuple[str, str, str, str]:
        """Return (latest_version, asset_url, asset_name, err)."""
        token = (os.environ.get("AGY_GITHUB_TOKEN") or os.environ.get("GITHUB_TOKEN") or "").strip()
        repos = []
        explicit_repo = (os.environ.get("AGY_GITHUB_REPO") or "").strip().strip("/")
        if explicit_repo:
            repos.append(explicit_repo)
        else:
            repos.append("TetraAcc/agy-mobile")

        headers = {
            "Accept": "application/vnd.github+json",
            "User-Agent": f"tetrasync-agent/{__version__}",
        }
        if token:
            headers["Authorization"] = f"Bearer {token}"

        last_err = ""
        for repo in repos:
            try:
                with httpx.Client(timeout=10.0, follow_redirects=True) as client:
                    r = client.get(f"https://api.github.com/repos/{repo}/releases/latest", headers=headers)
                    if r.status_code == 404 and not token:
                        last_err = f"{repo} Release 需认证或未发布"
                        continue
                    r.raise_for_status()
                    data = r.json()
                    tag = str(data.get("tag_name") or "").strip()
                    ver = tag.lstrip("vV").strip()
                    for asset in data.get("assets") or []:
                        if not isinstance(asset, dict):
                            continue
                        name = str(asset.get("name") or "").strip()
                        low = name.lower()
                        if low.endswith(".zip") and "windows" in low:
                            dl_url = str(asset.get("url") or asset.get("browser_download_url") or "").strip()
                            return ver, dl_url, name, ""
                    return ver, "", "", "Release 中未找到 Windows 便携压缩包"
            except Exception as exc:
                last_err = str(exc)
        return "", "", "", last_err or "无法获取最新版本"

    def _check_sync(self, *, fetch: bool, running_sessions: int) -> NodeUpdateStatusResponse:
        if not self._is_git_repo():
            portable_root = self._detect_portable_root()
            if portable_root is None:
                return NodeUpdateStatusResponse(
                    current_version=__version__,
                    git_available=False,
                    running_sessions=running_sessions,
                    can_update=False,
                    update_available=False,
                    message="当前节点不是 git 仓库部署，暂不支持远程自更新",
                )
            if not fetch:
                return NodeUpdateStatusResponse(
                    current_version=__version__,
                    git_available=False,
                    branch="portable",
                    running_sessions=running_sessions,
                    can_update=False,
                    update_available=False,
                    message=f"Windows 一体化便携版 v{__version__}（点击检查更新）",
                )
            latest_ver, dl_url, _name, err = self._fetch_latest_portable_release()
            if err and not latest_ver:
                return NodeUpdateStatusResponse(
                    current_version=__version__,
                    git_available=False,
                    branch="portable",
                    running_sessions=running_sessions,
                    can_update=False,
                    update_available=False,
                    message=f"检查便携版更新失败: {err}",
                )
            has_new = bool(latest_ver) and self._semver_tuple(latest_ver) > self._semver_tuple(__version__)
            can_upd = has_new and bool(dl_url)
            if not has_new:
                msg = f"当前便携版 v{__version__} 已是最新"
            elif not dl_url:
                msg = f"发现新版本 v{latest_ver}，但缺少 Windows 压缩包"
            else:
                msg = f"发现 Windows 新版本 v{latest_ver}，可一键远程自更新"
            return NodeUpdateStatusResponse(
                current_version=__version__,
                git_available=False,
                branch="portable",
                local_commit=__version__,
                remote_commit=latest_ver or __version__,
                behind_count=1 if has_new else 0,
                dirty=False,
                running_sessions=running_sessions,
                update_available=has_new,
                can_update=can_upd,
                message=msg,
            )

        info = self._get_branch_and_commits(fetch=fetch)
        branch = str(info["branch"])
        local_commit = str(info["local_commit"])
        remote_commit = str(info["remote_commit"])
        behind_count = int(info["behind_count"])
        dirty = bool(info["dirty"])
        fetch_error = str(info["fetch_error"])

        update_available = behind_count > 0
        if dirty:
            msg = "检测到工作区存在未提交改动，已锁定自动更新以防覆盖本地代码"
            can_update = False
        elif fetch_error:
            if update_available:
                msg = f"拉取远端状态失败（{fetch_error}），但本地已有 {behind_count} 个待更新提交，可尝试直接更新"
                can_update = True
            else:
                msg = f"拉取远端状态失败: {fetch_error}"
                can_update = False
        elif not update_available:
            msg = "当前已是最新版本"
            can_update = False
        elif running_sessions > 0:
            msg = f"发现 {behind_count} 个新提交，但当前有 {running_sessions} 个会话正在运行"
            can_update = True
        else:
            msg = f"发现 {behind_count} 个新提交，可一键更新"
            can_update = True

        return NodeUpdateStatusResponse(
            current_version=__version__,
            git_available=True,
            branch=branch,
            local_commit=local_commit,
            remote_commit=remote_commit,
            behind_count=behind_count,
            dirty=dirty,
            running_sessions=running_sessions,
            update_available=update_available,
            can_update=can_update,
            message=msg,
        )

    async def check_update(self, *, fetch: bool = True, running_sessions: int = 0) -> NodeUpdateStatusResponse:
        async with self._lock:
            return await asyncio.to_thread(
                self._check_sync,
                fetch=fetch,
                running_sessions=running_sessions,
            )

    def _apply_portable_update_sync(self, portable_root: Path, *, running_sessions: int, force: bool) -> NodeUpdateApplyResponse:
        if running_sessions > 0 and not force:
            return NodeUpdateApplyResponse(
                ok=False,
                from_version=__version__,
                to_version=__version__,
                message=f"当前有 {running_sessions} 个会话正在运行，请等待结束或开启强制更新",
            )
        latest_ver, dl_url, asset_name, err = self._fetch_latest_portable_release()
        if err and not dl_url:
            return NodeUpdateApplyResponse(
                ok=False,
                from_version=__version__,
                to_version=__version__,
                message=f"获取便携版更新失败: {err}",
            )
        if not latest_ver or self._semver_tuple(latest_ver) <= self._semver_tuple(__version__):
            return NodeUpdateApplyResponse(
                ok=True,
                updated=False,
                restarting=False,
                from_version=__version__,
                to_version=__version__,
                message="当前便携版已是最新版本",
            )
        if not dl_url:
            return NodeUpdateApplyResponse(
                ok=False,
                from_version=__version__,
                to_version=latest_ver,
                message="未找到可用的 Windows 便携压缩包下载链接",
            )

        token = (os.environ.get("AGY_GITHUB_TOKEN") or os.environ.get("GITHUB_TOKEN") or "").strip()
        headers = {"User-Agent": f"tetrasync-agent/{__version__}"}
        if "api.github.com" in dl_url:
            headers["Accept"] = "application/octet-stream"
            if token:
                headers["Authorization"] = f"Bearer {token}"

        local_app_data = os.environ.get("LOCALAPPDATA", "").strip()
        update_root = (
            Path(local_app_data) / "TetraSync" / "updates"
            if local_app_data
            else Path(tempfile.gettempdir()) / "TetraSyncUpdate"
        )
        update_root.mkdir(parents=True, exist_ok=True)
        temp_dir = Path(tempfile.mkdtemp(prefix="agent_upd_", dir=str(update_root)))
        zip_path = temp_dir / (asset_name or f"tetrasync-windows-x64-v{latest_ver}.zip")
        try:
            with httpx.Client(timeout=180.0, follow_redirects=True) as client:
                with client.stream("GET", dl_url, headers=headers) as resp:
                    resp.raise_for_status()
                    with open(zip_path, "wb") as f:
                        for chunk in resp.iter_bytes(chunk_size=65536):
                            if chunk:
                                f.write(chunk)
        except Exception as exc:
            return NodeUpdateApplyResponse(
                ok=False,
                from_version=__version__,
                to_version=latest_ver,
                message=f"下载 Windows 更新包失败: {exc}",
            )

        agent_exe = portable_root / "agent" / "TetraSyncAgent.exe"
        script_text = _build_portable_update_ps_script(
            zip_path=zip_path,
            app_dir=portable_root,
            agent_exe=agent_exe,
            parent_pid=os.getpid(),
        )
        script_path = temp_dir / "apply_agent_update.ps1"
        script_path.write_text(script_text, encoding="utf-8-sig")
        _spawn_detached_powershell(script_path)
        return NodeUpdateApplyResponse(
            ok=True,
            updated=True,
            restarting=True,
            from_version=__version__,
            to_version=latest_ver,
            commit=latest_ver,
            message=f"已下载 v{latest_ver} 便携包，正在原子替换并重启本机节点...",
        )

    def _apply_sync(self, *, running_sessions: int, force: bool) -> NodeUpdateApplyResponse:
        if not self._is_git_repo():
            portable_root = self._detect_portable_root()
            if portable_root is not None:
                return self._apply_portable_update_sync(
                    portable_root,
                    running_sessions=running_sessions,
                    force=force,
                )
            return NodeUpdateApplyResponse(
                ok=False,
                from_version=__version__,
                to_version=__version__,
                message="当前节点不是 git 仓库部署，无法远程自动更新",
            )

        info = self._get_branch_and_commits(fetch=True)
        behind_count = int(info["behind_count"])
        if info["fetch_error"] and behind_count <= 0:
            return NodeUpdateApplyResponse(
                ok=False,
                from_version=__version__,
                to_version=__version__,
                message=f"连接远端仓库失败: {info['fetch_error']}",
            )
        if info["dirty"]:
            return NodeUpdateApplyResponse(
                ok=False,
                from_version=__version__,
                to_version=__version__,
                message="工作区存在未提交改动，已中止更新以防覆盖本地代码",
            )
        if running_sessions > 0 and not force:
            return NodeUpdateApplyResponse(
                ok=False,
                from_version=__version__,
                to_version=__version__,
                message=f"当前有 {running_sessions} 个会话正在运行，请等待结束或开启强制更新",
            )

        before_commit = str(info["local_commit"])
        full_before_res = self._run_git(["rev-parse", "HEAD"], timeout=8.0)
        before_full_sha = full_before_res.stdout.strip() if full_before_res.returncode == 0 else before_commit
        if behind_count <= 0:
            return NodeUpdateApplyResponse(
                ok=True,
                updated=False,
                restarting=False,
                from_version=__version__,
                to_version=__version__,
                commit=before_commit,
                message="当前已是最新版本，无需重启",
            )

        pyproject = self.repo_dir / "server" / "pyproject.toml"
        deps_before = _sha256_file(pyproject)

        upstream_ref = str(info["upstream_ref"])
        try:
            merge_res = self._run_git(["merge", "--ff-only", upstream_ref], timeout=20.0)
        except subprocess.TimeoutExpired:
            return NodeUpdateApplyResponse(
                ok=False,
                from_version=__version__,
                to_version=__version__,
                message="git merge 超时，请稍后重试",
            )

        if merge_res.returncode != 0:
            err = (merge_res.stderr or merge_res.stdout).strip()
            return NodeUpdateApplyResponse(
                ok=False,
                from_version=__version__,
                to_version=__version__,
                message=f"无法快进更新: {err}",
            )

        deps_after = _sha256_file(pyproject)
        deps_installed = False
        if deps_before != deps_after and pyproject.is_file():
            try:
                pip_res = subprocess.run(
                    [self.python_executable, "-m", "pip", "install", "-e", str(pyproject.parent), "--quiet"],
                    cwd=str(self.repo_dir),
                    capture_output=True,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                    timeout=180.0,
                    check=False,
                )
                if pip_res.returncode != 0:
                    err = (pip_res.stderr or pip_res.stdout).strip()
                    if before_full_sha:
                        try:
                            self._run_git(["reset", "--hard", before_full_sha], timeout=15.0)
                        except Exception:
                            pass
                    return NodeUpdateApplyResponse(
                        ok=False,
                        from_version=__version__,
                        to_version=_read_disk_version(self.repo_dir),
                        message=f"依赖安装失败，已回滚代码至 {before_commit}: {err}",
                    )
                deps_installed = True
            except subprocess.TimeoutExpired:
                if before_full_sha:
                    try:
                        self._run_git(["reset", "--hard", before_full_sha], timeout=15.0)
                    except Exception:
                        pass
                return NodeUpdateApplyResponse(
                    ok=False,
                    from_version=__version__,
                    to_version=_read_disk_version(self.repo_dir),
                    message=f"依赖安装超时，已回滚代码至 {before_commit}",
                )

        after_commit_res = self._run_git(["rev-parse", "--short", "HEAD"], timeout=8.0)
        after_commit = after_commit_res.stdout.strip() if after_commit_res.returncode == 0 else before_commit
        new_version = _read_disk_version(self.repo_dir)
        changed = after_commit != before_commit
        suffix = "（已同步依赖）" if deps_installed else ""
        return NodeUpdateApplyResponse(
            ok=True,
            updated=changed,
            restarting=changed,
            from_version=__version__,
            to_version=new_version,
            commit=after_commit,
            message=(
                f"更新已就绪（v{__version__} → v{new_version}）{suffix}，节点正在重启..."
                if changed
                else "当前已是最新版本，无需重启"
            ),
        )

    async def apply_update(self, *, running_sessions: int = 0, force: bool = False) -> NodeUpdateApplyResponse:
        async with self._lock:
            return await asyncio.to_thread(
                self._apply_sync,
                running_sessions=running_sessions,
                force=force,
            )

    def schedule_restart(self, delay_seconds: float = 0.8) -> asyncio.Task[None]:
        async def _exit_soon() -> None:
            await asyncio.sleep(max(0.05, delay_seconds))
            self._exit_callback()

        return asyncio.create_task(_exit_soon())
