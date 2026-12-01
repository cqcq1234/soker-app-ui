"""Durable Soker scheduler and adapter for an authorized WeChat/Douyin provider."""
import datetime as dt
import hmac
import json
import logging
import os
import re
import sqlite3
import threading
import time
import urllib.request
import uuid
from pathlib import Path
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from zoneinfo import ZoneInfo

ZONE = ZoneInfo("Asia/Shanghai")
TOKEN = os.environ.get("SOKER_GATEWAY_TOKEN", "")
UPSTREAM = os.environ.get("SOKER_PROVIDER_URL", "").rstrip("/")
UPSTREAM_TOKEN = os.environ.get("SOKER_PROVIDER_TOKEN", "")
DB = os.environ.get("SOKER_DATABASE", "soker.sqlite3")
INTERACTION_LOCK = threading.Lock()
DELIVERY_LOCK = threading.Lock()
PRIORITY = {"reply": 0, "recurring": 1, "progress": 2, "social": 3}
BANNED = re.compile("ocr|云电脑|云端微信|rpa|api|抓取失败|报错|超时码|综上所述|建议您|赋能|闭环|👍|❤️|✨|🎉", re.I)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def provider(path, installation, payload=None):
    if not UPSTREAM.startswith("https://") or not UPSTREAM_TOKEN:
        raise RuntimeError("Authorized provider unavailable")
    headers = {"Authorization": "Bearer " + UPSTREAM_TOKEN, "X-Soker-Installation": installation,
               "Content-Type": "application/json"}
    req = urllib.request.Request(f"{UPSTREAM}/{path}",
                                 None if payload is None else json.dumps(payload).encode(), headers)
    with urllib.request.build_opener(NoRedirect()).open(req, timeout=30) as response:
        return json.load(response)


def model_wording(draft, tone):
    url = os.environ.get("SOKER_LLM_URL", "").rstrip("/")
    key = os.environ.get("SOKER_LLM_KEY", "")
    model = os.environ.get("SOKER_LLM_MODEL", "")
    if not url.startswith("https://") or not key or not model:
        return draft
    if not url.endswith("/chat/completions"):
        url += "/chat/completions"
    prompt = (Path(__file__).resolve().parent.parent / "Sources/Resources/SokerPrompt.md").read_text()
    prompt = prompt.replace("{{tone_style}}", tone)
    payload = {
        "model": model, "response_format": {"type": "json_object"},
        "messages": [
            {"role": "system", "content": prompt + "\n保持给定提纲中的事实与顺序，不补写数字或未读到的正文。pending_action.type 固定为 none。"},
            {"role": "user", "content": draft},
        ],
    }
    try:
        request = urllib.request.Request(url, json.dumps(payload).encode(),
                                         {"Authorization": "Bearer " + key, "Content-Type": "application/json"})
        with urllib.request.build_opener(NoRedirect()).open(request, timeout=15) as response:
            answer = json.load(response)["choices"][0]["message"]["content"].strip()
        fence = chr(96) * 3
        if answer.startswith(fence) and answer.endswith(fence):
            answer = answer[3:-3].removeprefix("json").strip()
        output = json.loads(answer)
        body = clean_markdown(output["reply_markdown"])
        if output["pending_action"]["type"] != "none" or not valid(body):
            return draft
        names = re.findall(r"\*\*([^*]+)\*\*", draft)
        if any(name not in body for name in names):
            return draft
        positions = [body.index(name) for name in names]
        if positions != sorted(positions):
            return draft
        if not set(re.findall(r"\d+(?:\.\d+)?%?", body)) <= set(re.findall(r"\d+(?:\.\d+)?%?", draft)):
            return draft
        if "正文没能打开" in draft and "正文没能打开" not in body:
            return draft
        return body
    except (OSError, ValueError, KeyError, IndexError, TypeError, AttributeError):
        return draft


def db():
    connection = sqlite3.connect(DB, timeout=10)
    connection.row_factory = sqlite3.Row
    return connection


