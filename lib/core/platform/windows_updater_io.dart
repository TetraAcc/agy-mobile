import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

/// Encode a PowerShell script string as Base64 UTF-16LE for `-EncodedCommand`.
String encodePowerShellCommand(String script) {
  final units = script.codeUnits;
  final bytes = Uint8List(units.length * 2);
  for (var i = 0; i < units.length; i++) {
    final u = units[i];
    bytes[i * 2] = u & 0xFF;
    bytes[i * 2 + 1] = (u >> 8) & 0xFF;
  }
  return base64Encode(bytes);
}

class WindowsUpdater {
  static bool get isWindowsNative => !kIsWeb && Platform.isWindows;

  static Future<String?> getUpdateTempDir() async {
    if (!isWindowsNative) return null;
    try {
      final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}TetraSyncUpdate');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir.path;
    } catch (_) {
      return null;
    }
  }

  static Future<({bool ok, String? error})> applyZipUpdateAndRestart(String zipPath) async {
    if (!isWindowsNative) {
      return (ok: false, error: '当前平台不支持 Windows 原地更新');
    }
    try {
      final zipFile = File(zipPath);
      if (!await zipFile.exists()) {
        return (ok: false, error: '未找到已下载的更新压缩包');
      }
      final exePath = Platform.resolvedExecutable;
      final appDir = File(exePath).parent.path;
      final tempDir = await getUpdateTempDir();
      if (tempDir == null) {
        return (ok: false, error: '无法创建临时更新目录');
      }
      final scriptPath = '$tempDir${Platform.pathSeparator}apply_update.ps1';
      String esc(String s) => s.replaceAll("'", "''");
      final script = '''
\$ErrorActionPreference = 'Stop'
\$ProgressPreference = 'SilentlyContinue'
\$targetPid = $pid
\$zipPath = '${esc(zipPath)}'
\$appDir = '${esc(appDir)}'
\$exePath = '${esc(exePath)}'
\$agentExe = Join-Path \$appDir 'agent\\TetraSyncAgent.exe'
\$logDir = Join-Path \$env:APPDATA 'TetraSync\\logs'
\$logFile = Join-Path \$logDir 'updater.log'
\$hadAgent = [bool](Get-Process -Name 'TetraSyncAgent' -ErrorAction SilentlyContinue)

for (\$i = 0; \$i -lt 40; \$i++) {
  if (-not (Get-Process -Id \$targetPid -ErrorAction SilentlyContinue)) { break }
  Start-Sleep -Milliseconds 300
}
Get-Process -Name 'TetraSyncAgent' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 700

try {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  \$archive = [System.IO.Compression.ZipFile]::OpenRead(\$zipPath)
  try {
    foreach (\$entry in \$archive.Entries) {
      \$rel = \$entry.FullName -replace '/', '\\'
      \$destPath = Join-Path \$appDir \$rel
      if ([string]::IsNullOrEmpty(\$entry.Name)) {
        New-Item -ItemType Directory -Force -Path \$destPath | Out-Null
        continue
      }
      \$parent = Split-Path -Parent \$destPath
      if (\$parent -and -not (Test-Path -LiteralPath \$parent)) {
        New-Item -ItemType Directory -Force -Path \$parent | Out-Null
      }
      for (\$attempt = 0; \$attempt -lt 12; \$attempt++) {
        try {
          \$inStream = \$entry.Open()
          try {
            \$outStream = [System.IO.File]::Create(\$destPath)
            try {
              \$inStream.CopyTo(\$outStream)
            } finally {
              \$outStream.Dispose()
            }
          } finally {
            \$inStream.Dispose()
          }
          break
        } catch {
          if (\$attempt -eq 11) { throw }
          Start-Sleep -Milliseconds 400
        }
      }
    }
  } finally {
    \$archive.Dispose()
  }
  Remove-Item -LiteralPath \$zipPath -Force -ErrorAction SilentlyContinue
} catch {
  try {
    New-Item -ItemType Directory -Force -Path \$logDir | Out-Null
    Add-Content -Path \$logFile -Value ("[" + (Get-Date -Format 's') + "] Update failed: " + \$_.Exception.ToString()) -Encoding UTF8
  } catch {}
} finally {
  \$task = Get-ScheduledTask -TaskName 'TetraSync_TrayAgent' -ErrorAction SilentlyContinue
  if (\$hadAgent -or (\$task -and \$task.State -ne 'Disabled')) {
    \$startedViaTask = \$false
    if (\$task -and \$task.State -ne 'Disabled') {
      try {
        Start-ScheduledTask -TaskName 'TetraSync_TrayAgent' -ErrorAction Stop
        \$startedViaTask = \$true
      } catch {}
    }
    if (-not \$startedViaTask -and (Test-Path -LiteralPath \$agentExe)) {
      Start-Process -FilePath \$agentExe -WorkingDirectory \$appDir
    }
  }
  if (Test-Path -LiteralPath \$exePath) {
    Start-Process -FilePath \$exePath -WorkingDirectory \$appDir
  }
}
''';
      // Write UTF-8 WITH BOM so PowerShell 5.1 always decodes non-ASCII paths (e.g. C:\Users\用户) cleanly,
      // and avoid ProcessStartMode.detached which fails silently for powershell.exe on Windows.
      final bomBytes = <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(script.replaceAll('\n', '\r\n'))];
      await File(scriptPath).writeAsBytes(bomBytes, flush: true);
      await Process.start(
        'powershell.exe',
        [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-WindowStyle',
          'Hidden',
          '-File',
          scriptPath,
        ],
      );
      Future<void>.delayed(const Duration(milliseconds: 350), () => exit(0));
      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: '启动 Windows 更新脚本失败: $e');
    }
  }
}
