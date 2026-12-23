"""Self-check for hookd.py: a real daemon on a spare port, temp repos, and a fake page-drop."""
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest
import urllib.request
from pathlib import Path

sys.dont_write_bytecode = True  # keep __pycache__ out of the repo
TMP = Path(tempfile.mkdtemp()).resolve()
HOME = TMP / "home"
LOG = TMP / "drops.log"
FAKE = TMP / "fake-page-drop"
FAKE.write_text(f'#!/usr/bin/env bash\necho "$1" >>"{LOG.as_posix()}"\n[ -f "{(TMP / "down").as_posix()}" ] && {{ echo offline; exit 1; }}\necho ok\n')
os.environ.update(HOOKD_HOME=str(HOME), PAGE_DROP=str(FAKE), PAGES_URL="https://p", HOOKD_QUIET="0.05", HOOKD_POLL="0.2")
spec = importlib.util.spec_from_file_location("hookd", Path(__file__).with_name("hookd.py"))
hookd = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hookd)


def git(repo: Path, *args):
    subprocess.run(["git", "-C", str(repo), *args], check=True, capture_output=True)


def make_repo(path: Path, gauntlet: str | None = None, commit: bool = True) -> Path:
    path.mkdir(parents=True)
    git(path, "init", "-q")
    if gauntlet is not None:
        (path / ".claude").mkdir()
        (path / ".claude" / "gauntlet").write_text(gauntlet + "\n")
    (path / "f.txt").write_text("a\n")
    if commit:
        git(path, "add", "-A")
        git(path, "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false", "commit", "-qm", "init")
    return path


def counter(name: str) -> str:
    return f"echo run >>'{(TMP / name).as_posix()}'"


def count(name: str) -> int:
    p = TMP / name
    return len(p.read_text().splitlines()) if p.exists() else 0


def drops() -> list[str]:  # hookd hands page-drop forward-slash paths, also on Windows
    return LOG.read_text().splitlines() if LOG.exists() else []


