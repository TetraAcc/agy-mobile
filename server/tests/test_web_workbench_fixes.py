"""Regression tests for Web workbench QA fixes (gzip static serving, font manifest, fallback titles)."""

from __future__ import annotations

import gzip
from pathlib import Path

from fastapi.testclient import TestClient

from agy_hub.agent.providers.base import BaseEngineProvider
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig
from agy_hub.gateway.db import HubDatabase
from tests.conftest import TEST_INTERNAL_SECRET, TEST_SIGNING_SECRET


def test_sanitize_fallback_title_strips_urls_filler_and_dangling_brackets() -> None:
    raw = "请在这台 Steam Deck 上安装并运行 Stash（https://github.com/stashapp/stash）并配置 systemd"
    title = BaseEngineProvider._sanitize_fallback_title(raw)
    assert "http" not in title.lower()
    assert not title.endswith("（")
    assert not title.endswith("(")
    assert "Stash" in title
    assert len(title) <= 27  # max_len=26 + optional ellipsis

    bare_url = "帮我看看 https://example.com/some/very/long/path 这个页面的报错原因\n第二行详情"
    title2 = BaseEngineProvider._sanitize_fallback_title(bare_url)
    assert "http" not in title2.lower()
    assert "\n" not in title2
    assert "这个页面的报错原因" in title2

    auto_prompt = "执行双邮箱每日整理：1) 在 /home/user/dual-mail 运行检查 2) 汇总今日重要待办"
    assert BaseEngineProvider._needs_title_sanitization(auto_prompt) is True
    assert BaseEngineProvider._sanitize_fallback_title(auto_prompt) == "执行双邮箱每日整理"

    # Normal concise titles should remain untouched
    assert BaseEngineProvider._needs_title_sanitization("AGY Remote 视觉风格重设计") is False
    assert BaseEngineProvider._needs_title_sanitization("Fix login timeout") is False


def test_gateway_serves_font_manifest_and_gzipped_main_dart_js(tmp_path: Path) -> None:
    web_dir = tmp_path / "web"
    web_dir.mkdir()
    (web_dir / "index.html").write_text("<html><head></head><body>TetraSync</body></html>", encoding="utf-8")
    payload = ("console.log('TetraSync workbench');\n" * 400).encode("utf-8")
    (web_dir / "main.dart.js").write_bytes(payload)
    fonts_dir = web_dir / "fonts"
    fonts_dir.mkdir()
    (fonts_dir / "SampleMono.ttf").write_bytes(b"\x00\x01\x00\x00" + b"A" * 2048)

    cfg = GatewayConfig(
        db_path=str(tmp_path / "gw.db"),
        signing_secret=TEST_SIGNING_SECRET,
        internal_secret=TEST_INTERNAL_SECRET,
        web_dir=str(web_dir),
    )
    db = HubDatabase(cfg.db_path)
    app = create_gateway_app(cfg, db=db, enable_monitor=False)

    with TestClient(app) as client:
        manifest = client.get("/static-fonts/manifest.json")
        assert manifest.status_code == 200
        assert "SampleMono.ttf" in manifest.json()["files"]

        gz_resp = client.get("/main.dart.js?v=test1", headers={"Accept-Encoding": "gzip"})
        assert gz_resp.status_code == 200
        assert gz_resp.headers.get("content-encoding") == "gzip"
        assert "accept-encoding" in gz_resp.headers.get("vary", "").lower()
        assert gz_resp.content == payload
        # Confirm wire payload was actually compressed
        assert len(gzip.compress(payload, compresslevel=6)) < len(payload)

        raw_resp = client.get("/main.dart.js?v=test1", headers={"Accept-Encoding": "identity"})
        assert raw_resp.status_code == 200
        assert raw_resp.headers.get("content-encoding") is None
        assert raw_resp.content == payload

        idx_resp = client.get("/", headers={"Accept-Encoding": "gzip"})
        assert idx_resp.status_code == 200
        assert idx_resp.headers.get("content-encoding") == "gzip"
        assert 'rel="preload" href="main.dart.js?v=' in idx_resp.text


