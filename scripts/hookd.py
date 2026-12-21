"""hookd: answers Claude Code hooks over HTTP, so no process starts per hook.

POST /tool   PostToolUse (Write|Edit|MultiEdit|NotebookEdit|Bash): marks the repo changed, so its
             gauntlet reruns in the background; publishes an HTML sketch (URL now, upload in the background).
POST /stop   Stop: the repo gauntlet verdict, usually ready before the stop; uploads changed pages/.
GET  /health liveness for the rot check and the SessionStart warning.

Same rules as the command hooks it replaces (gauntlet.sh, page-drop-hook.sh, page-drop-stop.sh), which
Codex still uses. Only repos under ~/Projects/personal with .claude/gauntlet run a gauntlet.
Usage: python hookd.py [port]      (default 8789; listens on 127.0.0.1 only)
"""
import json
import os
import shutil
import socket
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import quote

HOME = Path(os.environ.get("HOOKD_HOME") or Path.home())
PERSONAL = HOME / "Projects" / "personal"
PAGES_URL = os.environ.get("PAGES_URL", "https://pages.chimera-tiyanki.ts.net")
PAGE_DROP = os.environ.get("PAGE_DROP") or str(Path(__file__).resolve().parent.parent / "bin/.local/bin/page-drop")
QUIET = float(os.environ.get("HOOKD_QUIET", "0.5"))  # seconds of no changes before a background run
POLL = float(os.environ.get("HOOKD_POLL", "3"))  # catches edits made outside Claude
ACTIVE = 1800  # only poll repos with a hook event in the last 30 minutes
WAIT = 290  # a Stop waits at most this long for a run (Claude's Stop hook timeout is 300)
GIT_BASH = Path(r"C:\Program Files\Git\bin\bash.exe")
BASH = str(GIT_BASH) if os.name == "nt" and GIT_BASH.exists() else shutil.which("bash") or "bash"
NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)
DEVICE = "mac" if sys.platform == "darwin" else socket.gethostname().split(".")[0].lower()

lock = threading.Lock()
repos: dict[Path, "Repo"] = {}
warnings: list[str] = []  # upload failures, reported on the next stop
uploading: set[str] = set()


def run(args, cwd=None, timeout=60):
    r = subprocess.run(args, cwd=cwd, capture_output=True, text=True, errors="replace",
                       timeout=timeout, creationflags=NO_WINDOW)
    return r.returncode, r.stdout + r.stderr


def repo_root(path: Path) -> Path | None:
    for p in (path, *path.parents):
        if (p / ".git").exists():
            return p
    return None


def changes(root: Path) -> tuple[str, list[str] | None]:
    """git status v2 and the changed paths; None when a path cannot be trusted (unmerged, quoted)."""
    _, status = run(["git", "-C", str(root), "status", "--porcelain=v2", "--branch", "--untracked-files=all"])
    paths: list[str] | None = []
    for line in status.splitlines():
        if line.startswith("#"):
            continue
        if line.startswith("? "):
            p = line[2:]
        elif line.startswith("1 "):
            p = line.split(" ", 8)[8]
        elif line.startswith("2 "):
            p = line.split(" ", 9)[9].split("\t")[0]
        else:
            paths = None
            continue
        if paths is not None:
            paths = None if p.startswith('"') else paths + [p]
    return status, paths


def newest(root: Path, paths: list[str]) -> float:
    return max((os.stat(root / p).st_mtime for p in paths if (root / p).exists()), default=0.0)


def fingerprint(status: str, root: Path, paths: list[str] | None) -> tuple:
    return status, newest(root, paths) if paths is not None else None  # untrusted paths: status only


class Repo:
    """One gauntlet repo. Every change bumps gen; a background thread brings the verdict up to gen."""

    def __init__(self, root: Path):
        self.root, self.gen, self.done = root, 0, -1
        self.ok, self.out, self.urgent, self.last_bump, self.active = True, "", False, 0.0, time.time()
        self.green: tuple[str, float] | None = None  # status and start time of the last green run
        self.fp: tuple | None = None  # the tree the last check saw; the poller compares against it
        self.cond = threading.Condition()
        threading.Thread(target=self.loop, daemon=True).start()

    def bump(self):
        with self.cond:
            self.gen += 1
            self.last_bump = self.active = time.time()
            self.cond.notify_all()

    def loop(self):
        while True:
            with self.cond:
                while self.done == self.gen or (not self.urgent and time.time() - self.last_bump < QUIET):
                    self.cond.wait(None if self.done == self.gen else QUIET)
                g, self.urgent = self.gen, False
            ok, out = self.check()
            with self.cond:
                self.done, self.ok, self.out = g, ok, out
                self.cond.notify_all()

    def check(self) -> tuple[bool, str]:
        status, paths = changes(self.root)
        self.fp = fingerprint(status, self.root, paths)
        if not any(not line.startswith("#") for line in status.splitlines()):
            return True, ""  # nothing changed, nothing to prove
        if self.green and paths is not None and self.green[0] == status and newest(self.root, paths) <= self.green[1]:
            return True, ""  # same tree as the last green run
        start = time.time()
        try:
            code, out = run([BASH, ".claude/gauntlet"], cwd=self.root, timeout=WAIT)
        except subprocess.TimeoutExpired:
            code, out = 1, f"gauntlet timed out after {WAIT} s"
        self.green = (status, start) if code == 0 else None
        return code == 0, out[-4000:]

    def verdict(self) -> tuple[bool, str] | None:
        deadline = time.time() + WAIT
        with self.cond:
            self.urgent, self.active = True, time.time()
            self.cond.notify_all()
            while self.done != self.gen:
                if not self.cond.wait(deadline - time.time()):
                    return None
            return self.ok, self.out

    def poll(self):
        status, paths = changes(self.root)
        fp = fingerprint(status, self.root, paths)
        if self.fp is not None and fp != self.fp:
            self.fp = fp  # one bump per change; the next check sets it again
            self.bump()


