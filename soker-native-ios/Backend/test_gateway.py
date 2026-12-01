import datetime as dt
import tempfile
import unittest
import json
import threading
import urllib.request
import urllib.error
import uuid
from pathlib import Path
from unittest.mock import patch

import gateway


class ReportTests(unittest.TestCase):
    def test_semantic_markdown_cleanup_and_clawbot_capabilities(self):
        source = "# 一条消息\n---\n- **周明**（文章）：有更新✨\n> 客户原话\n| 表 | 格 |\n```python\nprint(1)\n```\n**这段文字太长不能全部加粗**"
        expected = "一条消息\n\n• 「周明」（文章）：有更新\n▏ 客户原话\n\n这段文字太长不能全部加粗"
        self.assertEqual(gateway.plain(source), expected)
        self.assertEqual(gateway.plain(source, supports_bold=True), expected.replace("「周明」", "**周明**"))

    def test_markdown_and_unreadable_evidence(self):
        moment = dict(id="m1", contactID="c1", name="周明", signal="link", hoursAgo=1, copy="客户原话",
                      article=dict(title="成本", caption="还在算", body=None, findings="不要补写的结论"))
        result = gateway.report([moment], "早")
        self.assertIn("正文没能打开", result)
        self.assertNotIn("不要补写的结论", result)
        self.assertIn("• 「周明」", gateway.plain(result))
        self.assertNotIn("**", gateway.plain(result))

    def test_priority_cap_and_backoff(self):
        now = dt.datetime(2026, 12, 1, 9, tzinfo=gateway.ZONE)
        state = [
            dict(id="rain", kind="social", body="要下雨了。", ageHours=1),
            dict(id="reply", kind="reply", body="周明回了你。", ageHours=1),
            dict(id="read", kind="progress", body="刚看完名单。", ageHours=1),
        ]
        with tempfile.TemporaryDirectory() as temp, patch.object(gateway, "DB", str(Path(temp) / "test.db")):
            gateway.initialize()
            with gateway.db() as conn:
                for i in range(3):
                    gateway.proactive(conn, "demo", state, now + dt.timedelta(minutes=i), 0)
                ids = [r["id"] for r in conn.execute("SELECT id FROM messages ORDER BY created")]
                self.assertEqual(ids, ["proactive:reply", "proactive:read"])
                gateway.proactive(conn, "demo", state, now + dt.timedelta(days=1), 0)
                self.assertEqual(conn.execute("SELECT COUNT(*) FROM messages").fetchone()[0], 2)
                gateway.proactive(conn, "demo", state, now + dt.timedelta(days=4), 0)
                self.assertEqual(conn.execute("SELECT COUNT(*) FROM messages").fetchone()[0], 3)

    def test_scheduler_waits_until_quiet_hours_end_and_only_sends_once(self):
        now = dt.datetime(2026, 12, 1, 7, tzinfo=gateway.ZONE)
        profile = dict(id="demo", last_day=None, first_due=now.timestamp() - 5, missed=0, quiet_runs=0,
                       settings='{"scope":["work"],"priority":[],"reportTime":"08:30","pushBound":true}')
        sent = []

        def provider(path, profile, payload=None):
            if path == "snapshot":
                return dict(connected=True, clawbotBound=True, moments=[])
            sent.append(payload)
            return {"status": "delivered"}

        with tempfile.TemporaryDirectory() as temp, patch.object(gateway, "DB", str(Path(temp) / "test.db")), patch.object(gateway, "provider", provider):
            gateway.initialize()
            with gateway.db() as conn:
                conn.execute("INSERT INTO profiles(id,settings,first_due) VALUES(?,?,?)",
                             (profile["id"], profile["settings"], profile["first_due"]))
            gateway.process(profile, now)
            self.assertFalse(sent)
            awake = now + dt.timedelta(minutes=31)
            gateway.process(profile, awake)
            gateway.process(profile, awake)
            self.assertEqual(len(sent), 1)
            self.assertEqual(sent[0]["idempotencyKey"], "first:2026-12-01")

    def test_http_first_look_refuses_disconnected_provider_then_accepts_and_resets(self):
        installation = str(uuid.uuid4())
        connected = False

        def provider(path, profile, payload=None):
            self.assertEqual(profile, installation)
            self.assertEqual(path, "snapshot")
            return {"connected": connected}

        with tempfile.TemporaryDirectory() as temp, patch.object(gateway, "DB", str(Path(temp) / "test.db")), patch.object(gateway, "provider", provider), patch.object(gateway, "TOKEN", "test-token"):
            gateway.initialize()
            with gateway.ThreadingHTTPServer(("127.0.0.1", 0), gateway.Gateway) as server:
                thread = threading.Thread(target=server.serve_forever)
                thread.start()
                try:
                    def post(path, payload):
                        request = urllib.request.Request(
                            f"http://127.0.0.1:{server.server_port}/{path}",
                            data=json.dumps(payload).encode(),
                            headers={"Authorization": "Bearer test-token", "X-Soker-Installation": installation},
                        )
                        with urllib.request.urlopen(request, timeout=4) as response:
                            return json.load(response)

                    settings = {"reportTime": "08:30", "scope": ["work"], "priority": [], "pushBound": False}
                    with self.assertRaises(urllib.error.HTTPError) as error:
                        post("first-look", settings)
                    self.assertEqual(error.exception.code, 409)
                    connected = True
                    self.assertEqual(post("first-look", settings)["id"], installation)
                    with gateway.db() as conn:
                        profile = conn.execute("SELECT * FROM profiles").fetchone()
                    self.assertIsNotNone(profile["first_due"])
                    post("reset", {})
                    gateway.process(profile, dt.datetime.fromtimestamp(profile["first_due"], gateway.ZONE).replace(hour=10) + dt.timedelta(days=1))
                    with gateway.db() as conn:
                        self.assertEqual(conn.execute("SELECT COUNT(*) FROM messages").fetchone()[0], 0)
                finally:
                    server.shutdown()
                    thread.join()


if __name__ == "__main__":
    unittest.main()
