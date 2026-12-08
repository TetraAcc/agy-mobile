from __future__ import annotations

import json
import sqlite3
import tempfile
import unittest
from pathlib import Path

from fastapi.testclient import TestClient

from agy_hub.agent.app import create_agent_app
from agy_hub.agent.config import AgentConfig
from agy_hub.agent.providers.deck import DeckEngineProvider
from agy_hub.common.sandbox import RootRegistry
from agy_hub.common.security import sign_internal_request

_SECRET = "test-internal-secret-for-upload-cleanup-0123456789"


def _signed(method: str, path: str, body: bytes = b"") -> dict[str, str]:
    del body
    return sign_internal_request(
        secret=_SECRET,
        method=method,
        path=path,
        user="tester",
        permissions=json.dumps({"can_write": True, "can_delete": False}),
    )


class TestUploadCancelCleanup(unittest.TestCase):
    def test_upload_then_remove_and_block_traversal(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            db_path = root / "state.vscdb"
            brain_dir = root / "brain"
            brain_dir.mkdir(parents=True, exist_ok=True)
            conn = sqlite3.connect(db_path)
            conn.execute("CREATE TABLE ItemTable (key TEXT PRIMARY KEY, value TEXT)")
            conn.commit()
            conn.close()

            cfg = AgentConfig(
                node_id="test_node",
                node_name="Test",
                internal_secret=_SECRET,
                db_path=str(db_path),
                brain_dir=str(brain_dir),
            )
            reg = RootRegistry()
            provider = DeckEngineProvider(cfg, reg)
            app = create_agent_app(cfg, provider=provider, registry=reg)

            with TestClient(app) as client:
                up_path = "/agent/sessions/sess-1/uploads"
                r_up = client.post(
                    up_path,
                    files={"file": ("snap.png", b"\x89PNG\r\n\x1a\nfake", "image/png")},
                    headers=_signed("POST", up_path),
                )
                self.assertEqual(r_up.status_code, 200)
                up_data = r_up.json()
                saved = Path(up_data["abs_path"])
                self.assertTrue(saved.exists())

                # Path traversal must be rejected (403)
                rm_path = "/agent/sessions/sess-1/uploads/remove"
                bad_body = json.dumps({"path": "../state.vscdb"}).encode("utf-8")
                r_bad = client.post(
                    rm_path,
                    content=bad_body,
                    headers={**_signed("POST", rm_path, bad_body), "Content-Type": "application/json"},
                )
                self.assertEqual(r_bad.status_code, 403)
                self.assertTrue(saved.exists())

                # Normal cancel cleanup removes file (even with can_delete=False, can_write=True)
                ok_body = json.dumps({"path": up_data["path"]}).encode("utf-8")
                r_rm = client.post(
                    rm_path,
                    content=ok_body,
                    headers={**_signed("POST", rm_path, ok_body), "Content-Type": "application/json"},
                )
                self.assertEqual(r_rm.status_code, 200)
                self.assertEqual(r_rm.json()["message"], "removed")
                self.assertFalse(saved.exists())

                # Second removal is idempotent
                r_rm2 = client.post(
                    rm_path,
                    content=ok_body,
                    headers={**_signed("POST", rm_path, ok_body), "Content-Type": "application/json"},
                )
                self.assertEqual(r_rm2.status_code, 200)
                self.assertEqual(r_rm2.json()["message"], "not_found")
