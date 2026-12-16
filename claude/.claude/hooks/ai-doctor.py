#!/usr/bin/env python3
"""Check that the AI setup (Claude, plus Codex where it is installed) works.
Repair what is safe to repair; report the rest.

  ai-doctor.py          full report; exit 1 when a problem needs you
  ai-doctor.py --hook   for SessionStart: prints the last report (silent when all is well),
                        and starts a new check in the background at most every 12 h
"""
import filecmp, json, os, re, shlex, shutil, subprocess, sys, time, tomllib
from pathlib import Path

HOME = Path.home()
C, X = HOME / ".claude", HOME / ".codex"
DOT = Path(__file__).resolve().parents[3]  # <dotfiles>/claude/.claude/hooks/ai-doctor.py
WIN = os.name == "nt"
BASH = shutil.which("bash") or "bash"  # by PATH: plain "bash" on Windows starts WSL from System32
problems, warnings, fixed = [], [], []
repos = {DOT}


def run(cmd, cwd=None):
    # No stdin: a child that waits for input must not hang the session start.
    return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=60, stdin=subprocess.DEVNULL)


def last_line(r):
    return ((r.stdout + r.stderr).strip().splitlines() or ["(no output)"])[-1][:160]


def git_top(p):
    r = run(["git", "-C", str(p if p.is_dir() else p.parent), "rev-parse", "--show-toplevel"])
    return Path(r.stdout.strip()).resolve() if r.returncode == 0 else None


