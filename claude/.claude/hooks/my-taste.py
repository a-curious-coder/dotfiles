#!/usr/bin/env python3
"""Keep Callum's coding-preference note fed and read.

SessionEnd (JSON on stdin): send Callum's new messages and rejection reasons to
Haiku, keep candidates that quote him exactly, and queue them in the vault inbox.
It never edits the preference note; the my-taste skill merges the inbox.
--nudge (SessionStart): print one line when the inbox has candidates, and once a
month a line for rules whose only evidence is older than 180 days.
--dry-run <transcript.jsonl> | --self-test
"""
import json, os, re, subprocess, sys, datetime, traceback

VAULT = os.path.expanduser("~/Desktop/the-vault")
HUB = os.path.join(VAULT, "Engineering taste comes from corrected mistakes, not abstract rules.md")
STATE_DIR = os.path.expanduser("~/.claude/my-taste")
# Outside ~/Desktop: macOS privacy blocks Desktop reads from some apps that run Claude.
INBOX = os.path.join(STATE_DIR, "inbox.md")
HEADINGS = os.path.join(STATE_DIR, "rule-headings.json")
RESOURCES = os.path.join(STATE_DIR, "resources-inbox.md")
SAVED_URLS = os.path.join(STATE_DIR, "saved-urls.json")
REFERENCES = os.path.join(VAULT, "References")
URL = re.compile(r"https?://[^\s<>()\[\]\"'`]+")
# Work links and local addresses are not resources.
# Employer-specific patterns come from MY_TASTE_SKIP_EXTRA (set in the private live settings.json), so this public file names no employer.
SKIP_URL = re.compile("|".join(filter(None, [r"atlassian\.net|localhost|127\.0\.0\.1|claude\.ai/|ts\.net|semaphoreci", os.environ.get("MY_TASTE_SKIP_EXTRA")])), re.I)
STATE = os.path.join(STATE_DIR, "state.json")
LOG = os.path.join(STATE_DIR, "log.txt")
GUARD = "MY_TASTE_HOOK"
MAX_CHARS = 20000
STALE_DAYS = 180
REJECTED = "the user said:\n"

INBOX_HEAD = "Coding-preference candidates. The my-taste skill merges each line into the vault note and deletes it.\n\n"


def norm(s):
    return re.sub(r"\s+", " ", s).strip().lower()


def flat(s, n):
    return re.sub(r"\s+", " ", s).strip()[:n]


def user_messages(lines):
    """Callum's typed words and tool-rejection reasons, each with the Claude text just before it."""
    out, after = [], ""
    for o in lines:
        c = (o.get("message") or {}).get("content")
        if o.get("type") == "assistant":
            texts = [c] if isinstance(c, str) else [p.get("text", "") for p in c or [] if isinstance(p, dict) and p.get("type") == "text"]
            if any(t.strip() for t in texts):
                after = flat(" ".join(texts), 150)
            continue
        if o.get("type") != "user" or o.get("isMeta") or o.get("isCompactSummary"):
            continue
        for p in [c] if isinstance(c, str) else c or []:
            if isinstance(p, str):
                t = p
            elif isinstance(p, dict) and p.get("type") == "text" and o.get("toolUseResult") is None:
                t = p.get("text", "")
            elif isinstance(p, dict) and p.get("type") == "tool_result" and p.get("is_error"):
                body = p.get("content")
                body = body if isinstance(body, str) else " ".join(x.get("text", "") for x in body or [] if isinstance(x, dict))
                t = body.split(REJECTED, 1)[1] if REJECTED in body else ""
            else:
                continue
            t = t.strip()
            if t and not t.startswith(("<", "Base directory for this skill", "The user wants to clarify")):
                out.append({"text": t[:1200], "after": after})
    return out


def rule_headings(hub_text):
    return re.findall(r"^### (.+)$", hub_text, re.M)


