#!/usr/bin/env bash
# Each case breaks one claim in a good fixture and expects check-setup-claims.sh to fail on it.
# shellcheck disable=SC2016 # fixtures hold literal $HOME and backticks on purpose
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fails=0

mkdir -p "$T/hooks" "$T/skills/teach-back" "$T/plugins/cache/m/p/1.0/skills/eng/grilling"
touch "$T/hooks/page-drop-hook.sh" "$T/hooks/gauntlet.sh" "$T/hooks/prefer-rg-fd.sh" "$T/skills/teach-back/SKILL.md" "$T/plugins/cache/m/p/1.0/skills/eng/grilling/SKILL.md"
cat >"$T/good.json" <<'EOF'
{"attribution":{"commit":"","pr":""},
 "permissions":{"deny":["mcp__claude-in-chrome__*","mcp__claude-artifacts__publish_version","mcp__claude_ai_Claude_Docs__create"]},
 "hooks":{
  "UserPromptSubmit":[{"hooks":[{"command":"echo after 11 PM"}]}],
  "PreToolUse":[{"hooks":[{"command":"bash \"$HOME/.claude/hooks/prefer-rg-fd.sh\""}]}],
  "SessionStart":[{"hooks":[{"command":"sd prime || true"}]}],
  "PostToolUse":[{"hooks":[{"command":"bash \"$HOME/.claude/hooks/page-drop-hook.sh\""}]}],
  "Stop":[{"hooks":[{"command":"bash \"$HOME/.claude/hooks/gauntlet.sh\""}]}]}}
EOF
printf '# x\n@~/docs/feature-map.md\n## Skill routing\n- Ask `/teach-back`, then `grilling`.\n## Git\n- `not-a-skill`\n' >"$T/good.md"

# run <name> <expect 0|1> <settings> <claude.md> [settings copy]
run() {
  out=$(SETUP_SETTINGS=$3 SETUP_CLAUDE_MD=$4 SETUP_HOOKS_DIR=$T/hooks SETUP_SKILL_DIRS=$T/skills:$T/plugins \
    SETUP_SETTINGS_COPY=${5:-$T/none} \
    SETUP_OS=Darwin SETUP_FEATURE_MAP=${MAP:-$T/map.md} HOME=$T bash "$here/check-setup-claims.sh" 2>&1)
  got=$?
  if [ "$got" -eq "$2" ]; then echo "ok: $1"; else echo "FAIL: $1 (exit $got, want $2): $out"; fails=$((fails + 1)); fi
}
broken() { jq "$1" "$T/good.json" >"$T/$2.json"; run "$2" "${3:-1}" "$T/$2.json" "$T/good.md"; }

printf '| x | `~/hooks/gauntlet.sh` | `~/skills` |\n' >"$T/map.md"
run "good setup passes" 0 "$T/good.json" "$T/good.md"
run "no live settings skips" 0 "$T/missing.json" "$T/good.md"
broken '.attribution.commit = "x"' "co-author trailer back"
broken '.permissions.deny -= ["mcp__claude-in-chrome__*"]' "chrome no longer denied"
broken '.permissions.deny -= ["mcp__claude-artifacts__publish_version"]' "artifacts no longer denied"
broken '.permissions.deny -= ["mcp__claude_ai_Claude_Docs__create"]' "docs no longer denied"
broken 'del(.hooks.UserPromptSubmit)' "11 PM hook gone"
broken 'del(.hooks.SessionStart)' "sd prime hook gone"
broken 'del(.hooks.Stop)' "gauntlet hook gone"
broken 'del(.hooks.PostToolUse)' "page-drop hook gone"
broken '.hooks.PreToolUse[0].hooks[0].command = "bash \"$HOME/.claude/hooks/prefer-rg-fd-old.sh\""' "hook file missing"
# Windows settings name hooks by full path, not $HOME.
broken ".hooks.Stop[0].hooks[0].command = \"bash \\\"$T/hooks/gauntlet.sh\\\"\"" "full hook path present" 0
broken ".hooks.Stop[0].hooks[0].command = \"bash \\\"$T/hooks/gone.sh\\\"\"" "full hook path missing"
# hookd: http hooks satisfy the claims, but only while hookd answers.
jq '.hooks.Stop = [{hooks:[{type:"http",url:"http://127.0.0.1:8789/stop"}]}] | .hooks.PostToolUse = [{hooks:[{type:"http",url:"http://127.0.0.1:8789/tool"}]}]' "$T/good.json" >"$T/http.json"
touch "$T/up"
fileurl() { if command -v cygpath >/dev/null; then echo "file:///$(cygpath -m "$1")"; else echo "file://$1"; fi; } # Windows curl wants file:///C:/
SETUP_HOOKD_HEALTH="$(fileurl "$T/up")" run "http hooks, hookd up" 0 "$T/http.json" "$T/good.md"
SETUP_HOOKD_HEALTH="$(fileurl "$T/down")" run "http hooks, hookd down" 1 "$T/http.json" "$T/good.md"
printf '## Skill routing\n- Use `teach-back` and `gone-skill`.\n' >"$T/bad.md"
run "routed skill missing" 1 "$T/good.json" "$T/bad.md"
cp "$T/good.json" "$T/copy.json"
run "copy matches" 0 "$T/good.json" "$T/good.md" "$T/copy.json"
jq '.extra = 1' "$T/good.json" >"$T/drift.json"
run "copy drifted" 1 "$T/good.json" "$T/good.md" "$T/drift.json"

printf '| x | `~/gone` |\n' >"$T/stale.md"
MAP=$T/stale.md run "feature map path gone" 1 "$T/good.json" "$T/good.md"
MAP=$T/nomap.md run "feature map gone" 1 "$T/good.json" "$T/good.md"
printf '## Skill routing\n- Use `teach-back`.\n' >"$T/noimport.md"
run "feature map not imported" 1 "$T/good.json" "$T/noimport.md"

[ "$fails" -eq 0 ]
