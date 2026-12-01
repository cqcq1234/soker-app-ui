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
        self.assertIn("暂未读到正文，可按标题切入", result)
        self.assertNotIn("不要补写的结论", result)
        self.assertIn("• 「周明」", gateway.plain(result))
        self.assertNotIn("**", gateway.plain(result))

    def test_report_details_persist_for_app_and_flatten_for_wechat(self):
        now = dt.datetime(2026, 12, 1, 8, tzinfo=gateway.ZONE)
        row = dict(id="article", contactID="p", name="周明", shortAction="转了长文", signal="link",
                   hoursAgo=1, copy="预算还在算", article=dict(title="成本", caption="预算还在算", body=None,
                                                        findings="不该展示", icebreaker="不该建议", originalURL="https://mp.weixin.qq.com/s/test-article"))
        ad = dict(id="ad", contactID="p", name="周明", signal="advertising", hoursAgo=2)
        body, details = gateway.report_message([row, ad], "早", {"priority": ["p"], "scopeCount": 2})
        self.assertEqual(details["report"]["sections"][0]["title"], "重点先看")
        self.assertEqual(details["report"]["adNote"], "另外跳过了 1 条硬广。")
        preview = details["report"]["sections"][0]["cards"][0]["article"]
        self.assertEqual(preview["originalURL"], row["article"]["originalURL"])
        self.assertIsNone(gateway.article_link("https://mp.weixin.qq.com/"))
        self.assertIsNone(preview["findings"])
        self.assertIsNone(preview["icebreaker"])
        self.assertEqual(details["targets"][0]["id"], "article")
        self.assertIn("▏ 预算还在算", gateway.plain(body))
        self.assertEqual(len(details["suggested_replies"]), 3)
        with tempfile.TemporaryDirectory() as temp, patch.object(gateway, "DB", str(Path(temp) / "test.db")):
            gateway.initialize()
            with gateway.db() as conn:
                gateway.add(conn, "test", "daily", body, "daily", now, details)
                stored = conn.execute("SELECT body,details FROM messages").fetchone()
                self.assertEqual(json.loads(stored["details"]), details)
                self.assertEqual(stored["body"], gateway.clean_markdown(body))
        self.assertEqual(gateway.suggestions(["再随意点", "再随意点", "测试API", "好✨", "发第1句"]), ["再随意点", "发第1句"])
        self.assertEqual(gateway.clean_markdown("### 今天 ###\n名 | 量\n--- | ---\n鱼 | 1\n\n- [x] __事实__\n - > > 客户原话"),
                         "今天\n\n- 事实\n> 客户原话")

    def test_latest_customer_selection_overrides_an_old_tag_and_includes_a_transferred_lead(self):
        now = dt.datetime(2026, 12, 1, 8, tzinfo=gateway.ZONE)
        settings = {"scope": ["old-tag"], "watchedIDs": ["new"], "priority": ["new"], "reportTime": "08:00"}
        rows = [dict(id=person, name=name, contactID=person, tags=tags, signal="question", visible=True,
                     hoursAgo=1, copy="怎么走比较方便？")
                for person, name, tags in [("old", "林女士", ["old-tag"]), ("new", "陈厂长", [])]]
        with tempfile.TemporaryDirectory() as temp, patch.object(gateway, "DB", str(Path(temp) / "test.db")), \
             patch.object(gateway, "provider", return_value={"connected": True, "moments": rows}):
            gateway.initialize()
            with gateway.db() as conn:
                conn.execute("INSERT INTO profiles(id,settings) VALUES(?,?)", ("test", json.dumps(settings)))
                profile = conn.execute("SELECT * FROM profiles").fetchone()
            gateway.process(profile, now)
            with gateway.db() as conn:
                messages = conn.execute("SELECT body,details FROM messages").fetchall()
            self.assertEqual(len(messages), 2)
            for message in messages:
                self.assertIn("陈厂长", message["body"])
                self.assertNotIn("林女士", message["body"])
                self.assertEqual(json.loads(message["details"])["targets"][0]["customerID"], "new")

    def test_reports_use_one_ordered_heading_per_level_including_saved_reports(self):
        rows = [dict(id=name, contactID=name, name=name, shortAction="提问", signal="question", hoursAgo=i,
                     copy="什么时候方便？") for i, name in enumerate(["周明", "赵景明", "陈雨桐"])]
        body, details = gateway.report_message(rows, "早", {"priority": ["周明", "陈雨桐"]})
        sections = details["report"]["sections"]
        self.assertEqual([s["title"] for s in sections], ["重点先看", "顺手推进"])
        self.assertEqual([c["title"] for c in sections[0]["cards"]], ["周明", "陈雨桐"])
        self.assertEqual(body.count("重点先看 · 重要客户"), 1)
        details["report"]["sections"] = [sections[1], {"title": "重点先看 · 回了你", "cards": sections[0]["cards"][:1]},
                                         {"title": "重点先看 · 重要客户", "cards": sections[0]["cards"]}]
        old = {"details": json.dumps(details), "body": "旧消息", "id": "saved", "pushed": 0}
        restored = gateway.outbound_message(old)
        self.assertEqual(restored["report"]["sections"], sections)
        self.assertEqual(restored["body"], body)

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