def gauntlet_repo(path: Path) -> "Repo | None":
    root = repo_root(path)
    if not root or PERSONAL not in root.parents or not (root / ".claude" / "gauntlet").is_file():
        return None  # the gauntlet file runs code, so only Callum's own repos may run it
    with lock:
        if root not in repos:
            repos[root] = Repo(root)
            repos[root].bump()
        return repos[root]


def poller():
    while True:
        time.sleep(POLL)
        for r in list(repos.values()):
            if not (r.root / ".git").exists():
                with lock:
                    repos.pop(r.root, None)  # the repo was deleted or moved
            elif time.time() - r.active < ACTIVE:
                try:
                    r.poll()
                except Exception as e:  # a vanished repo must not stop the others
                    print(f"poll {r.root}: {e}", file=sys.stderr)


def stamp_of(root: Path) -> Path:
    return root / ".git" / "page-drop-stamp"  # shared with page-drop-stop.sh, which Codex uses


def upload(arg: Path, pages_root: Path | None = None):
    key = str(arg)
    with lock:
        if key in uploading:
            return
        uploading.add(key)
    start = time.time()
    try:
        code, out = run([BASH, PAGE_DROP, key.replace("\\", "/")], timeout=120)
    except subprocess.TimeoutExpired:
        code, out = 1, "timed out"
    with lock:
        uploading.discard(key)
        if code != 0:
            warnings.append(f"page upload failed for {arg}: {out.strip()[-300:]}")
    if code == 0 and pages_root and (pages_root / ".git").is_dir():
        stamp = stamp_of(pages_root)
        stamp.touch()
        os.utime(stamp, (start, start))  # edits made during the upload still count as new


def url(*parts: str) -> str:
    return "/".join([PAGES_URL, DEVICE, *(quote(p) for p in parts)])


def on_tool(body: dict) -> dict:
    tool, inp = body.get("tool_name", ""), body.get("tool_input") or {}
    raw = inp.get("file_path") or inp.get("notebook_path")
    path = Path(raw) if raw else Path(body.get("cwd") or ".")
    repo = gauntlet_repo(path if path.is_dir() else path.parent)
    if repo:
        repo.bump()
    if tool not in ("Write", "Edit", "MultiEdit") or not raw or path.suffix.lower() not in (".html", ".htm") or not path.is_file():
        return {}
    root = repo_root(path.parent)
    if root is None:  # a sketch outside any repo
        link = url("scratch", path.name)
        threading.Thread(target=upload, args=(path,), daemon=True).start()
    elif (root / "pages") in path.parents:
        link = url(root.name, *path.relative_to(root / "pages").parts)
        threading.Thread(target=upload, args=(root / "pages", root), daemon=True).start()
    else:
        return {}  # HTML in a repo outside pages/ is app source
    return {"hookSpecificOutput": {"hookEventName": "PostToolUse",
            "additionalContext": f"Page published at {link}. Give Callum this URL, not a local path."}}


def changed_pages(root: Path) -> bool:
    pages = root / "pages"
    if not pages.is_dir():
        return False
    stamp = stamp_of(root)
    since = stamp.stat().st_mtime if stamp.exists() else 0.0
    return any(os.stat(Path(d) / f).st_mtime > since for d, _, fs in os.walk(pages) for f in fs)


def on_stop(body: dict) -> dict:
    cwd = Path(body.get("cwd") or ".")
    messages = []
    root = repo_root(cwd)
    if root and changed_pages(root) and str(root / "pages") not in uploading:
        threading.Thread(target=upload, args=(root / "pages", root), daemon=True).start()
        messages.append(f"Pages uploading: {url(root.name)}/")
    with lock:
        messages += warnings
        warnings.clear()
    out: dict = {}
    repo = gauntlet_repo(cwd)
    if repo:
        v = repo.verdict()
        if v is None:
            messages.append(f"Gauntlet in {repo.root} still running after {WAIT} s; not checked.")
        elif not v[0]:
            if body.get("stop_hook_active"):
                messages.append(f"Gauntlet still red in {repo.root} after one retry. Last output: {v[1]}")
            else:
                out = {"decision": "block", "reason": "The repo gauntlet (.claude/gauntlet) fails. "
                       f"Fix it, or say why it cannot pass, before you stop.\n{v[1]}"}
    if messages:
        out["systemMessage"] = "\n".join(messages)
    return out


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, obj: dict, code: int = 200):
        data = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/health":
            return self.reply({"ok": True, "pid": os.getpid(), "repos": [str(r) for r in repos]})
        self.reply({}, 404)

    def do_POST(self):
        try:
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"{}")
            handler = {"/tool": on_tool, "/stop": on_stop}.get(self.path)
            self.reply(handler(body) if handler else {}, 200 if handler else 404)
        except Exception as e:  # a hook must never wedge Claude: answer, and say what broke
            print(f"{self.path}: {e!r}", file=sys.stderr)
            self.reply({"systemMessage": f"hookd error on {self.path}: {e!r}"})


class Server(ThreadingHTTPServer):
    allow_reuse_address = sys.platform != "win32"  # Windows SO_REUSEADDR lets a second hookd share the port


def serve(port: int) -> ThreadingHTTPServer:
    threading.Thread(target=poller, daemon=True).start()
    return Server(("127.0.0.1", port), Handler)


if __name__ == "__main__":
    serve(int(sys.argv[1]) if len(sys.argv) > 1 else 8789).serve_forever()
