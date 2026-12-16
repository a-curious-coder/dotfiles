#!/usr/bin/env bash
# ai-doctor.py: a broken setup must fail with the right lines; an empty setup must pass.
set -u
cd "$(dirname "$0")"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
PY=$(python3 -c 'import sys; print(sys.executable)')  # real binary: a mise shim fails under a fake HOME
doctor() { HOME="$1" USERPROFILE="$1" "$PY" -I ./ai-doctor.py; }

mkdir -p "$T/ok/.claude/skills"
echo "# rules" > "$T/ok/.claude/CLAUDE.md"; echo '{}' > "$T/ok/.claude/settings.json"
out=$(doctor "$T/ok"); [ $? -eq 0 ] || { echo "FAIL clean setup: $out"; fail=1; }

mkdir -p "$T/bad/.claude/skills/no-skill-md"
echo "# rules" > "$T/bad/.claude/CLAUDE.md"
broken="skill link is broken: ~/.claude/skills/broken"
ln -s "$T/nowhere" "$T/bad/.claude/skills/broken" 2>/dev/null || broken="skill has no SKILL.md"  # Windows: no symlinks without admin
cat > "$T/bad/.claude/settings.json" <<'JSON'
{"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "bash \"$HOME/.claude/hooks/missing.sh\""}]}],
           "SessionStart": [{"hooks": [{"type": "command", "command": "[ -f \"$HOME/opt.sh\" ] && bash \"$HOME/opt.sh\" || true"},
                                       {"type": "command", "command": "'/x/installs/node/24.1.0/bin/node' a.js"},
                                       {"type": "command", "command": "'/x/installs/node/22/bin/node' b.js"}]}]}}
JSON
out=$(doctor "$T/bad"); rc=$?
[ $rc -eq 1 ] || { echo "FAIL broken setup exit $rc"; fail=1; }
for want in "$broken" "skill has no SKILL.md: ~/.claude/skills/no-skill-md" \
            ".claude/hooks/missing.sh" "pinned to one runtime version"; do
  printf '%s' "$out" | grep -qF -- "$want" || { echo "FAIL missing line: $want"; fail=1; }
done
printf '%s' "$out" | grep -qF "opt.sh" && { echo "FAIL flagged an optional [ -f ] hook"; fail=1; }
printf '%s' "$out" | grep -F "pinned" | grep -qF "node/22/" && { echo "FAIL flagged a major alias as pinned"; fail=1; }

# --hook: prints the last report at once, and starts no new check within 12 h.
mkdir -p "$T/hk/.cache"; echo "PROBLEM: demo" > "$T/hk/.cache/ai-doctor.report"; touch "$T/hk/.cache/ai-doctor.started"
out=$(HOME="$T/hk" USERPROFILE="$T/hk" "$PY" -I ./ai-doctor.py --hook)
printf '%s' "$out" | grep -qF "PROBLEM: demo" || { echo "FAIL hook did not print the last report"; fail=1; }
: > "$T/hk/.cache/ai-doctor.report"
[ -z "$(HOME="$T/hk" USERPROFILE="$T/hk" "$PY" -I ./ai-doctor.py --hook)" ] || { echo "FAIL hook not silent on a clean report"; fail=1; }

[ $fail -eq 0 ] && echo "all passed"; exit $fail