def hub_headings():
    """Read the headings from the vault and cache them; use the cache when the vault is blocked."""
    try:
        heads = rule_headings(open(HUB, encoding="utf-8").read())
        json.dump(heads, open(HEADINGS, "w"))
        return heads
    except OSError:
        return json.load(open(HEADINGS)) if os.path.exists(HEADINGS) else []


def validate(items, msgs, headings):
    """Keep only items that quote Callum exactly; demote unknown rule names to 'new'; attach context."""
    kept = []
    for it in items if isinstance(items, list) else []:
        if not isinstance(it, dict):
            continue
        quote, rule, kind = str(it.get("quote", "")).strip(), str(it.get("rule", "")).strip(), it.get("kind")
        if not quote or not rule or kind not in ("evidence", "new", "conflict"):
            continue
        src = next((m for m in msgs if norm(quote) in norm(m["text"])), None)
        if not src:
            continue
        if kind != "new" and rule not in headings:
            kind = "new"
        kept.append({"kind": kind, "rule": rule[:150], "quote": flat(quote, 200), "after": src["after"]})
    return kept


def url_key(url):
    return re.sub(r"^https?://(www\.)?|/+$", "", url.lower())


def saved_url_keys():
    """Keys of the source URLs of vault resource notes; a cached copy when the vault is blocked."""
    try:
        keys = []
        for name in os.listdir(REFERENCES):
            if name.endswith(".md"):
                m = re.search(r"^source: *\"?(https?://[^\s\"]+)", open(os.path.join(REFERENCES, name), encoding="utf-8").read(), re.M)
                if m:
                    keys.append(url_key(m.group(1)))
        json.dump(keys, open(SAVED_URLS, "w"))
        return set(keys)
    except OSError:
        return set(json.load(open(SAVED_URLS))) if os.path.exists(SAVED_URLS) else set()


def resource_lines(msgs, known, project, today):
    """One inbox line for each new, non-work link that Callum pasted."""
    out = []
    for m in msgs:
        for url in URL.findall(m["text"]):
            url = url.rstrip(".,;:!?")
            k = url_key(url)
            if SKIP_URL.search(url) or k in known:
                continue
            known.add(k)
            out.append(f"- [ ] {today} · {project} · {url} · said: \"{flat(m['text'], 150)}\"")
    return out


def queue_resources(msgs, project, today):
    existing = open(RESOURCES, encoding="utf-8").read() if os.path.exists(RESOURCES) else "Resource candidates. Each line becomes one References/ note in the vault, or is dropped.\n\n"
    known = saved_url_keys() | {url_key(u.rstrip(".,;:!?")) for u in URL.findall(existing)}
    new = resource_lines(msgs, known, project, today)
    if new:
        with open(RESOURCES, "w", encoding="utf-8") as f:
            f.write(existing.rstrip("\n") + "\n" + "\n".join(new) + "\n")
    return len(new)


def ask_model(msgs, headings):
    listing = "\n".join(f"[{i}] (Claude before: {m['after'] or '-'})\nCallum: {m['text']}" for i, m in enumerate(msgs))
    prompt = f"""You find Callum's coding preferences in his own messages.

Current rules (headings): {json.dumps(headings)}

Callum's messages, each after the last thing Claude said:
{listing}

Return a JSON array and nothing else. Add an item only when Callum states, corrects, rejects or confirms a general choice about how code, review, PRs or engineering work must be done. Do not add task instructions, questions, one-off requests, or a design decision for one project only (it belongs to that project). Most sessions give [].
Item: {{"kind": "evidence" | "conflict" | "new", "rule": "<exact heading from the list, or a short new rule in imperative form>", "quote": "<his exact words, copied character for character, at most 200 characters>"}}
"evidence" supports a listed rule. "conflict" contradicts a listed rule. "new" is any other preference."""
    r = subprocess.run(
        ["claude", "-p", "--model", "haiku", "--tools", "", "--no-session-persistence", "--strict-mcp-config"],
        input=prompt, capture_output=True, text=True, timeout=300,
        env=dict(os.environ, **{GUARD: "1"}), cwd=os.path.expanduser("~"))
    s, e = r.stdout.find("["), r.stdout.rfind("]")
    return json.loads(r.stdout[s:e + 1]) if s != -1 and e > s else []


