#!/usr/bin/env bash
# Rot check: every claim CLAUDE.md makes about the live setup must still be true.
# 1. "Enforced in code" items are in settings.  2. Hook files that settings run exist.
# 3. Skills named in "Skill routing" are installed.  4. Whetstone's settings copy matches live.
# 5. CLAUDE.md loads the feature map, and each path in the map exists.
# Paths come from env so the test can point them at fixtures.
set -uo pipefail
settings=${SETUP_SETTINGS:-$HOME/.claude/settings.json}
claude_md=${SETUP_CLAUDE_MD:-$HOME/.claude/CLAUDE.md}
hooks_dir=${SETUP_HOOKS_DIR:-$HOME/.claude/hooks}
skill_dirs=${SETUP_SKILL_DIRS:-$HOME/.claude/skills:$HOME/.claude/plugins}
case "$(uname -s)" in Darwin) copy_name=settings.json ;; *) copy_name=settings.windows.json ;; esac
copy=${SETUP_SETTINGS_COPY:-$HOME/Projects/personal/whetstone/claude-config/$copy_name}

# CI and fresh machines have no live setup to check.
[ -f "$settings" ] || { echo "skipped: no live settings at $settings"; exit 0; }
fails=0
fail() { echo "rot: $*" >&2; fails=$((fails + 1)); }

# 1. Each claim in the "Enforced in code" line, as a jq test on settings.
claim() { jq -e "$2" "$settings" >/dev/null || fail "CLAUDE.md claims $1, settings do not"; }
claim "no co-author trailer" '.attribution.commit == "" and .attribution.pr == ""'
claim "Claude in Chrome denied" '.permissions.deny | index("mcp__claude-in-chrome__*")'
claim "remote artifacts denied" '.permissions.deny | index("mcp__claude-artifacts__publish_version")'
claim "Claude Docs denied" '.permissions.deny | index("mcp__claude_ai_Claude_Docs__create")'
claim "the 11 PM check" '[.hooks.UserPromptSubmit[]?.hooks[].command] | any(test("after 11 PM"))'
claim "rg/fd over grep/find" '[.hooks.PreToolUse[]?.hooks[].command] | any(test("prefer-rg-fd"))'
claim "sd prime at session start" '[.hooks.SessionStart[]?.hooks[].command] | any(test("sd prime"))'
claim "the gauntlet Stop hook" '[.hooks.Stop[]?.hooks[] | .url // .command] | any(test("8789/stop|gauntlet[.]sh"))'
claim "the page-drop hook" '[.hooks.PostToolUse[]?.hooks[] | .url // .command] | any(test("8789/tool|page-drop-hook"))'
# hookd answers those over HTTP; a down hookd fails silently in Claude Code, so ask it.
health=${SETUP_HOOKD_HEALTH:-http://127.0.0.1:8789/health}
if jq -e '[.hooks[][].hooks[].url // empty] | any(test("127.0.0.1:8789"))' "$settings" >/dev/null; then
  curl -sf -m 2 "$health" >/dev/null || fail "settings send hooks to hookd, which is not answering ($health); run scripts/hookd-setup.sh"
fi

# 2. A hook whose file is gone fails silently in Claude Code, so look for each one.
# Mac commands say $HOME/.claude/hooks/x; Windows ones give the full C:/ or C:\ path.
while read -r f; do
  f=${f//\\//}
  # shellcheck disable=SC2016 # matching the literal text $HOME in the command
  case "$f" in
    '$HOME/.claude/hooks/'*) f=$hooks_dir/${f##*/} ;;
    *) if command -v cygpath >/dev/null; then f=$(cygpath -u "$f"); fi ;;
  esac
  [ -f "$f" ] || fail "settings run hook $f, which does not exist"
done < <(jq -r '[.hooks[][].hooks[].command // empty] | .[]' "$settings" | tr -d '\r' |
  rg -o '[^" ]*hooks[/\\][A-Za-z0-9._-]+\.(sh|py|mjs|ps1)' | sort -u)

# 3. Skill names in backticks in the "## Skill routing" section.
if [ -f "$claude_md" ]; then
  # Fixed-depth globs, not rg or **: Windows rg refuses the junctions that link skills in, and ** took a minute there.
  # Depths: skills/<name>, plugins/synced/<id>/<plugin>/skills/<name>,
  # plugins/cache/<market>/<plugin>/<version>/skills/[<group>/]<name>.
  installed=$(shopt -s nullglob; IFS=:; for d in $skill_dirs; do
    printf '%s\n' "$d"/*/SKILL.md "$d"/*/*/*/skills/*/SKILL.md "$d"/*/*/*/*/skills/*/SKILL.md "$d"/*/*/*/*/skills/*/*/SKILL.md
  done | sed 's#/SKILL.md$##; s#.*/##' | sort -u)
  while read -r s; do
    rg -qx -- "$s" <<<"$installed" || fail "CLAUDE.md routes to skill '$s', which is not installed"
  done < <(sed -n '/^## Skill routing/,/^## /p' "$claude_md" | rg -o '`/?[a-z][a-z-]*`' | tr -d '`/' | sort -u)
fi

# 4. Claude Code rewrites settings in place, so whetstone keeps a hand-made copy. Catch drift.
if [ -f "$copy" ]; then
  diff -q <(jq -S . "$settings") <(tr -d '\r' <"$copy" | jq -S .) >/dev/null ||
    fail "whetstone copy $copy differs from live settings; refresh it (see claude-config/README.md)"
fi

# 5. The map lists Mac paths, so only the Mac can check them.
map=${SETUP_FEATURE_MAP:-$(dirname "$0")/../docs/feature-map.md}
if [ "${SETUP_OS:-$(uname -s)}" = Darwin ]; then
  rg -q '^@.*feature-map[.]md$' "$claude_md" || fail "CLAUDE.md does not import the feature map"
  [ -f "$map" ] || fail "feature map $map does not exist"
  while read -r p; do
    [ -e "$HOME/${p#??}" ] || fail "feature map names $p, which does not exist"
  done < <(rg -o '`~/[^`]+`' "$map" | tr -d '`')
fi

[ "$fails" -eq 0 ] && echo "setup claims: all true"
exit $((fails > 0))