class Hookd(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.srv = hookd.serve(0)
        cls.base = f"http://127.0.0.1:{cls.srv.server_address[1]}"
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()

    def post(self, path: str, body: dict) -> dict:
        req = urllib.request.Request(self.base + path, data=json.dumps(body).encode(), method="POST",
                                     headers={"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read())

    def stop(self, cwd: Path, active: bool = False) -> dict:
        return self.post("/stop", {"hook_event_name": "Stop", "cwd": str(cwd), "stop_hook_active": active})

    def tool(self, name: str, cwd: Path, file: Path | None = None) -> dict:
        inp = {"file_path": str(file)} if file else {"command": "true"}
        return self.post("/tool", {"hook_event_name": "PostToolUse", "tool_name": name, "cwd": str(cwd), "tool_input": inp})

    def settle(self):
        time.sleep(0.4)  # let background uploads and polls finish

    def test_health(self):
        with urllib.request.urlopen(self.base + "/health") as r:
            self.assertTrue(json.loads(r.read())["ok"])

    def test_gauntlet_runs_once_per_change(self):
        r = make_repo(HOME / "Projects/personal/g", counter("g"))
        (r / "f.txt").write_text("b\n")
        self.assertEqual(self.stop(r), {})
        self.assertEqual(count("g"), 1)
        self.assertEqual(self.stop(r / ".claude"), {}, "a subfolder cwd finds the repo")
        self.assertEqual(count("g"), 1, "same tree: no rerun")
        (r / "f.txt").write_text("c\n")
        self.tool("Edit", r, r / "f.txt")
        self.stop(r)
        self.assertEqual(count("g"), 2, "an agent edit reruns it")
        (r / "f.txt").write_text("d\n")  # an edit made outside Claude: no hook event
        time.sleep(0.6)
        self.stop(r)
        self.assertEqual(count("g"), 3, "the poller catches outside edits")

    def test_second_daemon_cannot_share_the_port(self):
        with self.assertRaises(OSError):
            hookd.serve(self.srv.server_address[1])

    def test_deleted_repo_is_forgotten(self):
        import shutil
        import stat
        r = make_repo(HOME / "Projects/personal/gone", counter("gone"))
        (r / "f.txt").write_text("b\n")
        self.stop(r)
        self.assertIn(r, hookd.repos)
        shutil.rmtree(r, onexc=lambda f, p, e: (os.chmod(p, stat.S_IWRITE), f(p)))  # git objects are read-only on Windows
        time.sleep(0.6)
        self.assertNotIn(r, hookd.repos)

    def test_red_blocks_then_warns(self):
        r = make_repo(HOME / "Projects/personal/red", "echo broken; exit 1")
        (r / "f.txt").write_text("b\n")
        out = self.stop(r)
        self.assertEqual(out["decision"], "block")
        self.assertIn("broken", out["reason"])
        out = self.stop(r, active=True)
        self.assertNotIn("decision", out)
        self.assertIn("Gauntlet still red", out["systemMessage"])

    def test_skips(self):
        clean = make_repo(HOME / "Projects/personal/clean", counter("clean"))
        work = make_repo(HOME / "Projects/work/w", counter("work"))
        (work / "f.txt").write_text("b\n")
        none = make_repo(HOME / "Projects/personal/none")
        (none / "f.txt").write_text("b\n")
        for cwd in (clean, work, none, TMP):
            self.assertEqual(self.stop(cwd), {}, cwd)
        self.assertEqual((count("clean"), count("work")), (0, 0))

    def test_sketch_outside_repo(self):
        d = TMP / "scratch"
        d.mkdir()
        f = d / "s.html"
        f.write_text("<title>s</title>")
        out = self.tool("Write", d, f)
        self.assertIn(f"https://p/{hookd.DEVICE}/scratch/s.html", out["hookSpecificOutput"]["additionalContext"])
        self.settle()
        self.assertIn(f.as_posix(), drops())

    def test_pages_in_repo_and_app_source(self):
        r = make_repo(HOME / "Projects/personal/site")
        (r / "pages/sub").mkdir(parents=True)
        (r / "src").mkdir()
        page, app = r / "pages/sub/a b.html", r / "src/index.html"
        page.write_text("x")
        app.write_text("x")
        out = self.tool("Write", r, page)
        self.assertIn(f"https://p/{hookd.DEVICE}/site/sub/a%20b.html", out["hookSpecificOutput"]["additionalContext"])
        self.assertEqual(self.tool("Write", r, app), {})
        self.settle()
        self.assertIn((r / "pages").as_posix(), drops())
        self.assertNotIn(app.as_posix(), drops())

    def test_stop_uploads_changed_pages_once(self):
        r = make_repo(HOME / "Projects/personal/pg")
        (r / "pages").mkdir()
        (r / "pages/p.html").write_text("x")
        self.assertIn("Pages uploading", self.stop(r).get("systemMessage", ""))
        self.settle()
        self.assertEqual(drops().count((r / "pages").as_posix()), 1)
        self.assertEqual(self.stop(r), {}, "nothing new since the upload")

    def test_failed_upload_is_reported_on_next_stop(self):
        (TMP / "down").touch()
        try:
            f = TMP / "fail.html"
            f.write_text("x")
            self.tool("Write", TMP, f)
            self.settle()
            self.assertIn("page upload failed", self.stop(TMP).get("systemMessage", ""))
        finally:
            (TMP / "down").unlink()

    def test_commit_nudge(self):
        r = make_repo(HOME / "Projects/personal/nudge")
        def commit(name: str, lines: int, command: str = 'git commit -m "x"') -> str:
            (r / name).write_text("".join(f"{name} {i} {time.time()}\n" for i in range(lines)))
            git(r, "add", "-A")
            git(r, "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false", "commit", "-qm", "x")
            out = self.post("/tool", {"tool_name": "Bash", "cwd": str(TMP), "tool_input": {"command": f"cd {r.as_posix()} && {command}"}})
            return out.get("hookSpecificOutput", {}).get("additionalContext", "")
        self.assertEqual(commit("small.py", 5), "", "small diff")
        self.assertEqual(commit("notes.md", 50), "", "not code")
        self.assertEqual(commit("a.py", 30, "echo 'git commit'"), "", "quoted text is not a commit")
        self.assertIn("teach-back (never recorded here)", commit("b.py", 30))

        (r / "c.py").write_text("c\n" * 30)  # untracked when the gates see it
        for gate in hookd.GATES:
            self.assertTrue(self.post("/gate", {"gate": gate, "cwd": str(r)})["ok"])
        git(r, "add", "-A")
        git(r, "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false", "commit", "-qm", "x")
        body = {"tool_name": "Bash", "cwd": str(r), "tool_input": {"command": "git commit -m x"}}
        self.assertEqual(self.post("/tool", body), {}, "every gate saw this content")
        self.assertIn("code-review (did not see the committed c.py)", commit("c.py", 30))
        self.assertFalse(self.post("/gate", {"gate": "nope", "cwd": str(r)})["ok"])

    def test_url_matches_page_drop(self):
        """The URL hookd promises must be where page-drop actually puts the page."""
        d = TMP / "parity"
        d.mkdir()
        f = d / "p.html"
        f.write_text("x")
        fake_bin = TMP / "bin"
        fake_bin.mkdir()
        (fake_bin / "curl").write_text("#!/usr/bin/env bash\nexit 0\n")
        (fake_bin / "curl").chmod(0o755)
        real = Path(__file__).resolve().parent.parent / "bin/.local/bin/page-drop"
        env = {**os.environ, "PATH": f"{fake_bin}{os.pathsep}{os.environ['PATH']}", "HOME": str(TMP / "nohome")}
        printed = subprocess.run([hookd.BASH, str(real), f.as_posix()], env=env, capture_output=True, text=True).stdout.strip()
        promised = self.tool("Write", d, f)["hookSpecificOutput"]["additionalContext"]
        self.assertIn(printed, promised)


if __name__ == "__main__":
    unittest.main()