def inbox_line(it, project, today):
    line = f"- [ ] {today} · {project} · {it['kind']} · {it['rule']} · \"{it['quote']}\""
    return line + (f" · after: \"{it['after']}\"" if it["after"] else "")


def append_inbox(items, project, today):
    existing = open(INBOX, encoding="utf-8").read() if os.path.exists(INBOX) else INBOX_HEAD
    new = [inbox_line(it, project, today) for it in items if f"\"{it['quote']}\"" not in existing]
    if new:
        with open(INBOX, "w", encoding="utf-8") as f:
            f.write(existing.rstrip("\n") + "\n\n" + "\n".join(new) + "\n")
    return len(new)


def load_state():
    return json.load(open(STATE)) if os.path.exists(STATE) else {}


def capture(transcript, session_id, project, dry_run=False):
    state = load_state()
    lines = []
    for l in open(transcript, errors="replace"):
        try:
            lines.append(json.loads(l))
        except ValueError:
            pass
    start = 0 if dry_run else state.get(session_id, 0)
    msgs, total = [], 0
    for m in reversed(user_messages(lines[start:])):
        if total + len(m["text"]) > MAX_CHARS:
            break
        msgs.insert(0, m)
        total += len(m["text"])
    found = []
    if total >= 40:
        heads = hub_headings()
        found = validate(ask_model(msgs, heads), msgs, heads)
    if dry_run:
        print(json.dumps(found, indent=2))
        return
    today = datetime.date.today().isoformat()
    n = append_inbox(found, project, today) if found else 0
    r = queue_resources(msgs, project, today)
    state = load_state()
    state[session_id] = len(lines)
    json.dump(state, open(STATE, "w"))
    log(f"{session_id} {project}: {len(msgs)} messages, {n} new candidates, {r} new resources")


def stale_rules(hub_text, today):
    """Rules with one piece of evidence whose newest date is older than STALE_DAYS."""
    out = []
    for head, body in re.findall(r"^### (.+)\n((?:- .*\n?)+)", hub_text, re.M):
        ev = re.search(r"^- Evidence \((\d+)\):(.*)$", body, re.M)
        dates = re.findall(r"\b(\d{4})-(\d{2})(?:-(\d{2}))?\b", ev.group(2)) if ev else []
        if ev and int(ev.group(1)) == 1 and dates:
            newest = max(datetime.date(int(y), int(m), int(d or 28)) for y, m, d in dates)
            if (today - newest).days > STALE_DAYS:
                out.append(head)
    return out


def nudge(today=None):
    today = today or datetime.date.today()
    if os.path.exists(INBOX):
        n = sum(1 for l in open(INBOX, encoding="utf-8") if l.startswith("- [ ] "))
        if n:
            print(f"my-taste: {n} coding-preference candidates wait in {INBOX}. Tell Callum in one line and offer to merge them with the my-taste skill.")
    if os.path.exists(RESOURCES):
        n = sum(1 for l in open(RESOURCES, encoding="utf-8") if l.startswith("- [ ] "))
        if n:
            print(f"my-taste: {n} saved links wait in {RESOURCES}. Tell Callum in one line and offer to file them with the save-resources skill.")
    state = load_state()
    month = today.strftime("%Y-%m")
    if state.get("_stale_checked") != month:
        try:
            stale = stale_rules(open(HUB, encoding="utf-8").read(), today)
        except OSError:
            return
        if stale:
            print(f"my-taste: these rules have one piece of evidence, older than {STALE_DAYS} days: {'; '.join(stale)}. Ask Callum once to keep or remove each.")
        state["_stale_checked"] = month
        os.makedirs(STATE_DIR, exist_ok=True)
        json.dump(state, open(STATE, "w"))