def initialize():
    with db() as conn:
        conn.executescript("""
            PRAGMA journal_mode=WAL;
            CREATE TABLE IF NOT EXISTS profiles (
                id TEXT PRIMARY KEY, settings TEXT NOT NULL, first_due REAL, last_day TEXT,
                missed INTEGER NOT NULL DEFAULT 0, quiet_runs INTEGER NOT NULL DEFAULT 0);
            CREATE TABLE IF NOT EXISTS messages (
                profile TEXT NOT NULL, id TEXT NOT NULL, body TEXT NOT NULL, kind TEXT NOT NULL,
                created REAL NOT NULL, pushed INTEGER NOT NULL DEFAULT 0, seen INTEGER NOT NULL DEFAULT 0,
                PRIMARY KEY(profile,id));
            CREATE TABLE IF NOT EXISTS interactions (
                profile TEXT NOT NULL, key TEXT NOT NULL, PRIMARY KEY(profile,key));
        """)


def quiet(now):
    local = now.astimezone(ZONE)
    return (local.hour, local.minute) >= (22, 30) or (local.hour, local.minute) < (7, 30)


def clean_markdown(body, plain_only=False):
    rules = [
        (r"(?ms)^[ \t]*(?:\x60{3}|~~~)[^\n]*\n.*?(?:\n?[ \t]*(?:\x60{3}|~~~)[ \t]*$|\Z)", ""),
        (r"(?m)^[ \t]*(?:[-*_][ \t]*){3,}$", ""),
        (r"(?m)^[ \t]*\|.*$|^[ \t]*[^\n|]+\|[^\n]*\|[^\n]*$", ""),
        (r"(?m)^[ \t]*#{1,6}[ \t]+", ""),
        (r"!?\[([^\]\n]*)\]\([^\n)]*\)", r"\1"),
        (r"</?[A-Za-z][^>\n]*>", ""),
        (r"(?m)^[ \t]*(?:>[ \t]*)+(?=\S)", "> "),
        (r"(?m)^[ \t]*(?:(?:[-+*]|[0-9]+[.)])[ \t]+)+(?=(?:[-+*]|[0-9]+[.)])[ \t]+)", ""),
        (r"(?m)^[ \t]*[-+*][ \t]+", "- "),
        (r"(?m)^[ \t]*([0-9]+)[.)][ \t]+", r"\1. "),
        (r"(?m)^(> )[ \t]*(?:[-+*]|[0-9]+[.)])[ \t]+", r"\1"),
        (r"[0-9#*]?\ufe0f?\u20e3|[\U0001f1e6-\U0001f1ff\U0001f300-\U0001faff\u2600-\u27bf\u200d\ufe0f]", ""),
    ]
    body = body.replace("\r\n", "\n")
    for pattern, replacement in rules:
        body = re.sub(pattern, replacement, body)

    def line_copy(line):
        parts = line.split("**")
        for index, part in enumerate(parts):
            text = re.sub(r"[*~\x60]|(?<!\w)_(?=\S)|(?<=\S)_(?!\w)", "", part)
            bold = (not plain_only and not line.startswith("> ") and index % 2 and index < len(parts) - 1
                    and 2 <= len(text) <= 8 and not re.search(r"[。！？!?，,；;：:]|^\s|\s$", text))
            parts[index] = f"**{text}**" if bold else text
        copy = "".join(parts)
        return re.sub(r"^(?:> |- |[0-9]+\. )", "", copy) if plain_only else copy

    return re.sub(r"\n{3,}", "\n\n", "\n".join(line_copy(line).rstrip() for line in body.split("\n"))).strip()


def plain(body, supports_bold=False):
    body = re.sub(r"(?m)^> ", "▏ ", clean_markdown(body))
    body = re.sub(r"(?m)^- ", "• ", body)
    return body if supports_bold else re.sub(r"\*\*([^*\n]+)\*\*", r"「\1」", body)


def valid(body):
    return isinstance(body, str) and 0 < len(body.strip()) <= 300 and not BANNED.search(body)


