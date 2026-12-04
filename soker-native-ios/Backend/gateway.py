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
from urllib.parse import parse_qs, urlsplit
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
BANNED = re.compile("ocr|云电脑|云端微信|rpa|api|抓取失败|报错|超时码|尊敬的用户|汇总如下|综上所述|建议您|赋能|闭环|触达|颗粒度|维度|👍|❤️|✨|🎉", re.I)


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


def model_wording(draft, tone, evidence):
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
            {"role": "system", "content": prompt + "\n按提纲只写一两句单段早报总览，85 字以内。客户原话、文章和建议另行展示。只使用给定事实，pending_action.type 固定为 none。"},
            {"role": "user", "content": evidence},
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
        body = clean_markdown(output["reply_markdown"], plain_only=True)
        if output["pending_action"]["type"] != "none" or not valid(body) or len(body) > 85 or "\n" in body:
            return draft
        names = re.findall(r"\*\*([^*]+)\*\*", draft)
        if any(name not in body for name in names):
            return draft
        positions = [body.index(name) for name in names]
        if positions != sorted(positions):
            return draft
        if not set(re.findall(r"\d+(?:\.\d+)?%?", body)) <= set(re.findall(r"\d+(?:\.\d+)?%?", evidence)):
            return draft
        if "暂未读到正文" in draft and "暂未读到正文" not in body:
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
        if "details" not in {row["name"] for row in conn.execute("PRAGMA table_info(messages)")}:
            conn.execute("ALTER TABLE messages ADD COLUMN details TEXT")


def quiet(now):
    local = now.astimezone(ZONE)
    return (local.hour, local.minute) >= (22, 30) or (local.hour, local.minute) < (7, 30)