def log(msg):
    with open(LOG, "a") as f:
        f.write(f"{datetime.datetime.now():%Y-%m-%d %H:%M} {msg}\n")


def self_test():
    rej = "Error: The tool use was rejected. To tell you how to proceed, " + REJECTED + "Do not add a wrapper for this."
    lines = [
        {"type": "assistant", "message": {"content": [{"type": "text", "text": "I will add a comment here."}]}},
        {"type": "user", "message": {"content": "Code should self document; no comments."}},
        {"type": "user", "message": {"content": "<command-name>/doctor</command-name>"}},
        {"type": "user", "isMeta": True, "message": {"content": "skill body"}},
        {"type": "user", "toolUseResult": {}, "message": {"content": [{"type": "tool_result", "content": "plain output"}]}},
        {"type": "user", "toolUseResult": "x", "message": {"content": [{"type": "tool_result", "is_error": True, "content": rej}]}},
        {"type": "user", "message": {"content": [{"type": "text", "text": "Use rg, not grep."}]}},
        {"type": "user", "toolUseResult": "x", "message": {"content": [{"type": "tool_result", "is_error": True, "content": REJECTED + "The user wants to clarify these questions."}]}},
    ]
    msgs = user_messages(lines)
    assert [m["text"] for m in msgs] == ["Code should self document; no comments.", "Do not add a wrapper for this.", "Use rg, not grep."], msgs
    assert msgs[0]["after"] == "I will add a comment here.", msgs[0]
    heads = ["Write no comment unless it is absolutely necessary"]
    got = validate([
        {"kind": "evidence", "rule": heads[0], "quote": "code should self  document"},
        {"kind": "evidence", "rule": "Invented rule", "quote": "Use rg, not grep."},
        {"kind": "new", "rule": "x", "quote": "words he never wrote"},
        {"kind": "bogus", "rule": "x", "quote": "Use rg"},
    ], msgs, heads)
    assert [g["kind"] for g in got] == ["evidence", "new"], got
    assert got[0]["after"] == "I will add a comment here."
    hub = ("### Old rule\n- Why: x\n- Evidence (1): 2026-01 proj. [[a]]\n\n"
           "### Fresh rule\n- Evidence (1): 2026-11-11 proj.\n\n"
           "### Strong rule\n- Evidence (3): 2025-01; 2025-02; 2025-03.\n")
    assert stale_rules(hub, datetime.date(2026, 12, 9)) == ["Old rule"], stale_rules(hub, datetime.date(2026, 12, 9))
    rl = resource_lines([{"text": "see https://www.aitmpl.com/ and https://foo.atlassian.net/x, also https://Example.com/a."}], {"example.com/a"}, "p", "d")
    assert rl == ['- [ ] d · p · https://www.aitmpl.com/ · said: "see https://www.aitmpl.com/ and https://foo.atlassian.net/x, also https://Example.com/a."'], rl
    assert url_key("https://www.AITMPL.com/") == url_key("http://aitmpl.com") == "aitmpl.com"
    print("self-test ok")


def main():
    arg = sys.argv[1] if len(sys.argv) > 1 else ""
    if arg == "--self-test":
        return self_test()
    if arg == "--nudge":
        return nudge()
    os.makedirs(STATE_DIR, exist_ok=True)
    if arg == "--dry-run" and len(sys.argv) > 2:
        return capture(sys.argv[2], "dry-run", "dry-run", dry_run=True)
    if os.environ.get(GUARD):
        return
    data = json.load(sys.stdin)
    transcript = data.get("transcript_path")
    if not transcript or not os.path.exists(transcript):
        return
    if os.fork():
        return  # the hook returns at once; the child does the slow model call
    os.setsid()
    try:
        capture(transcript, data.get("session_id", "unknown"), os.path.basename(data.get("cwd") or "") or "unknown")
    except Exception as e:
        log(f"error: {e!r} {traceback.format_exc(limit=-2)!r}")


if __name__ == "__main__":
    main()