def report(moments, span):
    priority = {"reply": 0, "link": 1, "question": 2, "image": 3}
    rows = sorted(moments, key=lambda row: (priority.get(row["signal"], 9), row["hoursAgo"]))
    seen = set()
    lines = []
    for row in rows:
        signal = row["signal"]
        if signal not in priority or row["contactID"] in seen or (signal == "image" and not row.get("imageObservation")):
            continue
        seen.add(row["contactID"])
        article = row.get("article") or {}
        if signal == "link" and not article.get("body"):
            line = f"转了《{article.get('title', '一篇文章')}》，配文「{article.get('caption', '')}」。正文没能打开。"
        else:
            line = article.get("findings") or row.get("imageObservation") or row["copy"]
        if valid(line) and valid(row["name"]):
            lines.append(f"- **{row['name']}**（{dict(reply='回复', link='文章', question='提问', image='图片')[signal]}）：{line[:65]}")
        if len(lines) == 3:
            break
    if not lines:
        light = next((row for row in rows if row["signal"] == "everyday" and not row.get("sensitive")
                      and valid(row["copy"]) and valid(row["name"])), None)
        return "客户这边挺安静。" + (f"\n\n顺便看到 **{light['name']}** {light['copy'][:75]}" if light else "")
    return f"{span}，这几件值得先看。\n\n" + "\n".join(lines) + "\n\n想先看看哪位？"


def vip_notice(moment):
    article = moment.get("article") or {}
    excerpt = article.get("caption") or moment.get("copy", "")
    opening = f"{moment['name']}刚有条新动态。"
    quote = f"\n\n> {excerpt[:120]}" if excerpt else ""
    return opening + quote + "\n\n有空可以顺着这件事问一句。"


def add(conn, profile, key, body, kind, now):
    body = clean_markdown(body, plain_only=kind == "proactive")
    if valid(body):
        conn.execute("INSERT OR IGNORE INTO messages(profile,id,body,kind,created) VALUES(?,?,?,?,?)",
                     (profile, key, body, kind, now.timestamp()))


def proactive(conn, profile, events, now, missed):
    if missed >= 3:
        return
    recent = conn.execute("SELECT * FROM messages WHERE profile=? AND kind='proactive' ORDER BY created DESC",
                          (profile,)).fetchall()
    today = now.astimezone(ZONE).date()
    if sum(dt.datetime.fromtimestamp(row["created"], ZONE).date() == today for row in recent) >= 2:
        return
    unacknowledged = 0
    for row in recent:
        if row["seen"]:
            break
        unacknowledged += 1
    if unacknowledged >= 2:
        days = 3 if unacknowledged == 2 else 7
        if now.timestamp() - recent[0]["created"] < days * 86400:
            return
    eligible = [item for item in events if item.get("kind") in PRIORITY and valid(item.get("body"))
                and item.get("ageHours", 999) <= (4 if item["kind"] == "social" else 168)]
    for item in sorted(eligible, key=lambda event: PRIORITY[event["kind"]]):
        key = "proactive:" + item["id"]
        if any(row["id"] == key for row in recent):
            continue
        body = item["body"] if item["kind"] == "reply" else f"顺便跟你说个发现…\n\n{item['body']} 空了再看就行。"
        add(conn, profile, key, body, "proactive", now)
        return