def load_json(p):
    try:
        return json.loads(p.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        problems.append(f"{p} cannot be read: {e}")
        return {}


def heal_codex():
    sync = DOT / "scripts" / "codex-sync.sh"
    if WIN or not X.is_dir() or not sync.exists():
        return
    r = run([BASH, str(sync)])
    if r.returncode:
        problems.append(f"codex-sync.sh failed: {last_line(r)}")
    fixed.extend("codex: " + l for l in r.stdout.splitlines() if l.strip() and l != "codex-sync: done")


def check_rules():
    md = C / "CLAUDE.md"
    if not md.is_file() or not md.read_text(encoding="utf-8").strip():
        return problems.append("~/.claude/CLAUDE.md is missing or empty")
    for line in md.read_text(encoding="utf-8").splitlines():  # Windows stub: @<path> imports
        if line.startswith("@") and not Path(line[1:].strip()).expanduser().exists():
            problems.append(f"~/.claude/CLAUDE.md imports a missing file: {line[1:].strip()}")
    if X.is_dir() and not WIN:
        a = X / "AGENTS.md"
        if not a.exists() or a.resolve() != md.resolve():
            problems.append("~/.codex/AGENTS.md is not the Claude rules: run scripts/codex-sync.sh")


def hook_commands():
    s = load_json(C / "settings.json")
    for ev, groups in s.get("hooks", {}).items():
        for g in groups:
            for h in g.get("hooks", []):
                yield "Claude " + ev, h.get("command", "")
    if "command" in s.get("statusLine", {}):
        yield "Claude statusLine", s["statusLine"]["command"]
    if (X / "hooks.json").exists():
        for ev, groups in load_json(X / "hooks.json").get("hooks", {}).items():
            for g in groups:
                for h in g.get("hooks", []):
                    yield "Codex " + ev, h.get("command", "")


def check_hook_paths():
    for where, cmd in hook_commands():
        try:
            tokens = shlex.split(cmd, posix=not WIN)
        except ValueError:
            continue
        for t in tokens:
            t = t.strip("'\"").replace("${HOME}", str(HOME)).replace("$HOME", str(HOME))
            if "$(" in t or not re.match(r"^(/|~|[A-Za-z]:[\\/])", t) or t.startswith(("/dev/", "/tmp")):
                continue
            p = Path(t).expanduser()
            if re.search(r"[\\/]installs[\\/][^\\/]+[\\/]\d+\.\d+\.\d+", t):  # a major alias like node/24 is fine
                warnings.append(f"{where} hook is pinned to one runtime version and breaks on upgrade: {t}")
            if not p.exists() and "[ -f" not in cmd:  # a command with [ -f checks for the file itself
                problems.append(f"{where} hook runs a missing file: {t}")
            elif p.is_file() and (top := git_top(p.resolve())):
                repos.add(top)


def check_guard_tests():
    for t in sorted((DOT / "claude" / ".claude" / "hooks").glob("*.test.sh")):
        if t.name == "ai-doctor.test.sh":  # it runs this script: no loop
            continue
        r = run([BASH, t.as_posix()])  # Git Bash eats the backslashes of a Windows path
        if r.returncode:
            problems.append(f"{t.name} fails: {last_line(r)}")


def check_skills():
    for d in sorted((C / "skills").iterdir()) if (C / "skills").is_dir() else []:
        if d.name.startswith((".", "_")) or d.name == "synced":  # synced: the Claude app's own skills
            continue
        if not d.exists():
            problems.append(f"skill link is broken: ~/.claude/skills/{d.name}")
        elif d.is_dir() and not (d / "SKILL.md").exists():
            problems.append(f"skill has no SKILL.md: ~/.claude/skills/{d.name}")
        elif (top := git_top(d.resolve())):
            repos.add(top)
    for top in sorted(repos):
        check = top / "scripts" / "check_skills.py"
        if check.exists():
            r = run([sys.executable, "-I", str(check), "--installed"], cwd=top)
            if r.returncode:
                problems.append(f"{top.name} skill checks fail: {last_line(r)}")


def check_codex_trust():
    hooks = X / "hooks.json"
    if WIN or not hooks.exists() or not (X / "config.toml").exists():
        return
    try:
        state = tomllib.loads((X / "config.toml").read_text()).get("hooks", {}).get("state", {})
    except tomllib.TOMLDecodeError as e:
        return problems.append(f"~/.codex/config.toml is not valid TOML: {e}")
    want = [f"{hooks}:{re.sub(r'(?<!^)([A-Z])', r'_\1', ev).lower()}:{i}:{j}"
            for ev, groups in load_json(hooks).get("hooks", {}).items()
            for i, g in enumerate(groups) for j, _ in enumerate(g.get("hooks", []))]
    off = [k for k in want if k not in state or state[k].get("enabled") is False]
    if off:
        problems.append(f"Codex skips {len(off)} of {len(want)} hooks until you approve them: run codex, then /hooks")


def check_codex_skills():
    """Each Claude skill must be in the catalog Codex gives its model (it was not, 3 ways, on 2026-12-16)."""
    if WIN or not X.is_dir() or not shutil.which("codex"):
        return
    r = run(["codex", "debug", "prompt-input"], cwd=str(CACHE))
    text = r.stdout.encode().decode("unicode_escape", "ignore")
    names = set(re.findall(r"(?m)^- (?:[\w-]+:)?([\w.-]+): ", text[text.rfind("### Available skills"):]))
    if r.returncode or not names:
        return problems.append(f"cannot read the Codex skill catalog: {last_line(r)}")
    missing = sorted(d.name for d in (C / "skills").iterdir()
                     if (d / "SKILL.md").exists() and not d.name.startswith((".", "_")) and d.name not in names)
    if missing:
        problems.append(f"Codex cannot see {len(missing)} Claude skill(s): {', '.join(missing[:6])}")


def check_codex_doctor():
    """Relay Codex's own health check: every failure, and warnings that config can fix."""
    if WIN or not X.is_dir() or not shutil.which("codex"):
        return
    r = run(["codex", "doctor", "--json"])
    try:
        checks = json.loads(r.stdout)["checks"]
    except (ValueError, KeyError):
        return problems.append(f"codex doctor gave no report: {last_line(r)}")
    for c in checks.values() if isinstance(checks, dict) else checks:
        detail = ", ".join(f"{k}: {v}" for k, v in (c.get("details") or {}).items() if "not set" in str(v) or "ignored" in str(v))
        line = f"codex doctor {c['id']}: {c.get('summary', '')}" + (f" ({detail})" if detail else "")
        if c.get("status") in ("fail", "error"):
            problems.append(line)
        elif c.get("status") == "warning" and c["id"].split(".")[0] in ("config", "mcp", "auth", "installation", "hooks", "skills"):
            warnings.append(line)


def heal_settings_snapshot():
    live = C / "settings.json"
    for top in sorted(repos):
        snap = top / "claude-config" / ("settings.windows.json" if WIN else "settings.json")
        if snap.exists() and live.exists() and not filecmp.cmp(live, snap, shallow=False):
            shutil.copyfile(live, snap)
            fixed.append(f"copied live settings to {snap}")


def check_stow():
    if WIN or not (C / "CLAUDE.md").is_symlink():
        return
    r = run(["git", "ls-files", "claude/.claude"], cwd=DOT)
    gone = [f for f in r.stdout.split("\n") if f and f != "claude/.claude/.gitignore"
            and not (C / f.removeprefix("claude/.claude/")).exists()]
    if gone:
        problems.append(f"{len(gone)} dotfiles files are not linked into ~/.claude "
                        f"(cd {DOT} && stow -R claude): {', '.join(g.rsplit('/', 1)[-1] for g in gone[:4])}")


def owner(top):
    url = run(["git", "-C", str(top), "remote", "get-url", "origin"]).stdout.strip()
    m = re.search(r"[:/]([^/:]+)/[^/]+?(?:\.git)?$", url)
    return m.group(1).lower() if m else None


def check_repos():
    mine = owner(DOT)
    for top in sorted(repos):
        if top != DOT and owner(top) != mine:  # someone else's repo: its state is not ours to report
            continue
        run(["git", "-C", str(top), "update-index", "-q", "--refresh"])
        changed = run(["git", "-C", str(top), "diff", "--name-only", "HEAD"]).stdout.split()
        new = run(["git", "-C", str(top), "ls-files", "--others", "--exclude-standard"]).stdout.split()
        ahead = run(["git", "-C", str(top), "rev-list", "--count", "@{u}..HEAD"])
        bits = []
        if changed or new:
            bits.append(f"{len(changed) + len(new)} uncommitted")
        if ahead.returncode:
            bits.append("no upstream")
        elif ahead.stdout.strip() != "0":
            bits.append(f"{ahead.stdout.strip()} unpushed")
        if bits:
            warnings.append(f"{top.name}: {', '.join(bits)}")


CACHE = HOME / ".cache"
STARTED, REPORT = CACHE / "ai-doctor.started", CACHE / "ai-doctor.report"


def hook():
    """Print the last report at once; start a new check in the background when the last is 12 h old.
    A hook has a short timeout (10 s on Windows) and a full check can take 40 s."""
    if REPORT.exists() and (text := REPORT.read_text(encoding="utf-8").strip()):
        print("AI setup doctor (last check). Tell Callum these lines first, one per line, before anything else:")
        print(text)
    if STARTED.exists() and time.time() - STARTED.stat().st_mtime < 12 * 3600:
        return 0
    CACHE.mkdir(parents=True, exist_ok=True)
    STARTED.touch()
    flags = {"creationflags": 0x00000008 | 0x00000200} if WIN else {"start_new_session": True}  # detached
    subprocess.Popen([sys.executable, "-I", __file__, "--write"], stdin=subprocess.DEVNULL,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, **flags)
    return 0


def main():
    if "--hook" in sys.argv:
        return hook()
    for step in (heal_codex, check_rules, check_hook_paths, check_guard_tests, check_skills,
                 check_codex_trust, check_codex_skills, check_codex_doctor, heal_settings_snapshot, check_stow, check_repos):
        try:
            step()
        except Exception as e:  # one broken check must not hide the others
            problems.append(f"{step.__name__} crashed: {e!r}")
    lines = ([f"PROBLEM: {p}" for p in problems] + [f"FIXED: {f}" for f in fixed]
             + [f"WARN: {w}" for w in warnings])
    CACHE.mkdir(parents=True, exist_ok=True)
    REPORT.write_text("\n".join(lines), encoding="utf-8")  # the next session start shows it
    if "--write" in sys.argv:
        return 0
    print("\n".join(lines + ["ai-doctor: " + (f"{len(problems)} problem(s)" if problems else "all checks pass")]))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