def clean_markdown(body, plain_only=False):
    rules = [
        (r"(?m)^[^\n]*\|[^\n]*\n[ \t]*\|?[ \t]*:?-{3,}:?[ \t]*(?:\|[ \t]*:?-{3,}:?[ \t]*)+\|?[ \t]*$(?:\n[^\n]*\|[^\n]*)*", ""),
        (r"(?m)^[ \t]*(?:=+|(?:\x60{3,}|~{3,})[^\n]*)[ \t]*\Z", ""),
        (r"(?m)^[ \t]*#{1,6}[ \t]*([^\n#]+?)[ \t]+#+[ \t]*$", r"\1"),
        (r"(?m)^([ \t]*[-+*] +)\[[ xX]\] +", r"\1"),
        (r"(?m)^[ \t]*(?:[-+*]|[0-9]+[.)])[ \t]+(?=>)", ""),
        (r"__([^_\n]+)__", r"\1"),
        (r"(?ms)^[ \t]*(?:\x60{3}|~~~)[^\n]*\n.*?(?:\n?[ \t]*(?:\x60{3}|~~~)[ \t]*$|\Z)", ""),
        (r"(?m)^[ \t]*(?:[-*_][ \t]*){3,}$", ""),
        (r"(?m)^[ \t]*\|.*$|^[ \t]*[^\n|]+\|[^\n]*\|[^\n]*$", ""),
        (r"(?m)^[ \t]*#{1,6}[ \t]*", ""),
        (r"!?\[([^\]\n]*)\]\([^\n)]*\)", r"\1"),
        (r"</?[A-Za-z][^>\n]*>", ""),
        (r"(?m)^[ \t]*(?:>[ \t]*)+(?=\S)", "> "),
        (r"(?m)^[ \t]*(?:(?:[-+*]|[0-9]+[.)])[ \t]+)+(?=(?:[-+*]|[0-9]+[.)])[ \t]+)", ""),
        (r"(?m)^[ \t]*[-+*][ \t]+", "- "),
        (r"(?m)^[ \t]*([0-9]+)[.)][ \t]+", r"\1. "),
        (r"(?m)^(> )[ \t]*(?:[-+*]|[0-9]+[.)])[ \t]+", r"\1"),
        (r"[0-9#*]?\ufe0f?\u20e3|[\U0001f1e6-\U0001f1ff\U0001f300-\U0001faff\u2600-\u27bf\u00a9\u00ae\u203c\u2049\u2122\u2139\u2194-\u2199\u21a9\u21aa\u231a-\u231b\u23e9-\u23f3\u23f8-\u23fa\u2b50\u2b55\u3030\u303d\u3297\u3299\u200d\ufe0f]", ""),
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


def evidence_text(value):
    if not isinstance(value, str):
        return None
    text = clean_markdown(value, plain_only=True)
    return text if text and not BANNED.search(text) else None


def suggestions(values):
    if not isinstance(values, list):
        return []
    choices = []
    for value in values:
        text = evidence_text(value)
        if text and text == value.strip() and len(text) <= 14 and "\n" not in text and text not in choices:
            choices.append(text)
        if len(choices) == 3:
            break
    return choices


def article_link(value):
    if not isinstance(value, str):
        return None
    try:
        url = urlsplit(value)
        if url.scheme != "https" or url.hostname != "mp.weixin.qq.com" or url.username is not None or url.password is not None or url.port not in (None, 443):
            return None
    except ValueError:
        return None
    if re.fullmatch(r"/s/[\w-]+/?", url.path, re.ASCII) or (url.path == "/s" and {"__biz", "mid", "idx"} <= parse_qs(url.query).keys()):
        return value
    return None


def report_card(row):
    title = evidence_text(row.get("name")) or "这位客户"
    source = row.get("article") or {}
    signal = row["signal"]
    context = (evidence_text(row.get("shortAction"))
               or {"reply": "回复", "link": "文章", "question": "提问", "image": "图片"}.get(signal, "朋友圈"))
    situation = evidence_text(row.get("situation"))
    fact = situation or evidence_text(row.get("imageObservation")) or {
        "reply": "对方主动接了话，现在约定下一步会更自然。",
        "question": "对方有一个正在考虑的问题，可以先帮忙把它弄清楚。"
    }.get(signal)
    quote = evidence_text(source.get("caption")) or evidence_text(row.get("copy"))
    article = None
    advice = {"reply": "可以先接住这句，问问对方下一步怎样安排。",
              "question": "顺着这个问题问一句细节，会容易聊得具体。",
              "everyday": "见面时可以顺着这件小事聊两句。"}.get(signal)
    advice = evidence_text(row.get("openingAdvice")) or advice
    if source:
        excerpt = evidence_text(source.get("body"))
        findings = evidence_text(source.get("findings")) if excerpt else None
        opening = evidence_text(source.get("icebreaker")) if excerpt else None
        article = dict(id=row["id"], name=title, title=evidence_text(source.get("title")) or "转发的文章",
                       caption=evidence_text(source.get("caption")), excerpt=excerpt[:450] if excerpt else None,
                       findings=findings, icebreaker=opening, sensitive=bool(row.get("sensitive")), publisher=evidence_text(source.get("publisher")),
                       readingPoints=[p for point in (source.get("readingPoints") or []) if (p := evidence_text(point))] if excerpt else None,
                       isOfficialAccount=source.get("isOfficialAccount"), originalURL=article_link(source.get("originalURL") or source.get("url")))
        fact = (situation or findings) if excerpt else "暂未读到正文，可按标题切入。"
        advice = opening or "不用刻意追问，下次见面可以顺着他的配文聊起。"
    if row.get("sensitive"):
        advice = "给他留点空间，方便时轻声问候就好。"
    return dict(id=row["id"], title=title, context=context, headline=evidence_text(row.get("headline")), quote=quote, fact=fact, advice=advice, article=article)


def canonical_sections(sections):
    buckets = {"重点先看": [], "顺手推进": [], "顺带一乐": []}
    seen = set()
    for section in sections:
        title = section["title"]
        heading = "重点先看" if title.startswith("重点先看") else "顺带一乐" if title.startswith("顺带一乐") else "顺手推进"
        for card in section["cards"]:
            if card["id"] in seen:
                continue
            seen.add(card["id"])
            if card.get("article") and not card["article"].get("excerpt"):
                card = dict(card, fact="暂未读到正文，可按标题切入。")
            buckets[heading].append(card)
    return [dict(title=title, cards=cards) for title, cards in buckets.items() if cards]


def report_markdown(layout):
    parts = [layout["overview"]]
    light = [layout["adNote"]] if layout.get("adNote") else []
    for section in layout["sections"]:
        if section["title"] == "顺带一乐":
            for card in section["cards"]:
                if card.get("quote"):
                    light.append(f"{card['title']}说「{card['quote']}」")
                elif card.get("fact"):
                    light.append(card["fact"])
            continue
        title = section["title"]
        if title == "重点先看" and any(card.get("isImportant") is not False for card in section["cards"]):
            title += " · 重要客户"
        parts.append(title)
        for card in section["cards"]:
            lines = [f"- **{card['title']}**（{card['context']}）"]
            if card.get("quote"):
                lines.append("> " + card["quote"])
            if card.get("article"):
                lines.append(f"《{card['article']['title']}》")
            if card.get("fact"):
                lines.append(card["fact"])
            if card.get("advice"):
                lines.append("**建议**：" + card["advice"])
            parts.append("\n".join(lines))
    related = layout.get("relatedTask")
    if light:
        parts.append("**顺带一乐**：" + " ".join(light))
    parts.extend(filter(None, ("关联任务 · " + related if related else None, layout["closing"])))
    return "\n\n".join(parts)


def outbound_message(row):
    details = json.loads(row["details"] or "{}")
    body = row["body"]
    if details.get("report"):
        layout = dict(details["report"], sections=canonical_sections(details["report"]["sections"]))
        details["report"] = layout
        body = report_markdown(layout)
    return {"id": row["id"], "body": body, "pushed": bool(row["pushed"]), **details}


def report_message(moments, span, settings, *, vip=False, refine=False, now=None):
    now = (now or dt.datetime.now(ZONE)).astimezone(ZONE)
    rank = {"reply": 0, "link": 1, "question": 2, "image": 2}
    rows = sorted((m for m in moments if m.get("visible", True)),
                  key=lambda m: (rank.get(m["signal"], 3), m["hoursAgo"]))
    seen, picked = set(), []
    for row in rows:
        eligible = row["signal"] in rank or (row["signal"] == "everyday" and row.get("sensitive"))
        if eligible and row["contactID"] not in seen and (row["signal"] != "image" or row.get("imageObservation")):
            picked.append(row)
            seen.add(row["contactID"])
        if len(picked) == (1 if vip else 3):
            break
    light = next((row for row in rows if row["signal"] == "everyday" and not row.get("sensitive")
                  and row["contactID"] not in seen), None)
    overview = (f"{picked[0]['name']}刚有条值得留意的新动态。" if vip and picked else
                f"{span}，有 {len(picked)} 件事值得先看。" if picked else f"{span}，客户这边挺安静。")
    buckets = {"重点先看": [], "顺手推进": [], "顺带一乐": []}
    featured = []
    for row in picked:
        priority = vip or row["contactID"] in settings.get("priority", [])
        posted = now - dt.timedelta(hours=row["hoursAgo"])
        days = (now.date() - posted.date()).days
        day = {0: "今天", 1: "昨天"}.get(days, f"{posted.month}月{posted.day}日")
        buckets["重点先看" if priority else "顺手推进"].append(dict(report_card(row), isImportant=priority,
                                                                timeLabel=day + posted.strftime(" %H:%M")))
        featured.append(row)
    if not vip and len(picked) != 1 and (not picked or settings.get("tone") != "crisp"):
        cards = [report_card(light)] if light else []
        if light:
            featured.append(light)
        weather = {m["contactID"] for m in rows if m["signal"] == "everyday" and not m.get("sensitive")
                   and any(word in (m.get("copy") or "") for word in ("天气", "降温", "冷空气"))}
        if not picked and weather:
            cards.append(dict(id="opening-weather", title="天气聊两句", context="见面谈资", quote=None,
                              fact=f"有 {len(weather)} 位客户提到了天气变化。", advice=None, article=None))
        buckets["顺带一乐"] = cards
    sections = [dict(title=title, cards=cards) for title, cards in buckets.items() if cards]
    ads = sum(m["signal"] == "advertising" for m in rows)
    reads = sum(bool(card["article"] and card["article"]["excerpt"]) for section in sections for card in section["cards"])
    targets = [dict(id=m.get("interactionID") or m["id"], name=m["name"], customerID=m["contactID"],
                    tab="nurture", isSensitive=False) for m in featured if not m.get("sensitive")]
    choices = []
    if targets:
        name = targets[0]["name"]
        article = next((m for m in picked if m.get("article") and not m.get("sensitive")), None)
        draft = f"读读{article['name']}的文章" if article else f"给{name}拟{'私信' if featured[0]['signal'] == 'reply' else '评论'}"
        choices = [draft, "给他们点个赞" if len(targets) > 1 else f"给{name}点个赞", f"中午12点提醒我回{name}"]
    if not choices:
        choices = ["看看今天的早报", "改早报时间"]
    closing = "想先给谁接句话？我可以先拟三句。" if targets else "先忙手上的事，有值得跟进的消息我再叫你。"
    if any(row.get("article") for row in picked):
        closing = "文章要点替你留好了，下次聊到时再翻一眼。"
    layout = dict(scene="vip" if vip else "quiet" if not picked else "single" if len(picked) == 1 else "rich", overview=overview, sections=sections, adNote=f"另外跳过了 {ads} 条硬广。" if ads else None,
                  closing=closing)
    if refine:
        layout["overview"] = model_wording(overview, settings.get("tone", "playful"), report_markdown(layout))
    count = settings.get("scopeCount")
    scope = f"已看 {count} 位关注客户" if isinstance(count, int) else "已筛过关注客户动态"
    trace = dict(summary=f"{scope} · 读完 {reads} 篇长文 · 跳过 {ads} 条硬广",
                 steps=["先看客户回复和求助，再对照转发文章与配文。", f"跳过 {ads} 条硬广，同一个人只留一条。"])
    details = dict(report=layout, trace=trace, suggested_replies=suggestions(choices),
                   targets=targets, kind="vip" if vip else "daily")
    return report_markdown(layout), details


def report(moments, span):
    return report_message(moments, span, {})[0]


def add(conn, profile, key, body, kind, now, details=None):
    body = clean_markdown(body, plain_only=kind == "proactive")
    if not body or BANNED.search(body) or (not (details or {}).get("report") and not valid(body)):
        return
    conn.execute("INSERT OR IGNORE INTO messages(profile,id,body,kind,created,details) VALUES(?,?,?,?,?,?)",
                 (profile, key, body, kind, now.timestamp(), json.dumps(details, ensure_ascii=False) if details else None))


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
        add(conn, profile, key, body, "proactive", now, {"suggested_replies": suggestions(item.get("suggested_replies"))})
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
    watched = set(settings["watchedIDs"]) if "watchedIDs" in settings else None
    moments = [item for item in snapshot.get("moments", []) if item.get("visible")
               and (item["contactID"] in watched if watched is not None else scope.intersection(item.get("tags", [])))
               and item["hoursAgo"] <= 168]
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
                body, details = report_message([m for m in moments if m["hoursAgo"] <= window], label, settings, refine=True, now=now)
                add(conn, ID, ("first:" if first else "daily:") + today, body, "daily", now, details)
            quiet_day = not any(m["hoursAgo"] <= 24 and m["signal"] in ("reply", "question", "link") for m in moments)
            runs = profile["quiet_runs"] + 1 if quiet_day and profile["quiet_runs"] < 3 else 0
            conn.execute("UPDATE profiles SET first_due=NULL,last_day=?,missed=?,quiet_runs=? WHERE id=?",
                         (today, missed, runs, ID))
        events = [e for e in snapshot.get("proactiveEvents", [])
                  if watched is None or not e.get("contactID") or e["contactID"] in watched]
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
                body, details = report_message([m], "重点客户有新动静", settings, vip=True, now=now)
                add(conn, ID, "vip:" + m["id"], body, "vip", now, details)
            elif m["signal"] == "reply" and m.get("interactionID") and not m.get("sensitive") and m["hoursAgo"] < 72:
                events.append(dict(id=m["id"], kind="reply", ageHours=m["hoursAgo"],
                                   body=f"**{m['name']}** 回了你，{m['copy']}"))
        proactive(conn, ID, events, now, missed)
        waiting = conn.execute("""SELECT * FROM messages WHERE profile=? AND pushed=0 AND created>?
                                  ORDER BY created LIMIT 20""", (ID, now.timestamp() - 86400)).fetchall()
    if settings.get("pushBound") and snapshot.get("clawbotBound"):
        for item in waiting:
            content = plain(outbound_message(item)["body"], supports_bold=bool(snapshot.get("clawbotMarkdown")))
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
                if "watchedIDs" in payload and not (isinstance(payload["watchedIDs"], list)
                                                    and all(isinstance(item, str) for item in payload["watchedIDs"])):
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
                result["reports"] = [outbound_message(item) for item in reversed(items)]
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