def test_web_refresh_grace_window_heals_cookie_on_consecutive_reloads(tmp_path: Path) -> None:
    import pytest
    from fastapi import HTTPException

    from agy_hub.gateway.auth import AuthService

    cfg = GatewayConfig(
        db_path=str(tmp_path / "auth_grace.db"),
        signing_secret=TEST_SIGNING_SECRET,
        internal_secret=TEST_INTERNAL_SECRET,
    )
    db = HubDatabase(cfg.db_path)
    db.create_user(
        username="tetra",
        password="password123",
        display_name="Tetra",
        role="admin",
    )
    auth = AuthService(db, cfg)
    _, initial_tokens = auth.login("tetra", "password123", "127.0.0.1", device_info="flutter-web")
    rt1 = initial_tokens.refresh_token

    # Load #1 rotates RT1 -> RT2, but suppose browser aborted before persisting Set-Cookie: RT2
    _, tokens_2 = auth.refresh(rt1, device_info="flutter-web")
    assert tokens_2.refresh_token and tokens_2.refresh_token != rt1

    # Load #2 (first Ctrl+Shift+R) sends stale RT1 within 30s grace window:
    # must succeed AND return a fresh RT3 to heal the browser cookie jar!
    _, tokens_3 = auth.refresh(rt1, device_info="flutter-web")
    assert tokens_3.access_token
    assert tokens_3.refresh_token and tokens_3.refresh_token not in (rt1, tokens_2.refresh_token)

    # Load #3 (second consecutive Ctrl+Shift+R) sends RT1 again within grace window:
    # follows the 2-hop chain RT1 -> RT2 -> RT3 and heals with RT4!
    _, tokens_4 = auth.refresh(rt1, device_info="flutter-web")
    assert tokens_4.access_token
    assert tokens_4.refresh_token and tokens_4.refresh_token != tokens_3.refresh_token

    # Subsequent refresh using healed RT4 works normally
    _, tokens_5 = auth.refresh(tokens_4.refresh_token, device_info="flutter-web")
    assert tokens_5.refresh_token

    # Explicit logout breaks replacement chain -> replaying revoked RT5 returns 401 "revoked"
    # without collaterally revoking other independent browser sessions.
    _, browser_b_tokens = auth.login("tetra", "password123", "127.0.0.1", device_info="flutter-web")
    auth.logout(tokens_5.refresh_token)
    with pytest.raises(HTTPException) as exc_info:
        auth.refresh(tokens_5.refresh_token, device_info="flutter-web")
    assert exc_info.value.status_code == 401
    assert "revoked" in str(exc_info.value.detail).lower()

    # Independent Browser B session must still be completely unaffected!
    _, browser_b_next = auth.refresh(browser_b_tokens.refresh_token, device_info="flutter-web")
    assert browser_b_next.refresh_token

    # Genuine reuse (after 30s grace window) in Browser A revokes ONLY Browser A's family,
    # NEVER revoking independent Browser B's active session!
    import time
    from agy_hub.common.security import hash_token

    _, browser_a1 = auth.login("tetra", "password123", "127.0.0.1", device_info="flutter-web")
    _, browser_a2 = auth.refresh(browser_a1.refresh_token, device_info="flutter-web")
    with db._open() as conn:
        conn.execute(
            "UPDATE refresh_sessions SET revoked_at = ? WHERE token_hash = ?",
            (time.time() - 40.0, hash_token(browser_a1.refresh_token)),
        )
        conn.commit()
    with pytest.raises(HTTPException) as reuse_exc:
        auth.refresh(browser_a1.refresh_token, device_info="flutter-web")
    assert reuse_exc.value.status_code == 401
    assert "reuse" in str(reuse_exc.value.detail).lower()

    # Browser A's successor is revoked...
    with pytest.raises(HTTPException) as a2_exc:
        auth.refresh(browser_a2.refresh_token, device_info="flutter-web")
    assert a2_exc.value.status_code == 401

    # ...while independent Browser B keeps working seamlessly!
    _, browser_b_still_ok = auth.refresh(browser_b_next.refresh_token, device_info="flutter-web")
    assert browser_b_still_ok.refresh_token
    db.close()
