"""Tests for stateless Node Agent HTTP endpoints, read-only SQLite guarantee, git diff, and quota."""

from __future__ import annotations

import json
import sqlite3
import subprocess
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from agy_hub.agent.app import create_agent_app
from agy_hub.agent.providers.deck import DeckEngineProvider
from agy_hub.common.security import sign_internal_request
from tests.conftest import TEST_INTERNAL_SECRET, write_transcript_step


def _signed_headers(method: str, path: str, can_write: bool = True, can_delete: bool = True) -> dict[str, str]:
    perms = json.dumps({"can_write": can_write, "can_delete": can_delete}, separators=(",", ":"), sort_keys=True)
    return sign_internal_request(TEST_INTERNAL_SECRET, method, path, "tester", perms)


def test_agent_rejects_unsigned_requests(tmp_agent_env: dict) -> None:
    app = create_agent_app(
        tmp_agent_env["config"],
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
    )
    with TestClient(app) as client:
        assert client.get("/internal/health").status_code == 200
        assert client.get("/agent/sessions").status_code == 401
        bad_headers = {"X-Hub-User": "hacker", "X-Hub-Timestamp": "9999999999", "X-Hub-Nonce": "1", "X-Hub-Signature": "deadbeef"}
        assert client.get("/agent/sessions", headers=bad_headers).status_code == 401