def process(profile, now):
    ID = profile["id"]
    settings = json.loads(profile["settings"])
    if quiet(now):
        return
    snapshot = provider("snapshot", ID)
    if not snapshot.get("connected"):
        return
    local = now.astimezone(ZONE)
    today = local.date().isoformat()
    scope = set(settings["scope"])
    moments = [item for item in snapshot.get("moments", []) if item.get("visible")
               and scope.intersection(item.get("tags", [])) and item["hoursAgo"] <= 168]
    first = profile["first_due"] is not None and now.timestamp() >= profile["first_due"]
    daily = profile["first_due"] is None and profile["last_day"] != today and local.strftime("%H:%M") >= settings["reportTime"]
    missed = profile["missed"]
    with db() as conn:
        conn.execute("BEGIN IMMEDIATE")
        current = conn.execute("SELECT * FROM profiles WHERE id=?", (ID,)).fetchone()
        if current is None or dict(current) != dict(profile):
            return
        if first or daily:
            latest = conn.execute("SELECT seen FROM messages WHERE profile=? AND kind='daily' ORDER BY created DESC LIMIT 1",
                                  (ID,)).fetchone()
            if daily:
                missed = missed + 1 if latest and not latest["seen"] else 0
            window = 48 if first else 168 if missed >= 3 else 96 if profile["quiet_runs"] >= 3 else 24
            if first or missed < 3 or local.weekday() in (0, 3):
                label = {24: "早", 48: "刚翻完最近两天", 96: "这四天的动静放一起看", 168: "这几天合在一起看"}[window]
                draft = report([m for m in moments if m["hoursAgo"] <= window], label)
                add(conn, ID, ("first:" if first else "daily:") + today,
                    model_wording(draft, settings.get("tone", "playful")), "daily", now)
            quiet_day = not any(m["hoursAgo"] <= 24 and m["signal"] in ("reply", "question", "link") for m in moments)
            runs = profile["quiet_runs"] + 1 if quiet_day and profile["quiet_runs"] < 3 else 0
            conn.execute("UPDATE profiles SET first_due=NULL,last_day=?,missed=?,quiet_runs=? WHERE id=?",
                         (today, missed, runs, ID))
        events = list(snapshot.get("proactiveEvents", []))
        signals = {}
        for moment in moments:
            article = moment.get("article") or {}
            topic = moment.get("topic") or article.get("title")
            if (moment["signal"] in ("link", "like") and topic and not moment.get("sensitive")
                    and moment["contactID"] not in settings["priority"]):
                signals.setdefault((moment["contactID"], topic), {})[moment["id"]] = moment
        for (_, topic), matches in signals.items():
            if len(matches) >= 2:
                earliest = max(matches.values(), key=lambda item: item["hoursAgo"])
                events.append(dict(id=f"signal:{earliest['id']}", kind="recurring", ageHours=earliest["hoursAgo"],
                                   body=f"**{earliest['name']}** 这周两次关注「{topic[:35]}」。可以考虑设为重点。"))
        for m in moments:
            if m["contactID"] in settings["priority"] and m["signal"] in ("reply", "question", "link") and m["hoursAgo"] < 12:
                add(conn, ID, "vip:" + m["id"], vip_notice(m), "vip", now)
            elif m["signal"] == "reply" and m.get("interactionID") and not m.get("sensitive") and m["hoursAgo"] < 72:
                events.append(dict(id=m["id"], kind="reply", ageHours=m["hoursAgo"],
                                   body=f"**{m['name']}** 回了你，{m['copy']}"))
        proactive(conn, ID, events, now, missed)
        waiting = conn.execute("""SELECT * FROM messages WHERE profile=? AND pushed=0 AND created>?
                                  ORDER BY created LIMIT 20""", (ID, now.timestamp() - 86400)).fetchall()
    if settings.get("pushBound") and snapshot.get("clawbotBound"):
        for item in waiting:
            content = plain(item["body"], supports_bold=bool(snapshot.get("clawbotMarkdown")))
            with DELIVERY_LOCK:
                with db() as conn:
                    active = conn.execute("SELECT settings FROM profiles WHERE id=?", (ID,)).fetchone()
                if not active or not json.loads(active["settings"]).get("pushBound"):
                    return
                receipt = provider("notice", ID, {"idempotencyKey": item["id"], "body": content})
                if receipt.get("status") == "delivered":
                    with db() as conn:
                        conn.execute("UPDATE messages SET pushed=1 WHERE profile=? AND id=?", (ID, item["id"]))


def worker():
    while True:
        with db() as conn:
            profiles = conn.execute("SELECT * FROM profiles").fetchall()
        for profile in profiles:
            try:
                process(profile, dt.datetime.now(dt.timezone.utc))
            except (OSError, RuntimeError, ValueError, TypeError, KeyError, sqlite3.Error):
                logging.info("Profile will be retried")
        time.sleep(15)