def test_agent_sessions_tree_readonly_db_and_pagination(tmp_agent_env: dict) -> None:
    db_path: Path = tmp_agent_env["db_path"]
    brain_dir: Path = tmp_agent_env["brain_dir"]
    sid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1"
    for idx in range(3, 10):
        write_transcript_step(
            brain_dir,
            sid,
            {"step_index": idx, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": f"step {idx}"},
        )

    app = create_agent_app(
        tmp_agent_env["config"],
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
    )
    with TestClient(app) as client:
        # 1. Session tree reads FTS project, filters subagent & orphan, keeps official SQLite untouched
        resp = client.get("/agent/sessions", headers=_signed_headers("GET", "/agent/sessions"))
        assert resp.status_code == 200
        tree = resp.json()
        assert "MySpecialProject" in tree["projects"]
        proj_ids = [s["id"] for s in tree["projects"]["MySpecialProject"]]
        assert proj_ids == [sid]
        gen_ids = [s["id"] for s in tree["general_sessions"]]
        assert "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2" in gen_ids
        assert "cccccccc-cccc-4ccc-8ccc-ccccccccccc3" not in proj_ids
        assert "dddddddd-dddd-4ddd-8ddd-ddddddddddd4" not in proj_ids

        # Verify official DB still has all 4 rows (read-only guarantee)
        conn = sqlite3.connect(db_path)
        count = conn.execute("SELECT COUNT(*) FROM conversation_summaries").fetchone()[0]
        conn.close()
        assert count == 4

        # 2. Pagination on messages
        m_path = f"/agent/sessions/{sid}/messages"
        page1 = client.get(f"{m_path}?limit=4", headers=_signed_headers("GET", m_path))
        assert page1.status_code == 200
        p1_data = page1.json()
        assert len(p1_data["messages"]) == 4
        assert p1_data["has_more"] is True
        assert [m["step_index"] for m in p1_data["messages"]] == [6, 7, 8, 9]
        assert p1_data["next_before_step"] == 6

        page2 = client.get(f"{m_path}?before_step=6&limit=4", headers=_signed_headers("GET", m_path))
        p2_data = page2.json()
        assert [m["step_index"] for m in p2_data["messages"]] == [2, 3, 4, 5]


def test_agent_create_send_stop_delete_upload_files_git_quota(tmp_agent_env: dict) -> None:
    provider = tmp_agent_env["provider"]
    scratch_dir: Path = tmp_agent_env["scratch_dir"]
    proj_dir: Path = tmp_agent_env["proj_dir"]

    # Prepare sample text, binary, and git repository inside scratch
    (proj_dir / "hello.py").write_text("print('hello')\n", encoding="utf-8")
    (proj_dir / "img.png").write_bytes(b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR")
    subprocess.run(["git", "init"], cwd=proj_dir, check=True, capture_output=True)
    subprocess.run(["git", "config", "user.email", "test@example.com"], cwd=proj_dir, check=True, capture_output=True)
    subprocess.run(["git", "config", "user.name", "Test"], cwd=proj_dir, check=True, capture_output=True)
    subprocess.run(["git", "add", "hello.py"], cwd=proj_dir, check=True, capture_output=True)
    subprocess.run(["git", "commit", "-m", "init"], cwd=proj_dir, check=True, capture_output=True)
    (proj_dir / "hello.py").write_text("print('modified')\n", encoding="utf-8")

    sid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1"
    app = create_agent_app(tmp_agent_env["config"], provider=provider, registry=tmp_agent_env["registry"])
    with TestClient(app) as client:
        # Create session
        c_resp = client.post(
            "/agent/sessions",
            headers=_signed_headers("POST", "/agent/sessions"),
            json={"content": "Build feature", "model": "claude-sonnet-4-6", "mode": "plan", "workspace_path": str(proj_dir)},
        )
        assert c_resp.status_code == 200
        assert c_resp.json()["ok"] is True
        assert provider.created_sessions[-1]["mode"] == "plan"

        # Send message
        msg_path = f"/agent/sessions/{sid}/messages"
        s_resp = client.post(msg_path, headers=_signed_headers("POST", msg_path), json={"content": "继续"})
        assert s_resp.status_code == 200
        assert provider.sent_messages[-1]["content"] == "继续"

        # Stop
        stop_path = f"/agent/sessions/{sid}/stop"
        st_resp = client.post(stop_path, headers=_signed_headers("POST", stop_path))
        assert st_resp.status_code == 200
        assert sid in provider.stopped_sessions

        # Upload multipart
        up_path = f"/agent/sessions/{sid}/uploads"
        up_resp = client.post(
            up_path,
            headers=_signed_headers("POST", up_path),
            files={"file": ("shot.png", b"\x89PNG\r\n\x1a\n1234", "image/png")},
        )
        assert up_resp.status_code == 200
        up_data = up_resp.json()
        assert up_data["is_image"] is True
        assert Path(up_data["abs_path"]).is_file()

        # Browse tree, read text, reject binary with 415, download, media with file:///
        tree_resp = client.get("/agent/files/tree?root_id=scratch&path=demo_project", headers=_signed_headers("GET", "/agent/files/tree"))
        assert tree_resp.status_code == 200
        names = [i["name"] for i in tree_resp.json()["items"]]
        assert "hello.py" in names

        txt_resp = client.get("/agent/files/content?root_id=scratch&path=demo_project/hello.py", headers=_signed_headers("GET", "/agent/files/content"))
        assert txt_resp.status_code == 200
        assert "modified" in txt_resp.json()["content"]

        bin_resp = client.get("/agent/files/content?root_id=scratch&path=demo_project/img.png", headers=_signed_headers("GET", "/agent/files/content"))
        assert bin_resp.status_code == 415

        dl_resp = client.get("/agent/files/download?root_id=scratch&path=demo_project/hello.py", headers=_signed_headers("GET", "/agent/files/download"))
        assert dl_resp.status_code == 200
        assert "attachment" in dl_resp.headers.get("content-disposition", "")

        media_uri = (proj_dir / "img.png").as_uri()
        media_resp = client.get(f"/agent/media?path={media_uri}", headers=_signed_headers("GET", "/agent/media"))
        assert media_resp.status_code == 200

        # Git diff
        diff_resp = client.get("/agent/git/diff?root_id=scratch", headers=_signed_headers("GET", "/agent/git/diff"))
        # Register demo_project directly for git diff
        proj_root_id = tmp_agent_env["registry"].register_workspace(proj_dir)
        diff_resp2 = client.get(f"/agent/git/diff?root_id={proj_root_id}", headers=_signed_headers("GET", "/agent/git/diff"))
        assert diff_resp2.status_code == 200
        assert "modified" in diff_resp2.json()["diff"]

        # Quota
        q_resp = client.get("/agent/quota", headers=_signed_headers("GET", "/agent/quota"))
        assert q_resp.status_code == 200
        assert q_resp.json()["groups"][0]["display_name"] == "Gemini"

        # Archive session (delete) without modifying SQLite
        del_path = f"/agent/sessions/{sid}"
        assert client.delete(del_path, headers=_signed_headers("DELETE", del_path, can_delete=False)).status_code == 403
        d_resp = client.delete(del_path, headers=_signed_headers("DELETE", del_path, can_delete=True))
        assert d_resp.status_code == 200
        assert d_resp.json()["archived"] is True

        # Archived session excluded from session tree, DB rows still 4
        after_tree = client.get("/agent/sessions", headers=_signed_headers("GET", "/agent/sessions")).json()
        assert "MySpecialProject" not in after_tree["projects"]


def test_deck_tsv_quota_parser() -> None:
    sample = (
        "Running as unit: run-r123.service\n"
        "Gemini\t5h Sliding\t76.9%\t2026-11-23T06:00:00Z\n"
        "Gemini\tWeekly\t91.2%\t2026-11-28T00:00:00Z\n"
        "Claude\t5h Sliding\t100.0%\t2026-11-23T06:00:00Z\n"
    )
    groups = DeckEngineProvider.parse_cli_quota_output(sample)
    assert len(groups) == 2
    assert groups[0].display_name == "Gemini"
    assert len(groups[0].buckets) == 2
    assert abs(groups[0].buckets[0].remaining_fraction - 0.769) < 1e-6
    assert groups[0].buckets[1].bucket_id == "weekly"


def test_deck_cli_flags_respect_permission_mode(tmp_path: Path) -> None:
    from agy_hub.agent.config import AgentConfig
    from agy_hub.common.sandbox import RootRegistry

    cfg_auto = AgentConfig(
        platform="deck",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(tmp_path / "b"),
        db_path=str(tmp_path / "d.db"),
        default_workspace=str(tmp_path),
        deck_permission_mode="auto",
    )
    p_auto = DeckEngineProvider(cfg_auto, RootRegistry())
    flags_auto = p_auto._build_cli_flags("gemini-3.8-flash-high", mode="plan")
    assert "--mode=plan" in flags_auto
    assert "--model=gemini-3.8-flash-high" in flags_auto
    assert "--dangerously-skip-permissions" not in flags_auto

    cfg_skip = cfg_auto.model_copy(update={"deck_permission_mode": "skip_permissions"})
    p_skip = DeckEngineProvider(cfg_skip, RootRegistry())
    assert "--dangerously-skip-permissions" in p_skip._build_cli_flags(None, mode="auto")


async def test_windows_provider_rpc_stop_and_quota(tmp_path: Path) -> None:
    import httpx
    from agy_hub.agent.config import AgentConfig
    from agy_hub.agent.providers.windows import WindowsEngineProvider
    from agy_hub.common.sandbox import RootRegistry

    daemon_dir = tmp_path / "daemon"
    daemon_dir.mkdir()
    (daemon_dir / "hub_123.json").write_text(
        json.dumps({"httpPort": 54321, "csrfToken": "csrf-test"}),
        encoding="utf-8",
    )

    called_methods: list[str] = []

    def _handler(request: httpx.Request) -> httpx.Response:
        assert request.headers.get("x-codeium-csrf-token") == "csrf-test"
        method = request.url.path.rsplit("/", 1)[-1]
        called_methods.append(method)
        if method == "RetrieveUserQuotaSummary":
            return httpx.Response(
                200,
                json={
                    "response": {
                        "groups": [
                            {
                                "displayName": "Gemini",
                                "buckets": [{"bucketId": "5h", "displayName": "5h", "window": "5h", "remainingFraction": 0.72}],
                            }
                        ]
                    }
                },
            )
        return httpx.Response(200, json={})

    transport = httpx.MockTransport(_handler)
    async with httpx.AsyncClient(transport=transport) as mock_client:
        cfg = AgentConfig(
            platform="windows",
            internal_secret=TEST_INTERNAL_SECRET,
            brain_dir=str(tmp_path / "brain"),
            db_path=str(tmp_path / "db.sqlite"),
            default_workspace=str(tmp_path),
            daemon_dir=str(daemon_dir),
        )
        provider = WindowsEngineProvider(cfg, RootRegistry(), http_client=mock_client)
        ack = await provider.stop_session("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1")
        assert ack.ok is True
        assert "CancelCascadeInvocation" in called_methods
        assert "ForceStopCascadeTree" in called_methods

        quota = await provider.fetch_quota()
        assert len(quota.groups) == 1
        assert abs(quota.groups[0].buckets[0].remaining_fraction - 0.72) < 1e-6

        # Verify _build_agentapi_env injects LS_ADDRESS and CSRF_TOKEN from discovered hub
        hub = provider._discover_hub_sync()
        assert hub is not None
        sub_env = provider._build_agentapi_env(hub)
        assert sub_env["ANTIGRAVITY_LS_ADDRESS"] == "localhost:54321"
        assert sub_env["ANTIGRAVITY_CSRF_TOKEN"] == "csrf-test"


def test_agent_pdf_media_percent_filename_and_clean_git_diff(tmp_agent_env: dict) -> None:
    proj_dir: Path = tmp_agent_env["proj_dir"]
    scratch_dir: Path = tmp_agent_env["scratch_dir"]

    pdf_name = "讲义_100%_笔记.pdf"
    pdf_file = proj_dir / pdf_name
    pdf_file.write_bytes(b"%PDF-1.4\n1 0 obj\n<<>>\nendobj\ntrailer\n<<>>\n%%EOF\n")

    # Initialize a clean git repository inside proj_dir
    (proj_dir / "clean.txt").write_text("ok\n", encoding="utf-8")
    subprocess.run(["git", "init"], cwd=proj_dir, check=True, capture_output=True)
    subprocess.run(["git", "config", "user.email", "test@example.com"], cwd=proj_dir, check=True, capture_output=True)
    subprocess.run(["git", "config", "user.name", "Test"], cwd=proj_dir, check=True, capture_output=True)
    subprocess.run(["git", "add", "."], cwd=proj_dir, check=True, capture_output=True)
    subprocess.run(["git", "commit", "-m", "clean init"], cwd=proj_dir, check=True, capture_output=True)
    proj_root_id = tmp_agent_env["registry"].register_workspace(proj_dir)

    non_git_dir = scratch_dir / "plain_folder"
    non_git_dir.mkdir(parents=True, exist_ok=True)
    non_git_root_id = tmp_agent_env["registry"].register_workspace(non_git_dir)

    app = create_agent_app(
        tmp_agent_env["config"],
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
    )
    with TestClient(app) as client:
        media_resp = client.get(
            "/agent/media",
            params={"root_id": "scratch", "path": f"demo_project/{pdf_name}"},
            headers=_signed_headers("GET", "/agent/media"),
        )
        assert media_resp.status_code == 200
        assert "application/pdf" in media_resp.headers.get("content-type", "")
        assert "inline" in media_resp.headers.get("content-disposition", "")
        assert media_resp.content.startswith(b"%PDF-1.4")

        dl_resp = client.get(
            "/agent/files/download",
            params={"root_id": "scratch", "path": f"demo_project/{pdf_name}"},
            headers=_signed_headers("GET", "/agent/files/download"),
        )
        assert dl_resp.status_code == 200
        assert "attachment" in dl_resp.headers.get("content-disposition", "")
        assert dl_resp.content.startswith(b"%PDF-1.4")

        clean_diff = client.get(
            f"/agent/git/diff?root_id={proj_root_id}",
            headers=_signed_headers("GET", "/agent/git/diff"),
        )
        assert clean_diff.status_code == 200
        assert clean_diff.json()["status"] == ""
        assert clean_diff.json()["diff"] == ""

        non_git_diff = client.get(
            f"/agent/git/diff?root_id={non_git_root_id}",
            headers=_signed_headers("GET", "/agent/git/diff"),
        )
        assert non_git_diff.status_code == 200
        assert non_git_diff.json()["diff"] == "Not a Git repository"


def test_send_message_interrupt_stops_running_and_bypasses_queue(tmp_agent_env: dict) -> None:
    provider = tmp_agent_env["provider"]
    sid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1"
    provider.managed_running.add(sid)

    app = create_agent_app(
        tmp_agent_env["config"],
        provider=provider,
        registry=tmp_agent_env["registry"],
    )
    msg_path = f"/agent/sessions/{sid}/messages"
    q_path = f"/agent/sessions/{sid}/queue"

    with TestClient(app) as client:
        # Regular queue message while running should enqueue without stopping
        resp_q = client.post(
            msg_path,
            headers=_signed_headers("POST", msg_path),
            json={"content": "排队等前面的任务", "delivery_mode": "queue"},
        )
        assert resp_q.status_code == 200
        assert resp_q.json()["queued"] is True
        assert sid not in provider.stopped_sessions

        # Interrupt reply (e.g. ask_question submit) must stop hanging invocation and bypass queue
        resp_int = client.post(
            msg_path,
            headers=_signed_headers("POST", msg_path),
            json={"content": "[选择回复]\n1. 方案 A", "delivery_mode": "queue", "interrupt": True},
        )
        assert resp_int.status_code == 200
        body = resp_int.json()
        assert body["ok"] is True
        assert body["queued"] is False
        assert sid in provider.stopped_sessions
        assert any("[选择回复]" in item["content"] for item in provider.sent_messages)

        # Original queued message should remain queued (unpaused) rather than being paused/lost
        q_resp = client.get(q_path, headers=_signed_headers("GET", q_path))
        assert q_resp.status_code == 200
        assert q_resp.json()["paused"] is False
        assert len(q_resp.json()["items"]) == 1


def test_send_message_client_msg_id_deduplicates_weak_network_retries(tmp_agent_env: dict) -> None:
    provider = tmp_agent_env["provider"]
    sid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2"

    app = create_agent_app(
        tmp_agent_env["config"],
        provider=provider,
        registry=tmp_agent_env["registry"],
    )
    msg_path = f"/agent/sessions/{sid}/messages"
    q_path = f"/agent/sessions/{sid}/queue"

    with TestClient(app) as client:
        # 1. Initial send succeeds and engine becomes busy
        r1 = client.post(
            msg_path,
            headers=_signed_headers("POST", msg_path),
            json={"content": "弱网测试消息", "delivery_mode": "queue", "client_msg_id": "msg_idem_001"},
        )
        assert r1.status_code == 200
        assert r1.json()["ok"] is True
        assert r1.json()["queued"] is False
        assert len(provider.sent_messages) == 1

        # Simulate session now running when client retries the same request after response timeout
        provider.managed_running.add(sid)

        # 2. Retry with identical client_msg_id must NOT re-dispatch or enqueue a duplicate
        r2 = client.post(
            msg_path,
            headers=_signed_headers("POST", msg_path),
            json={"content": "弱网测试消息", "delivery_mode": "queue", "client_msg_id": "msg_idem_001"},
        )
        assert r2.status_code == 200
        assert r2.json() == r1.json()
        assert len(provider.sent_messages) == 1
        assert client.get(q_path, headers=_signed_headers("GET", q_path)).json()["items"] == []

        # 3. Distinct client_msg_id while running enqueues normally, and retrying it does not double-enqueue
        r3 = client.post(
            msg_path,
            headers=_signed_headers("POST", msg_path),
            json={"content": "弱网测试消息", "delivery_mode": "queue", "client_msg_id": "msg_idem_002"},
        )
        assert r3.status_code == 200
        assert r3.json()["queued"] is True
        r3_retry = client.post(
            msg_path,
            headers=_signed_headers("POST", msg_path),
            json={"content": "弱网测试消息", "delivery_mode": "queue", "client_msg_id": "msg_idem_002"},
        )
        assert r3_retry.status_code == 200
        assert r3_retry.json() == r3.json()
        assert len(client.get(q_path, headers=_signed_headers("GET", q_path)).json()["items"]) == 1


async def test_windows_provider_models_and_mid_session_switch(tmp_path: Path, tmp_agent_env: dict) -> None:
    import httpx
    from agy_hub.agent.config import AgentConfig
    from agy_hub.agent.providers.windows import WindowsEngineProvider
    from agy_hub.common.sandbox import RootRegistry

    daemon_dir = tmp_path / "daemon"
    daemon_dir.mkdir()
    (daemon_dir / "hub_456.json").write_text(
        json.dumps({"httpPort": 54322, "csrfToken": "csrf-model-test"}),
        encoding="utf-8",
    )

    sent_rpc_payloads: list[dict] = []

    def _handler(request: httpx.Request) -> httpx.Response:
        method = request.url.path.rsplit("/", 1)[-1]
        body = json.loads(request.content.decode("utf-8") or "{}")
        if method == "GetCascadeModelConfigData":
            return httpx.Response(
                200,
                json={
                    "defaultOverrideModelConfig": {"modelOrAlias": {"model": "MODEL_PLACEHOLDER_M532"}},
                    "clientModelConfigs": [
                        {
                            "label": "Gemini 4 Neon (High)",
                            "modelId": "gemini-4-neon-high",
                            "modelOrAlias": {"model": "MODEL_PLACEHOLDER_M532"},
                            "tagTitle": "New",
                            "quotaInfo": {"remainingFraction": 0.82, "resetTime": "2026-11-25T07:04:11Z"},
                        },
                        {
                            "label": "Claude Sonnet 5.5 (Medium)",
                            "modelId": "claude-sonnet-5-5-medium",
                            "modelOrAlias": {"model": "MODEL_PLACEHOLDER_M404"},
                            "tagTitle": "New",
                            "quotaInfo": {"remainingFraction": 0.48, "resetTime": "2026-11-25T08:00:00Z"},
                        },
                    ],
                },
            )
        if method == "SendUserCascadeMessage":
            sent_rpc_payloads.append(body)
            return httpx.Response(200, json={})
        return httpx.Response(200, json={})

    transport = httpx.MockTransport(_handler)
    async with httpx.AsyncClient(transport=transport) as mock_client:
        cfg = AgentConfig(
            platform="windows",
            internal_secret=TEST_INTERNAL_SECRET,
            brain_dir=str(tmp_path / "brain"),
            db_path=str(tmp_path / "db.sqlite"),
            default_workspace=str(tmp_path),
            daemon_dir=str(daemon_dir),
        )
        provider = WindowsEngineProvider(cfg, RootRegistry(), http_client=mock_client)

        models_resp = await provider.fetch_models()
        assert models_resp.default_model == "gemini-4-neon-high"
        assert len(models_resp.models) == 2
        assert models_resp.models[0].group == "Gemini"
        assert models_resp.models[0].is_default is True
        assert abs((models_resp.models[0].remaining_fraction or 0) - 0.82) < 1e-6
        assert models_resp.models[1].id == "claude-sonnet-5-5-medium"
        assert models_resp.models[1].group == "Claude"

        sid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1"
        # 1. Without model override, do not send cascadeConfig (preserve session model)
        ack1 = await provider.send_message(sid, "keep current model", model=None)
        assert ack1.ok is True
        assert "cascadeConfig" not in sent_rpc_payloads[-1]

        # 2. With explicit model, resolve modelId -> modelOrAlias and pass cascadeConfig.plannerConfig.requestedModel
        ack2 = await provider.send_message(sid, "switch to claude", model="claude-sonnet-5-5-medium")
        assert ack2.ok is True
        assert sent_rpc_payloads[-1]["cascadeConfig"] == {
            "plannerConfig": {"requestedModel": {"model": "MODEL_PLACEHOLDER_M404"}}
        }

    # Verify /agent/models endpoint and SessionMessagesResponse.active_model
    brain_dir: Path = tmp_agent_env["brain_dir"]
    sid_m = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1"
    write_transcript_step(
        brain_dir,
        sid_m,
        {
            "step_index": 9,
            "source": "MODEL",
            "type": "PLANNER_RESPONSE",
            "status": "DONE",
            "content": "使用新模型回复",
            "model": "gemini-4-hydrogen-low",
        },
    )
    app = create_agent_app(
        tmp_agent_env["config"],
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
    )
    with TestClient(app) as client:
        m_resp = client.get("/agent/models", headers=_signed_headers("GET", "/agent/models"))
        assert m_resp.status_code == 200
        m_body = m_resp.json()
        assert m_body["supports_mid_session_switch"] is True
        assert any(m["id"] == "gemini-4-hydrogen-low" for m in m_body["models"])

        msg_path = f"/agent/sessions/{sid_m}/messages"
        msgs_resp = client.get(msg_path, headers=_signed_headers("GET", msg_path))
        assert msgs_resp.status_code == 200
        assert msgs_resp.json()["active_model"] == "gemini-4-hydrogen-low"


async def test_pinned_sessions_use_annotations_pbtxt_as_source_of_truth_and_bidirectional_pin(
    tmp_path: Path,
) -> None:
    import httpx
    from agy_hub.agent.config import AgentConfig
    from agy_hub.agent.providers.windows import WindowsEngineProvider
    from agy_hub.common.sandbox import RootRegistry
    from tests.conftest import create_sample_official_db

    brain_dir = tmp_path / "brain"
    ann_dir = tmp_path / "annotations"
    db_path = tmp_path / "conversation_summaries.db"
    daemon_dir = tmp_path / "daemon"
    app_storage_path = tmp_path / "app_storage.json"
    scratch_dir = tmp_path / "scratch"
    ws_dir = tmp_path / "Novel"
    ann_dir.mkdir(parents=True)
    daemon_dir.mkdir(parents=True)
    scratch_dir.mkdir(parents=True)
    ws_dir.mkdir(parents=True)

    create_sample_official_db(db_path, ws_dir)
    # Sample DB creates aaaaaaaa-...-1 (MySpecialProject) and bbbbbbbb-...-2 (general)
    sid1 = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1"
    sid2 = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2"
    sid3 = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3"
    (brain_dir / sid1).mkdir(parents=True)
    (brain_dir / sid2).mkdir(parents=True)
    (brain_dir / sid3).mkdir(parents=True)
    conn = sqlite3.connect(db_path)
    try:
        conn.execute(
            "INSERT INTO conversation_summaries VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (
                sid3,
                "被桌面归档的会话",
                "archived",
                json.dumps([ws_dir.resolve().as_uri()]),
                "2026-11-25T10:00:00Z",
                "",
                None,
                0,
                "antigravity",
                "CASCADE_RUN_STATUS_IDLE",
                0,
            ),
        )
        conn.commit()
    finally:
        conn.close()

    # Desktop app_storage.json still keeps unpinned sid1 in pinned_conversations_order!
    app_storage_path.write_text(
        json.dumps({"pinned_conversations_order": json.dumps([sid1, sid2])}),
        encoding="utf-8",
    )
    # Authoritative annotations/*.pbtxt says sid1 is unpinned (pinned:false), sid2 is pinned:true, sid3 is archived:true
    (ann_dir / f"{sid1}.pbtxt").write_text('title:"已取消置顶" pinned:false', encoding="utf-8")
    (ann_dir / f"{sid2}.pbtxt").write_text('title:"真正置顶" pinned:true', encoding="utf-8")
    (ann_dir / f"{sid3}.pbtxt").write_text('title:"被归档" archived:true pinned:true', encoding="utf-8")

    (daemon_dir / "hub_789.json").write_text(
        json.dumps({"httpPort": 54399, "csrfToken": "csrf-pin-test"}),
        encoding="utf-8",
    )

    rpc_calls: list[dict] = []
    rpc_should_fail = False

    def _handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/product.v1.ConversationService/UpdateConversation"):
            assert request.headers.get("x-antigravity-csrf-token") == "csrf-pin-test"
            if rpc_should_fail:
                return httpx.Response(503, json={"error": "unavailable"})
            body = json.loads(request.content.decode("utf-8"))
            rpc_calls.append(body)
            cid = body["conversationId"]
            pin_val = body["annotations"]["pinned"]
            p = ann_dir / f"{cid}.pbtxt"
            p.write_text(f'title:"RPC" pinned:{"true" if pin_val else "false"}', encoding="utf-8")
            return httpx.Response(200, json={"id": cid, "annotations": {"pinned": pin_val}})
        return httpx.Response(200, json={})

    cfg = AgentConfig(
        platform="windows",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(brain_dir),
        db_path=str(db_path),
        default_workspace=str(scratch_dir),
        daemon_dir=str(daemon_dir),
        app_storage_path=str(app_storage_path),
    )
    registry = RootRegistry()
    async with httpx.AsyncClient(transport=httpx.MockTransport(_handler)) as mock_client:
        provider = WindowsEngineProvider(cfg, registry, http_client=mock_client)
        # 1. Pinned list must follow annotations/*.pbtxt (sid2 only; sid1 excluded; sid3 hidden by archived:true)
        assert provider.get_pinned_session_ids() == {sid2}
        tree = await provider.get_session_tree()
        proj_items = tree.projects.get("MySpecialProject", [])
        assert [s.id for s in proj_items] == [sid1]
        assert proj_items[0].is_pinned is False
        assert [s.id for s in tree.general_sessions] == [sid2]
        assert tree.general_sessions[0].is_pinned is True

        # 2. HTTP /agent/sessions/{sid}/pin RBAC & RPC sync + fallback write
        app = create_agent_app(cfg, provider=provider, registry=registry)
        pin_path = f"/agent/sessions/{sid1}/pin"
        with TestClient(app) as client:
            ro_resp = client.post(
                pin_path,
                headers=_signed_headers("POST", pin_path, can_write=False),
                json={"pinned": True},
            )
            assert ro_resp.status_code == 403

            pin_resp = client.post(
                pin_path,
                headers=_signed_headers("POST", pin_path, can_write=True),
                json={"pinned": True},
            )
            assert pin_resp.status_code == 200
            assert pin_resp.json()["is_pinned"] is True
            assert len(rpc_calls) == 1
            assert rpc_calls[0] == {"conversationId": sid1, "annotations": {"pinned": True}}
            assert sid1 in provider.get_pinned_session_ids()

            # Fallback to direct .pbtxt update when desktop RPC fails
            rpc_should_fail = True
            unpin_resp = client.post(
                pin_path,
                headers=_signed_headers("POST", pin_path, can_write=True),
                json={"pinned": False},
            )
            assert unpin_resp.status_code == 200
            assert unpin_resp.json()["is_pinned"] is False
            assert sid1 not in provider.get_pinned_session_ids()
            stored_order = json.loads(json.loads(app_storage_path.read_text(encoding="utf-8"))["pinned_conversations_order"])
            assert sid1 not in stored_order


async def test_windows_create_session_prefers_conversation_rpc_and_resolves_project_id(
    tmp_path: Path,
) -> None:
    import httpx
    from agy_hub.agent.config import AgentConfig
    from agy_hub.agent.providers.windows import WindowsEngineProvider
    from agy_hub.common.sandbox import RootRegistry
    from tests.conftest import create_sample_official_db

    brain_dir = tmp_path / "brain"
    db_path = tmp_path / "conversation_summaries.db"
    daemon_dir = tmp_path / "daemon"
    scratch_dir = tmp_path / "scratch"
    ws_dir = tmp_path / "MySpecialProject"
    brain_dir.mkdir(parents=True)
    daemon_dir.mkdir(parents=True)
    scratch_dir.mkdir(parents=True)
    ws_dir.mkdir(parents=True)

    create_sample_official_db(db_path, ws_dir)
    (daemon_dir / "hub_999.json").write_text(
        json.dumps({"httpPort": 54444, "csrfToken": "csrf-create-test"}),
        encoding="utf-8",
    )

    create_payloads: list[dict] = []

    def _handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/product.v1.ConversationService/CreateConversation"):
            body = json.loads(request.content.decode("utf-8"))
            create_payloads.append(body)
            idx = len(create_payloads)
            return httpx.Response(
                200,
                json={"conversation": {"id": f"cccccccc-cccc-4ccc-8ccc-00000000000{idx}"}},
            )
        return httpx.Response(200, json={})

    cfg = AgentConfig(
        platform="windows",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(brain_dir),
        db_path=str(db_path),
        default_workspace=str(scratch_dir),
        daemon_dir=str(daemon_dir),
    )
    async with httpx.AsyncClient(transport=httpx.MockTransport(_handler)) as mock_client:
        provider = WindowsEngineProvider(cfg, RootRegistry(), http_client=mock_client)

        # 1. General session (no workspace_path) calls CreateConversation immediately
        r1 = await provider.create_session("你好，测试新建通用会话", model="gemini-4-neon-high")
        assert r1.ok is True
        assert r1.session_id == "cccccccc-cccc-4ccc-8ccc-000000000001"
        assert create_payloads[0] == {
            "model": "gemini-4-neon-high",
            "prompt": [{"text": "你好，测试新建通用会话"}],
        }

        # 2. Workspace session resolves project_id ("proj-alpha") from conversation_summaries.db
        r2 = await provider.create_session(
            "帮我看下项目代码",
            model="claude-sonnet-5-5-medium",
            workspace_path=str(ws_dir),
        )
        assert r2.ok is True
        assert r2.session_id == "cccccccc-cccc-4ccc-8ccc-000000000002"
        assert create_payloads[1] == {
            "model": "claude-sonnet-5-5-medium",
            "prompt": [{"text": "帮我看下项目代码"}],
            "projectId": "proj-alpha",
        }


async def test_deck_cli_models_parser_and_fetch_models(tmp_path: Path, monkeypatch) -> None:
    from agy_hub.agent.config import AgentConfig
    from agy_hub.common.sandbox import RootRegistry
    from agy_hub.common.schemas import QuotaBucket, QuotaGroup, QuotaResponse

    raw_models_output = (
        "Running as unit: run-p12345.service\n"
        "Fetching available models...\n"
        "MODEL_PLACEHOLDER_M319\tPlaceholder Model\n"
        "gemini-4-hydrogen-high\tGemini 4 Hydrogen (High)\n"
        "gemini-4-hydrogen-xhigh\tGemini 4 Hydrogen (XHigh)\n"
        "gemini-4-hydrogen-medium\tGemini 4 Hydrogen (Medium)\n"
        "gemini-4-hydrogen-low\tGemini 4 Hydrogen (Low)\n"
        "gemini-3.8-flash-high\tGemini 3.8 Flash (High)\n"
        "gemini-3.8-flash-medium\tGemini 3.8 Flash (Medium)\n"
        "gemini-3.8-flash-low\tGemini 3.8 Flash (Low)\n"
        "claude-sonnet-4-6\tClaude Sonnet 4.6 (Thinking)\n"
        "claude-opus-4-6-thinking\tClaude Opus 4.6 (Thinking)\n"
        "gpt-oss-120b-medium\tGPT-OSS 120B (Medium)\n"
    )
    parsed = DeckEngineProvider.parse_cli_models_output(raw_models_output)
    assert len(parsed) == 10
    assert all(not m.id.startswith("MODEL_PLACEHOLDER_") for m in parsed)
    assert parsed[0].group == "Gemini"
    assert parsed[7].group == "Claude"
    assert parsed[9].group == "GPT"

    base_dir = tmp_path / "antigravity-cli"
    brain_dir = base_dir / "brain"
    brain_dir.mkdir(parents=True)
    agy_bin = tmp_path / "agy"
    agy_bin.write_text("#!/bin/sh\n", encoding="utf-8")
    (base_dir / "settings.json").write_text(
        json.dumps({"model": "Gemini 4 Hydrogen (High)"}),
        encoding="utf-8",
    )

    cfg = AgentConfig(
        platform="deck",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(brain_dir),
        db_path=str(base_dir / "conversation_summaries.db"),
        default_workspace=str(tmp_path),
        agy_bin=str(agy_bin),
    )
    provider = DeckEngineProvider(cfg, RootRegistry())

    cli_calls = 0

    async def fake_run_cli(args: list[str], timeout: float = 15.0) -> str:
        nonlocal cli_calls
        cli_calls += 1
        assert args == ["models"]
        return raw_models_output

    monkeypatch.setattr(provider, "_run_cli_query", fake_run_cli)

    provider._cached_quota = QuotaResponse(
        groups=[
            QuotaGroup(
                display_name="Gemini Models",
                buckets=[
                    QuotaBucket(
                        bucket_id="5h",
                        display_name="Five Hour Limit Remaining",
                        window="5h",
                        remaining_fraction=0.97,
                        reset_time="2026-11-25T22:37:38Z",
                    ),
                    QuotaBucket(
                        bucket_id="weekly",
                        display_name="Weekly Limit Remaining",
                        window="weekly",
                        remaining_fraction=0.96,
                    ),
                ],
            ),
            QuotaGroup(
                display_name="Claude and GPT models",
                buckets=[
                    QuotaBucket(
                        bucket_id="5h",
                        display_name="Five Hour Limit Remaining",
                        window="5h",
                        remaining_fraction=0.88,
                        reset_time="2026-11-26T00:09:55Z",
                    ),
                ],
            ),
        ]
    )

    catalog = await provider.fetch_models()
    assert cli_calls == 1
    assert len(catalog.models) == 10
    assert catalog.default_model == "gemini-4-hydrogen-high"
    assert catalog.models[0].is_default is True
    assert abs((catalog.models[0].remaining_fraction or 0.0) - 0.97) < 1e-6
    assert abs((catalog.models[7].remaining_fraction or 0.0) - 0.88) < 1e-6
    assert abs((catalog.models[9].remaining_fraction or 0.0) - 0.88) < 1e-6

    # Second call within TTL hits cache without spawning subprocess again
    catalog_cached = await provider.fetch_models()
    assert cli_calls == 1
    assert catalog_cached.default_model == "gemini-4-hydrogen-high"


def test_base_scan_recent_transcript_filters_model_placeholders(tmp_path: Path) -> None:
    from agy_hub.agent.config import AgentConfig
    from agy_hub.common.sandbox import RootRegistry

    brain_dir = tmp_path / "brain"
    sid = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1"
    logs_dir = brain_dir / sid / ".system_generated" / "logs"
    logs_dir.mkdir(parents=True)
    (logs_dir / "transcript.jsonl").write_text(
        "\n".join(
            [
                json.dumps({"step_index": 1, "model": "MODEL_PLACEHOLDER_M319"}),
                json.dumps({"step_index": 2, "model": "gemini-3.8-flash-medium"}),
            ]
        ),
        encoding="utf-8",
    )
    cfg = AgentConfig(
        platform="deck",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(brain_dir),
        db_path=str(tmp_path / "d.db"),
        default_workspace=str(tmp_path),
    )
    provider = DeckEngineProvider(cfg, RootRegistry())
    scanned = provider._scan_recent_transcript_models_sync()
    assert "MODEL_PLACEHOLDER_M319" not in scanned
    assert scanned == ["gemini-3.8-flash-medium"]


async def test_deck_reap_ignores_stopped_or_superseded_interrupted_errors(tmp_path: Path) -> None:
    from agy_hub.agent.config import AgentConfig
    from agy_hub.common.sandbox import RootRegistry

    sid = "ffffffff-ffff-4fff-8fff-fffffffffff1"
    cfg = AgentConfig(
        platform="deck",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(tmp_path / "b"),
        db_path=str(tmp_path / "d.db"),
        default_workspace=str(tmp_path),
    )
    provider = DeckEngineProvider(cfg, RootRegistry())

    class _FakeProc:
        def __init__(self, pid: int, returncode: int | None, stderr_bytes: bytes) -> None:
            self.pid = pid
            self.returncode = returncode
            self._stderr = stderr_bytes

        async def communicate(self) -> tuple[bytes, bytes]:
            return b"", self._stderr

    interrupted_err = (
        b"warning: --mode auto is not available for this account; continuing in the default mode.\n"
        b"error: interrupted\n"
    )

    # 1. Process stopped intentionally via _stopped_procs must NOT record synthetic error
    p_stopped = _FakeProc(101, 1, interrupted_err)
    provider._running_procs[sid] = p_stopped  # type: ignore[assignment]
    provider._stopped_procs.add(p_stopped)  # type: ignore[arg-type]
    await provider._reap_managed_process([sid], p_stopped)  # type: ignore[arg-type]
    assert provider.get_synthetic_error_steps(sid) == []

    # 2. Superseded process exiting after a newer running proc started must NOT record error
    p_old = _FakeProc(102, 1, interrupted_err)
    p_new = _FakeProc(103, None, b"")
    provider._running_procs[sid] = p_new  # type: ignore[assignment]
    await provider._reap_managed_process([sid], p_old)  # type: ignore[arg-type]
    assert provider.get_synthetic_error_steps(sid) == []

    # 3. Even if _recent_cli_errors had a stale entry, running managed proc hides it
    provider._recent_cli_errors[sid] = ("2026-11-30T03:05:35Z", "stale err")
    assert provider.get_synthetic_error_steps(sid) == []

    # 4. Real failure when idle strips noisy mode warning prefix
    provider._running_procs.pop(sid, None)
    provider._recent_cli_errors.clear()
    p_real_fail = _FakeProc(
        104,
        1,
        b"warning: --mode auto is not available for this account; continuing in the default mode.\n"
        b"error: authentication expired\n",
    )
    provider._running_procs[sid] = p_real_fail  # type: ignore[assignment]
    await provider._reap_managed_process([sid], p_real_fail)  # type: ignore[arg-type]
    steps = provider.get_synthetic_error_steps(sid)
    assert len(steps) == 1
    assert "authentication expired" in steps[0].content
    assert "--mode auto is not available" not in steps[0].content


async def test_deck_bind_anonymous_session_dir_and_active_interrupted_guard(tmp_path: Path, monkeypatch) -> None:
    from agy_hub.agent.config import AgentConfig
    from agy_hub.common.sandbox import RootRegistry

    brain_dir = tmp_path / "brain"
    brain_dir.mkdir()
    sid = "ffffffff-ffff-4fff-8fff-fffffffffff2"
    cfg = AgentConfig(
        platform="deck",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(brain_dir),
        db_path=str(tmp_path / "d.db"),
        default_workspace=str(tmp_path),
    )
    provider = DeckEngineProvider(cfg, RootRegistry())

    class _AliveProc:
        def __init__(self, pid: int, returncode: int | None, stderr_bytes: bytes = b"") -> None:
            self.pid = pid
            self.returncode = returncode
            self._stderr = stderr_bytes

        async def communicate(self) -> tuple[bytes, bytes]:
            return b"", self._stderr

    p_late = _AliveProc(201, None)
    key_ref: list[str | None] = [None]
    provider._anonymous_procs.add(p_late)  # type: ignore[arg-type]
    before = provider._snapshot_brain_dirs_sync()
    (brain_dir / sid).mkdir()

    await provider._bind_anonymous_session_dir(p_late, key_ref, before)  # type: ignore[arg-type]
    assert key_ref[0] == sid
    assert provider._running_procs.get(sid) is p_late
    assert p_late not in provider._anonymous_procs

    # Pure interrupted exit while session is still active in DB -> ignored
    async def _always_running(_sid: str) -> bool:
        return True

    monkeypatch.setattr(provider, "is_session_running", _always_running)
    p_ext = _AliveProc(202, 1, b"warning: --mode auto is not available for this account; continuing in the default mode.\nerror: interrupted\n")
    provider._running_procs.pop(sid, None)
    await provider._reap_managed_process([sid], p_ext)  # type: ignore[arg-type]
    assert provider.get_synthetic_error_steps(sid) == []


@pytest.mark.asyncio
async def test_quota_masked_account_and_force_refresh(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    from agy_hub.agent.config import AgentConfig
    from agy_hub.agent.providers.base import mask_account_email
    from agy_hub.agent.providers.deck import DeckEngineProvider
    from agy_hub.agent.providers.windows import WindowsEngineProvider
    from agy_hub.common.sandbox import RootRegistry

    assert mask_account_email("alice.dev@example.com") == "al***@example.com"
    assert mask_account_email("ab@example.com") == "a***@example.com"
    assert mask_account_email("") == ""

    # Deck: reads google_accounts.json masked email and bypasses 300s cache when force=True
    gemini_dir = tmp_path / ".gemini"
    cli_dir = gemini_dir / "antigravity-cli"
    brain_dir = cli_dir / "brain"
    brain_dir.mkdir(parents=True)
    (gemini_dir / "google_accounts.json").write_text('{"active": "member.one@example.com", "old": []}', encoding="utf-8")
    fake_agy = tmp_path / "agy"
    fake_agy.write_text("#!/bin/sh\n", encoding="utf-8")

    deck_cfg = AgentConfig(
        platform="deck",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(brain_dir),
        db_path=str(tmp_path / "deck.db"),
        default_workspace=str(tmp_path),
        agy_bin=str(fake_agy),
    )
    deck = DeckEngineProvider(deck_cfg, RootRegistry())

    calls = 0

    async def fake_cli(args: list[str], timeout: float = 15.0) -> str:
        nonlocal calls
        calls += 1
        assert args == ["usage"]
        pct = 90 if calls == 1 else 85
        if calls >= 2:
            # Simulate agy CLI switching account without updating stale google_accounts.json
            log_dir = cli_dir / "log"
            log_dir.mkdir(parents=True, exist_ok=True)
            (log_dir / "cli-20261204_105534.log").write_text(
                "I1204 10:55:34.231462 1 server_oauth.go:221] "
                "applyAuthResult: email=bob.two@example.com, authMethod=consumer, quotaProject=\n",
                encoding="utf-8",
            )
        return f"Gemini Models\tFive Hour Limit Remaining\t{pct}%\t2026-12-01T11:29:37Z\n"

    monkeypatch.setattr(deck, "_run_cli_query", fake_cli)

    q1 = await deck.fetch_quota()
    assert calls == 1
    assert q1.account_email == "me***@example.com"
    assert abs(q1.groups[0].buckets[0].remaining_fraction - 0.90) < 1e-6

    q2_cached = await deck.fetch_quota(force=False)
    assert calls == 1
    assert abs(q2_cached.groups[0].buckets[0].remaining_fraction - 0.90) < 1e-6

    q3_forced = await deck.fetch_quota(force=True)
    assert calls == 2
    assert q3_forced.account_email == "bo***@example.com"
    assert abs(q3_forced.groups[0].buckets[0].remaining_fraction - 0.85) < 1e-6

    # Windows: combines RetrieveUserQuotaSummary with GetUserStatus masked email & tier
    win = WindowsEngineProvider(
        AgentConfig(platform="windows", internal_secret=TEST_INTERNAL_SECRET),
        RootRegistry(),
    )

    async def fake_rpc(method: str, payload: dict, timeout: float = 5.0):
        if method == "RetrieveUserQuotaSummary":
            return {
                "response": {
                    "groups": [
                        {
                            "displayName": "Gemini Models",
                            "buckets": [
                                {"bucketId": "5h", "displayName": "5h", "window": "5h", "remainingFraction": 0.88}
                            ],
                        }
                    ]
                }
            }
        if method == "GetUserStatus":
            return {
                "userStatus": {
                    "email": "charlie.win@example.com",
                    "userTier": {"name": "Google AI Pro"},
                }
            }
        return {}

    monkeypatch.setattr(win, "_rpc_post", fake_rpc)
    win_q = await win.fetch_quota(force=True)
    assert win_q.account_email == "ch***@example.com"
    assert win_q.account_tier == "Google AI Pro"
    assert len(win_q.groups) == 1


@pytest.mark.asyncio
async def test_deck_session_model_persists_across_subsequent_turns(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import asyncio
    from agy_hub.agent.config import AgentConfig
    from agy_hub.common.sandbox import RootRegistry

    brain_dir = tmp_path / "brain"
    sid = "ffffffff-ffff-4fff-8fff-fffffffffff1"
    write_transcript_step(
        brain_dir,
        sid,
        {
            "step_index": 1,
            "source": "MODEL",
            "type": "PLANNER_RESPONSE",
            "status": "DONE",
            "content": "first reply",
            "model": "gemini-4-hydrogen-high",
        },
    )

    fake_agy = tmp_path / "agy"
    fake_agy.write_text("#!/bin/sh\n", encoding="utf-8")

    cfg = AgentConfig(
        platform="deck",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(brain_dir),
        db_path=str(tmp_path / "deck.db"),
        default_workspace=str(tmp_path),
        agy_bin=str(fake_agy),
    )
    provider = DeckEngineProvider(cfg, RootRegistry())

    recorded_cmds: list[tuple[str, ...]] = []

    class _DoneProc:
        def __init__(self) -> None:
            self.pid = 999
            self.returncode = 0

        async def communicate(self) -> tuple[bytes, bytes]:
            return b"", b""

    async def fake_exec(*cmd: str, **kwargs):
        recorded_cmds.append(cmd)
        return _DoneProc()

    monkeypatch.setattr(asyncio, "create_subprocess_exec", fake_exec)

    # Turn 1: explicit switch to claude-sonnet-4-6
    ack1 = await provider.send_message(sid, "turn 1", model="claude-sonnet-4-6")
    assert ack1.ok
    assert "--model=claude-sonnet-4-6" in recorded_cmds[-1]

    # Turn 2: subsequent call without explicit model must stay on claude-sonnet-4-6
    ack2 = await provider.send_message(sid, "turn 2", model=None)
    assert ack2.ok
    assert "--model=claude-sonnet-4-6" in recorded_cmds[-1]

    # Turn 3: simulate process restart (new provider instance) reading latest MODEL transcript step
    write_transcript_step(
        brain_dir,
        sid,
        {
            "step_index": 2,
            "source": "MODEL",
            "type": "PLANNER_RESPONSE",
            "status": "DONE",
            "content": "claude reply",
            "model": "claude-sonnet-4-6",
        },
    )
    restarted = DeckEngineProvider(cfg, RootRegistry())
    ack3 = await restarted.send_message(sid, "turn 3", model=None)
    assert ack3.ok
    assert "--model=claude-sonnet-4-6" in recorded_cmds[-1]


def test_agent_btw_endpoint_runs_side_question_and_cleans_up(
    tmp_agent_env: dict,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    sid = "main_sess_1"
    app = create_agent_app(
        tmp_agent_env["config"],
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
    )
    client = TestClient(app)

    called: dict[str, str] = {}

    async def _fake_ask_btw(
        self,
        target_sid: str,
        question: str,
        *,
        model: str | None = None,
        history: list | None = None,
        timeout_seconds: float = 90.0,
    ):
        from agy_hub.common.schemas import BtwQuestionResponse

        called["sid"] = target_sid
        called["question"] = question
        return BtwQuestionResponse(
            ok=True,
            answer="401 刷新时只有鉴权失败才踢下线",
            model=model or "gemini-3.8-flash-high",
        )

    from agy_hub.agent.providers.base import BaseEngineProvider

    monkeypatch.setattr(BaseEngineProvider, "ask_btw", _fake_ask_btw)
    path = f"/agent/sessions/{sid}/btw"
    resp = client.post(
        path,
        headers=_signed_headers("POST", path, can_write=True),
        json={"question": "那503会掉线吗", "history": [{"role": "user", "content": "之前问的"}]},
    )
    assert resp.status_code == 200
    body = resp.json()
    assert body["ok"] is True
    assert "401" in body["answer"]
    assert called["sid"] == sid
    assert called["question"] == "那503会掉线吗"


@pytest.mark.asyncio
async def test_deck_default_cli_project_maps_to_general_sessions_and_preserves_subproject(
    tmp_path: Path,
) -> None:
    import sqlite3
    from agy_hub.agent.config import AgentConfig
    from agy_hub.agent.providers.deck import DeckEngineProvider
    from agy_hub.common.sandbox import RootRegistry

    home_dir = tmp_path / "deck_home"
    home_dir.mkdir(parents=True)
    res_dir = home_dir / "Resources"
    res_dir.mkdir()
    brain_dir = home_dir / ".gemini" / "antigravity-cli" / "brain"
    sid_default = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1"
    sid_proj = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee2"
    (brain_dir / sid_default).mkdir(parents=True)
    (brain_dir / sid_proj).mkdir(parents=True)

    db_path = home_dir / ".gemini" / "antigravity-cli" / "conversation_summaries.db"
    conn = sqlite3.connect(db_path)
    conn.execute(
        """
        CREATE TABLE conversation_summaries (
            conversation_id TEXT PRIMARY KEY,
            title TEXT,
            preview TEXT,
            workspace_uris TEXT,
            last_modified_time TEXT,
            project_id TEXT,
            status TEXT,
            not_fully_idle INTEGER
        )
        """
    )
    conn.execute("CREATE TABLE conversations_fts (conversation_id TEXT, project TEXT)")
    conn.execute(
        "INSERT INTO conversation_summaries VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        (
            sid_default,
            "默认目录会话",
            "p1",
            f'["{home_dir.as_uri()}"]',
            "2026-12-04 01:49:07+00:00",
            "default-cli-project",
            "CASCADE_RUN_STATUS_IDLE",
            0,
        ),
    )
    conn.execute(
        "INSERT INTO conversation_summaries VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        (
            sid_proj,
            "子项目会话",
            "p2",
            f'["{res_dir.as_uri()}"]',
            "2026-12-04 01:48:07+00:00",
            "default-cli-project",
            "CASCADE_RUN_STATUS_IDLE",
            0,
        ),
    )
    conn.execute("INSERT INTO conversations_fts VALUES (?, ?)", (sid_default, "CLI Project"))
    conn.execute("INSERT INTO conversations_fts VALUES (?, ?)", (sid_proj, "CLI Project"))
    conn.commit()
    conn.close()

    cfg = AgentConfig(
        platform="deck",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(brain_dir),
        db_path=str(db_path),
        default_workspace=str(home_dir),
    )
    provider = DeckEngineProvider(cfg, RootRegistry())
    tree = await provider.get_session_tree()

    assert "CLI Project" not in tree.projects
    assert [s.id for s in tree.general_sessions] == [sid_default]
    assert "Resources" in tree.projects
    assert [s.id for s in tree.projects["Resources"]] == [sid_proj]


@pytest.mark.asyncio
async def test_deck_ask_btw_cleanup_does_not_delete_concurrent_session(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import asyncio
    import re
    import agy_hub.agent.providers.deck as deck_mod
    from agy_hub.agent.config import AgentConfig
    from agy_hub.common.sandbox import RootRegistry

    brain_dir = tmp_path / "brain"
    brain_dir.mkdir(parents=True)
    agy_bin = tmp_path / "agy"
    agy_bin.write_text("#!/bin/sh\n", encoding="utf-8")

    cfg = AgentConfig(
        platform="deck",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(brain_dir),
        db_path=str(tmp_path / "conversation_summaries.db"),
        default_workspace=str(tmp_path),
        agy_bin=str(agy_bin),
    )
    provider = DeckEngineProvider(cfg, RootRegistry())

    main_sid = "11111111-1111-4111-8111-111111111111"
    (brain_dir / main_sid).mkdir()
    write_transcript_step(
        brain_dir,
        main_sid,
        {"step_index": 0, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "主会话上下文"},
    )

    btw_sid = "22222222-2222-4222-8222-222222222222"
    concurrent_sid = "33333333-3333-4333-8333-333333333333"
    other_btw_sid = "44444444-4444-4444-8444-444444444444"

    class _FakeBtwProc:
        pid = 4242
        returncode = 0

        async def communicate(self) -> tuple[bytes, bytes]:
            return b"ok answer", b""

    async def _fake_exec(*cmd: str, **kwargs: object) -> _FakeBtwProc:
        prompt_arg = cmd[cmd.index("-p") + 1]
        m = re.search(r"request-id:\s*(btw-[a-f0-9]+)", prompt_arg)
        assert m is not None
        nonce = m.group(1)

        # Simulate three sessions appearing concurrently during this /btw execution:
        write_transcript_step(
            brain_dir,
            btw_sid,
            {"step_index": 0, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": f"[request-id: {nonce}]\n问一下"},
        )
        write_transcript_step(
            brain_dir,
            concurrent_sid,
            {"step_index": 0, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "用户在主列表新建的真实会话"},
        )
        write_transcript_step(
            brain_dir,
            other_btw_sid,
            {"step_index": 0, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "[request-id: btw-other999999]\n另一个btw"},
        )
        return _FakeBtwProc()

    monkeypatch.setattr(deck_mod.asyncio, "create_subprocess_exec", _fake_exec)

    resp = await provider.ask_btw(main_sid, "测试并发安全")
    assert resp.ok is True
    assert resp.answer == "ok answer"
    # Only the session owned by this /btw invocation should be purged.
    assert not (brain_dir / btw_sid).exists()
    assert (brain_dir / concurrent_sid).exists()
    assert (brain_dir / other_btw_sid).exists()
    assert (brain_dir / main_sid).exists()


@pytest.mark.asyncio
async def test_deck_ask_btw_timeout_uses_safe_windows_termination(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import asyncio
    import agy_hub.agent.providers.deck as deck_mod
    from agy_hub.agent.config import AgentConfig
    from agy_hub.common.sandbox import RootRegistry

    brain_dir = tmp_path / "brain"
    brain_dir.mkdir(parents=True)
    agy_bin = tmp_path / "agy.exe"
    agy_bin.write_text("stub", encoding="utf-8")

    cfg = AgentConfig(
        platform="deck",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(brain_dir),
        db_path=str(tmp_path / "conversation_summaries.db"),
        default_workspace=str(tmp_path),
        agy_bin=str(agy_bin),
    )
    provider = DeckEngineProvider(cfg, RootRegistry())

    terminated: list[str] = []

    class _HangingProc:
        pid = 5151
        returncode: int | None = None

        async def communicate(self) -> tuple[bytes, bytes]:
            await asyncio.sleep(5)
            return b"", b""

        def terminate(self) -> None:
            terminated.append("terminate")
            self.returncode = 1

        def kill(self) -> None:
            terminated.append("kill")
            self.returncode = 1

        async def wait(self) -> int:
            return 1

    observed_kwargs: list[dict[str, object]] = []

    async def _fake_exec(*cmd: str, **kwargs: object) -> _HangingProc:
        observed_kwargs.append(dict(kwargs))
        return _HangingProc()

    monkeypatch.setattr(deck_mod.sys, "platform", "win32")
    monkeypatch.setattr(deck_mod.asyncio, "create_subprocess_exec", _fake_exec)

    resp = await provider.ask_btw("_none", "会超时吗", timeout_seconds=0.05)
    assert resp.ok is False
    assert "超时" in resp.message
    assert terminated == ["terminate"]
    assert "start_new_session" not in observed_kwargs[0]


@pytest.mark.asyncio
async def test_deck_run_cli_query_skips_systemd_run_on_windows(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import agy_hub.agent.providers.deck as deck_mod
    from agy_hub.agent.config import AgentConfig
    from agy_hub.common.sandbox import RootRegistry

    agy_bin = tmp_path / "agy.exe"
    agy_bin.write_text("stub", encoding="utf-8")
    cfg = AgentConfig(
        platform="deck",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(tmp_path / "brain"),
        db_path=str(tmp_path / "conversation_summaries.db"),
        default_workspace=str(tmp_path),
        agy_bin=str(agy_bin),
    )
    provider = DeckEngineProvider(cfg, RootRegistry())

    calls: list[tuple[str, ...]] = []

    class _OkProc:
        returncode = 0

        async def communicate(self) -> tuple[bytes, bytes]:
            return b"gemini-3.8-flash\tGemini 3.8 Flash\n", b""

    async def _fake_exec(*cmd: str, **kwargs: object) -> _OkProc:
        calls.append(cmd)
        return _OkProc()

    monkeypatch.setattr(deck_mod.sys, "platform", "win32")
    monkeypatch.setattr(deck_mod.shutil, "which", lambda name: "/usr/bin/systemd-run")
    monkeypatch.setattr(deck_mod.asyncio, "create_subprocess_exec", _fake_exec)

    out = await provider._run_cli_query(["models"])
    assert "gemini-3.8-flash" in out
    assert calls == [(str(agy_bin), "models")]


@pytest.mark.asyncio
async def test_ide_ask_btw_uses_native_side_question_rpc_and_ignores_inherited_steps(
    tmp_path: Path,
) -> None:
    import httpx
    from agy_hub.agent.config import AgentConfig
    from agy_hub.agent.providers.windows import IdeEngineProvider
    from agy_hub.common.sandbox import RootRegistry

    parent_sid = "11111111-1111-4111-8111-111111111111"
    side_cid = "99999999-9999-4999-8999-999999999999"
    rpc_log: list[tuple[str, dict]] = []
    state = {"sent": False, "deleted": False}

    def _rpc_handler(request: httpx.Request) -> httpx.Response:
        method = request.url.path.rsplit("/", 1)[-1]
        body = json.loads(request.content.decode("utf-8")) if request.content else {}
        rpc_log.append((method, body))
        if method == "StartCascade":
            assert body["baseTrajectoryIdentifier"] == {"cascadeId": parent_sid}
            assert body["source"] == "CORTEX_TRAJECTORY_SOURCE_INTERACTIVE_CASCADE"
            assert body["trajectoryType"] == "CORTEX_TRAJECTORY_TYPE_SIDE_QUESTION"
            return httpx.Response(200, json={"cascadeId": side_cid})
        if method == "GetCascadeTrajectorySteps":
            inherited = [
                {"type": "CORTEX_STEP_TYPE_USER_INPUT", "status": "CORTEX_STEP_STATUS_DONE"},
                {
                    "type": "CORTEX_STEP_TYPE_PLANNER_RESPONSE",
                    "status": "CORTEX_STEP_STATUS_DONE",
                    "plannerResponse": {"modifiedResponse": "这是父会话的旧回答，绝不能误读"},
                },
            ]
            if not state["sent"]:
                return httpx.Response(200, json={"steps": inherited})
            return httpx.Response(
                200,
                json={
                    "steps": inherited
                    + [
                        {"type": "CORTEX_STEP_TYPE_USER_INPUT", "status": "CORTEX_STEP_STATUS_DONE"},
                        {
                            "type": "CORTEX_STEP_TYPE_PLANNER_RESPONSE",
                            "status": "CORTEX_STEP_STATUS_DONE",
                            "plannerResponse": {"modifiedResponse": "这是原版侧边 /btw 的新回答"},
                        },
                    ]
                },
            )
        if method == "SendUserCascadeMessage":
            assert body["cascadeId"] == side_cid
            assert "父会话在做什么" in body["messageText"]
            state["sent"] = True
            return httpx.Response(200, json={})
        if method == "DeleteCascadeTrajectory":
            assert body["cascadeId"] == side_cid
            state["deleted"] = True
            return httpx.Response(200, json={})
        return httpx.Response(404)

    cfg = AgentConfig(
        platform="windows",
        engine="ide",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(tmp_path / "brain"),
        db_path=str(tmp_path / "conversation_summaries.db"),
        daemon_dir=str(tmp_path / "daemon"),
        default_workspace=str(tmp_path),
    )
    provider = IdeEngineProvider(cfg, RootRegistry(), http_client=httpx.AsyncClient(transport=httpx.MockTransport(_rpc_handler)))
    provider._discover_hub_sync = lambda: {"port": 19999, "csrf_token": "csrf-xyz", "pid": 1234}  # type: ignore[method-assign]

    resp = await provider.ask_btw(parent_sid, "父会话在做什么？")
    assert resp.ok is True
    assert resp.answer == "这是原版侧边 /btw 的新回答"
    assert resp.is_native_branch is True
    assert resp.branch_id == side_cid
    assert state["deleted"] is False


@pytest.mark.asyncio
async def test_session_tree_hides_temporary_btw_sessions(tmp_path: Path) -> None:
    from agy_hub.agent.config import AgentConfig
    from agy_hub.common.sandbox import RootRegistry

    brain_dir = tmp_path / "brain"
    normal_sid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1"
    btw_sid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2"
    (brain_dir / normal_sid).mkdir(parents=True)
    (brain_dir / btw_sid).mkdir(parents=True)

    db_path = tmp_path / "conversation_summaries.db"
    conn = sqlite3.connect(db_path)
    conn.execute(
        """
        CREATE TABLE conversation_summaries (
            conversation_id TEXT PRIMARY KEY,
            title TEXT,
            preview TEXT,
            workspace_uris TEXT,
            last_modified_time TEXT,
            project_id TEXT,
            status TEXT,
            not_fully_idle INTEGER
        )
        """
    )
    conn.execute("CREATE TABLE conversations_fts (conversation_id TEXT, project TEXT)")
    conn.execute(
        "INSERT INTO conversation_summaries VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        (normal_sid, "正常主会话", "hello", "[]", "2026-12-04 10:00:00+00:00", "outside-of-project", "CASCADE_RUN_STATUS_IDLE", 0),
    )
    conn.execute(
        "INSERT INTO conversation_summaries VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        (btw_sid, "[SIDE QUESTION (/btw) — READ-ONLY CONTEXT]", "[request-id: btw-123]", "[]", "2026-12-04 10:01:00+00:00", "outside-of-project", "CASCADE_RUN_STATUS_RUNNING", 1),
    )
    conn.commit()
    conn.close()

    cfg = AgentConfig(
        platform="deck",
        engine="cli",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(brain_dir),
        db_path=str(db_path),
        default_workspace=str(tmp_path),
    )
    provider = DeckEngineProvider(cfg, RootRegistry())
    tree = await provider.get_session_tree()
    assert [s.id for s in tree.general_sessions] == [normal_sid]


def test_workspace_browse_and_open_create(tmp_agent_env: dict, tmp_path: Path) -> None:
    parent_dir = tmp_path / "dev_projects"
    parent_dir.mkdir()
    existing_proj = parent_dir / "alpha_app"
    existing_proj.mkdir()

    app = create_agent_app(
        tmp_agent_env["config"].model_copy(update={"default_workspace": None}),
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
    )
    with TestClient(app) as client:
        # 1. Browse parent directory
        resp = client.get(
            "/agent/workspaces/browse",
            params={"path": str(parent_dir)},
            headers=_signed_headers("GET", "/agent/workspaces/browse"),
        )
        assert resp.status_code == 200
        body = resp.json()
        assert Path(body["current_path"]).resolve() == parent_dir.resolve()
        assert any(d["name"] == "alpha_app" for d in body["directories"])

        # 2. Read-only caller cannot open/create workspace
        ro_resp = client.post(
            "/agent/workspaces/open",
            json={"path": str(existing_proj)},
            headers=_signed_headers("POST", "/agent/workspaces/open", can_write=False),
        )
        assert ro_resp.status_code == 403

        # 3. Create new project folder & register as writable root
        create_resp = client.post(
            "/agent/workspaces/open",
            json={"path": str(parent_dir), "create_name": "beta_service"},
            headers=_signed_headers("POST", "/agent/workspaces/open", can_write=True),
        )
        assert create_resp.status_code == 200
        created_data = create_resp.json()
        assert created_data["ok"] is True
        assert created_data["created"] is True
        assert created_data["name"] == "beta_service"
        assert (parent_dir / "beta_service").is_dir()

        # Registered root is immediately usable in /agent/files/roots
        roots_resp = client.get(
            "/agent/files/roots",
            headers=_signed_headers("GET", "/agent/files/roots"),
        )
        assert roots_resp.status_code == 200
        assert any(r["id"] == created_data["root_id"] and not r["readonly"] for r in roots_resp.json())

        # 4. Reject invalid folder name traversal
        bad_resp = client.post(
            "/agent/workspaces/open",
            json={"path": str(parent_dir), "create_name": "../escape"},
            headers=_signed_headers("POST", "/agent/workspaces/open", can_write=True),
        )
        assert bad_resp.status_code == 400


def test_session_referenced_file_content_allows_only_referenced_nonsensitive(
    tmp_agent_env: dict, tmp_path: Path
) -> None:
    brain_dir: Path = tmp_agent_env["brain_dir"]
    sid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2"

    outside_dir = tmp_path / "outside_skills"
    outside_dir.mkdir()
    ref_file = outside_dir / "SKILL.md"
    ref_file.write_text("# My Custom Skill\nLine 2\n", encoding="utf-8")
    unref_file = outside_dir / "unreferenced.md"
    unref_file.write_text("secret note\n", encoding="utf-8")
    sensitive_dir = outside_dir / ".ssh"
    sensitive_dir.mkdir()
    sensitive_file = sensitive_dir / "id_rsa"
    sensitive_file.write_text("PRIVATE KEY", encoding="utf-8")

    write_transcript_step(
        brain_dir,
        sid,
        {
            "step_index": 1,
            "source": "MODEL",
            "type": "PLANNER_RESPONSE",
            "status": "DONE",
            "content": f"已更新 [SKILL.md]({ref_file.resolve().as_uri()}#L1-L2)",
            "tool_calls": [
                {"name": "read_file", "args": {"Path": str(sensitive_file.resolve())}},
            ],
        },
    )

    app = create_agent_app(
        tmp_agent_env["config"],
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
    )
    with TestClient(app) as client:
        # 1. Referenced non-sensitive file outside workspace is readable via session-content
        ok_resp = client.get(
            "/agent/files/session-content",
            params={"session_id": sid, "path": str(ref_file)},
            headers=_signed_headers("GET", "/agent/files/session-content"),
        )
        assert ok_resp.status_code == 200
        data = ok_resp.json()
        assert data["root_id"] == "__session__"
        assert "My Custom Skill" in data["content"]

        # 2. Unreferenced file outside workspace is still rejected
        deny_resp = client.get(
            "/agent/files/session-content",
            params={"session_id": sid, "path": str(unref_file)},
            headers=_signed_headers("GET", "/agent/files/session-content"),
        )
        assert deny_resp.status_code == 403

        # 3. Sensitive file is always rejected even if mentioned in transcript
        sens_resp = client.get(
            "/agent/files/session-content",
            params={"session_id": sid, "path": str(sensitive_file)},
            headers=_signed_headers("GET", "/agent/files/session-content"),
        )
        assert sens_resp.status_code == 403


def test_receive_node_file_transfer_writes_and_deduplicates(tmp_agent_env: dict) -> None:
    scratch_dir: Path = tmp_agent_env["scratch_dir"]
    app = create_agent_app(
        tmp_agent_env["config"],
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
    )
    with TestClient(app) as client:
        # 1. Read-only caller rejected
        ro_resp = client.post(
            "/agent/files/receive-transfer",
            params={"root_id": "scratch", "sub_path": "inbox", "filename": "demo.txt"},
            content=b"hello transfer",
            headers=_signed_headers("POST", "/agent/files/receive-transfer", can_write=False),
        )
        assert ro_resp.status_code == 403

        # 2. First transfer writes atomically into inbox/demo.txt
        resp1 = client.post(
            "/agent/files/receive-transfer",
            params={"root_id": "scratch", "sub_path": "inbox", "filename": "demo.txt"},
            content=b"hello transfer 1",
            headers=_signed_headers("POST", "/agent/files/receive-transfer", can_write=True),
        )
        assert resp1.status_code == 200
        d1 = resp1.json()
        assert d1["path"] == "inbox/demo.txt"
        assert (scratch_dir / "inbox" / "demo.txt").read_bytes() == b"hello transfer 1"

        # 3. Second transfer without overwrite deduplicates to demo (1).txt
        resp2 = client.post(
            "/agent/files/receive-transfer",
            params={"root_id": "scratch", "sub_path": "inbox", "filename": "demo.txt"},
            content=b"hello transfer 2",
            headers=_signed_headers("POST", "/agent/files/receive-transfer", can_write=True),
        )
        assert resp2.status_code == 200
        d2 = resp2.json()
        assert d2["path"] == "inbox/demo (1).txt"
        assert (scratch_dir / "inbox" / "demo (1).txt").read_bytes() == b"hello transfer 2"


def test_portal_inbox_text_file_and_read_lifecycle(tmp_agent_env: dict) -> None:
    app = create_agent_app(
        tmp_agent_env["config"],
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
    )
    with TestClient(app) as client:
        # 1. Initial health has zero unread portal items
        h0 = client.get("/internal/health", headers=_signed_headers("GET", "/internal/health"))
        assert h0.status_code == 200
        assert h0.json()["portal_unread_count"] == 0
        assert h0.json()["portal_unread_kind"] == "none"

        # 2. Send cross-node text
        t_resp = client.post(
            "/agent/portal/inbox/text",
            headers=_signed_headers("POST", "/agent/portal/inbox/text", can_write=True),
            json={"text": "hello from windows", "from_node": "windows"},
        )
        assert t_resp.status_code == 200
        assert t_resp.json()["kind"] == "text"

        h1 = client.get("/internal/health", headers=_signed_headers("GET", "/internal/health"))
        assert h1.status_code == 200
        assert h1.json()["portal_unread_count"] == 1
        assert h1.json()["portal_unread_kind"] == "text"

        inbox1 = client.get("/agent/portal/inbox", headers=_signed_headers("GET", "/agent/portal/inbox"))
        assert inbox1.status_code == 200
        assert inbox1.json()["unread_count"] == 1
        assert inbox1.json()["items"][0]["content"] == "hello from windows"

        # 3. Receive cross-node file transfer -> updates latest unread kind to file
        f_resp = client.post(
            "/agent/files/receive-transfer",
            params={"root_id": "scratch", "filename": "hello.txt", "from_node": "node_c"},
            content=b"file payload",
            headers=_signed_headers("POST", "/agent/files/receive-transfer", can_write=True),
        )
        assert f_resp.status_code == 200

        h2 = client.get("/internal/health", headers=_signed_headers("GET", "/internal/health"))
        assert h2.status_code == 200
        assert h2.json()["portal_unread_count"] == 2
        assert h2.json()["portal_unread_kind"] == "file"

        # 4. Mark all read clears unread badge & kind
        r_resp = client.post(
            "/agent/portal/inbox/read",
            headers=_signed_headers("POST", "/agent/portal/inbox/read"),
            json={"item_id": ""},
        )
        assert r_resp.status_code == 200
        assert r_resp.json()["unread_count"] == 0
        assert r_resp.json()["latest_unread_kind"] == "none"


def test_portal_config_change_and_history_persistence(tmp_path: Path, tmp_agent_env: dict) -> None:
    cfg_path = tmp_path / "agent_config.json"
    cfg_obj = tmp_agent_env["config"].model_copy(
        update={
            "portal_history_file": str(tmp_path / "portal_history.json"),
        }
    )
    cfg_path.write_text(json.dumps(cfg_obj.model_dump(), ensure_ascii=False), encoding="utf-8")

    custom_dir = tmp_path / "custom_inbox"
    app1 = create_agent_app(
        cfg_obj,
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
        config_path=cfg_path,
    )
    with TestClient(app1) as client1:
        # 1. Default config check (Downloads/TetraSync)
        c0 = client1.get("/agent/portal/config", headers=_signed_headers("GET", "/agent/portal/config"))
        assert c0.status_code == 200
        assert c0.json()["is_custom"] is False
        assert c0.json()["default_transfer_inbox_dir"].endswith("TetraSync")

        # 2. Update transfer_inbox_dir dynamically and persist to agent_config.json
        c1 = client1.post(
            "/agent/portal/config",
            headers=_signed_headers("POST", "/agent/portal/config", can_write=True),
            json={"transfer_inbox_dir": str(custom_dir)},
        )
        assert c1.status_code == 200
        assert c1.json()["is_custom"] is True
        assert Path(c1.json()["transfer_inbox_dir"]).resolve() == custom_dir.resolve()
        saved_cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
        assert Path(saved_cfg["transfer_inbox_dir"]).resolve() == custom_dir.resolve()

        # 3. Receive file via transfer_inbox root -> writes to custom_dir with abs_path
        f_resp = client1.post(
            "/agent/files/receive-transfer",
            params={"root_id": "transfer_inbox", "filename": "report.pdf", "from_node": "deck"},
            content=b"%PDF-1.4 demo",
            headers=_signed_headers("POST", "/agent/files/receive-transfer", can_write=True),
        )
        assert f_resp.status_code == 200
        assert (custom_dir / "report.pdf").read_bytes() == b"%PDF-1.4 demo"

        # 4. Append sent log does not increment unread_count
        l_resp = client1.post(
            "/agent/portal/log",
            headers=_signed_headers("POST", "/agent/portal/log", can_write=True),
            json={
                "direction": "sent",
                "kind": "text",
                "from_node": "windows",
                "to_node": "deck",
                "content": "ping deck",
            },
        )
        assert l_resp.status_code == 200
        inbox1 = client1.get("/agent/portal/inbox", headers=_signed_headers("GET", "/agent/portal/inbox"))
        assert inbox1.status_code == 200
        assert inbox1.json()["unread_count"] == 1
        assert len(inbox1.json()["items"]) == 2

        # 5. Reset to default directory
        c2 = client1.post(
            "/agent/portal/config",
            headers=_signed_headers("POST", "/agent/portal/config", can_write=True),
            json={"transfer_inbox_dir": ""},
        )
        assert c2.status_code == 200
        assert c2.json()["is_custom"] is False

    # 6. Recreate app instance (simulating Agent restart) and verify history survives
    app2 = create_agent_app(
        cfg_obj,
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
        config_path=cfg_path,
    )
    with TestClient(app2) as client2:
        inbox2 = client2.get("/agent/portal/inbox", headers=_signed_headers("GET", "/agent/portal/inbox"))
        assert inbox2.status_code == 200
        assert len(inbox2.json()["items"]) == 2

        sent_only = client2.get(
            "/agent/portal/inbox",
            params={"direction": "sent"},
            headers=_signed_headers("GET", "/agent/portal/inbox"),
        )
        assert sent_only.status_code == 200
        assert len(sent_only.json()["items"]) == 1
        assert sent_only.json()["items"][0]["content"] == "ping deck"

        clr = client2.post(
            "/agent/portal/history/clear",
            headers=_signed_headers("POST", "/agent/portal/history/clear", can_write=True),
        )
        assert clr.status_code == 200
        assert clr.json()["items"] == []