class Gateway(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, code, data):
        content = json.dumps(data, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(content)))
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(content)

    def dispatch(self, method):
        if not TOKEN or not hmac.compare_digest(self.headers.get("Authorization", ""), "Bearer " + TOKEN):
            return self.reply(401, {})
        try:
            profile = str(uuid.UUID(self.headers.get("X-Soker-Installation", "")))
            path = self.path.strip("/")
            length = int(self.headers.get("Content-Length", 0))
            if not 0 <= length <= 128000:
                return self.reply(413, {})
            payload = json.loads(self.rfile.read(length)) if length else {}
            if method == "POST" and path in ("settings", "first-look"):
                if not re.fullmatch(r"(?:[01]\d|2[0-3]):[0-5]\d", payload["reportTime"]):
                    return self.reply(400, {})
                if not all(isinstance(payload[item], list) for item in ("scope", "priority")):
                    return self.reply(400, {})
                if path == "first-look" and not provider("snapshot", profile).get("connected"):
                    return self.reply(409, {})
                due = time.time() + 14 if path == "first-look" else None
                with db() as conn:
                    conn.execute("""INSERT INTO profiles(id,settings,first_due) VALUES(?,?,?)
                                    ON CONFLICT(id) DO UPDATE SET settings=excluded.settings,
                                    first_due=CASE WHEN profiles.last_day IS NULL
                                    THEN COALESCE(profiles.first_due,excluded.first_due) ELSE profiles.first_due END""",
                                 (profile, json.dumps(payload), due))
                return self.reply(200, {"id": profile})
            if method == "POST" and path in ("read", "reset"):
                with DELIVERY_LOCK, db() as conn:
                    if path == "reset":
                        conn.execute("DELETE FROM profiles WHERE id=?", (profile,))
                        conn.execute("DELETE FROM messages WHERE profile=?", (profile,))
                        conn.execute("DELETE FROM interactions WHERE profile=?", (profile,))
                    else:
                        conn.execute("UPDATE messages SET seen=1 WHERE profile=?", (profile,))
                        conn.execute("UPDATE profiles SET missed=0 WHERE id=?", (profile,))
                return self.reply(200, {"id": profile})
            if method == "GET" and path == "snapshot":
                result = provider(path, profile)
                with db() as conn:
                    items = conn.execute("SELECT * FROM messages WHERE profile=? ORDER BY created DESC LIMIT 60", (profile,)).fetchall()
                result["reports"] = [{"id": item["id"], "body": item["body"], "pushed": bool(item["pushed"])}
                                     for item in reversed(items)]
                return self.reply(200, result)
            if (method, path) in {("POST", "challenges"), ("GET", "directory"), ("POST", "douyin"),
                                  ("POST", "interactions")} or (
                method == "GET" and re.fullmatch(r"challenges/[0-9a-fA-F-]{36}", path)
            ):
                if path == "interactions":
                    target = payload["target"]
                    if target.get("isSensitive") or payload["kind"] not in ("like", "comment", "directMessage"):
                        return self.reply(200, {"status": "rejected"})
                    key = f"{profile}:{target['tab']}:{target['id']}:{payload['kind']}"
                    payload["key"] = key
                    with INTERACTION_LOCK:
                        with db() as conn:
                            prior = conn.execute("SELECT 1 FROM interactions WHERE profile=? AND key=?", (profile, key)).fetchone()
                        if prior:
                            return self.reply(200, {"status": "duplicate"})
                        outcome = provider(path, profile, payload)
                        if outcome.get("status") in ("delivered", "duplicate"):
                            with db() as conn:
                                conn.execute("INSERT OR IGNORE INTO interactions VALUES(?,?)", (profile, key))
                    return self.reply(200, outcome)
                return self.reply(200, provider(path, profile, payload if method == "POST" else None))
            return self.reply(404, {})
        except (ValueError, KeyError, TypeError):
            return self.reply(400, {})
        except (OSError, RuntimeError, sqlite3.Error):
            return self.reply(503, {})

    def do_GET(self):
        self.dispatch("GET")

    def do_POST(self):
        self.dispatch("POST")


if __name__ == "__main__":
    if not TOKEN:
        raise SystemExit("Set SOKER_GATEWAY_TOKEN")
    initialize()
    threading.Thread(target=worker, daemon=True).start()
    ThreadingHTTPServer(("127.0.0.1", int(os.environ.get("SOKER_PORT", "8787"))), Gateway).serve_forever()
