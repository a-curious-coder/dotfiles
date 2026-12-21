#!/usr/bin/env bash
# Make Codex follow the Claude setup: the same rules, skills and hooks.
# ~/.claude is the source. Run again after a change there; a second run changes nothing.
# Each file it replaces goes to ~/.codex/removed-<date>/.
set -euo pipefail
C="$HOME/.claude"; X="${CODEX_HOME:-$HOME/.codex}"; A="$HOME/.agents/skills"
BK="$X/removed-$(date +%F)"
stash() { mkdir -p "$BK"; mv "$1" "$BK/$(basename "$1").$(date +%s)"; echo "moved $1 -> $BK"; }

# 1 Rules: Codex reads the same file as Claude.
if [ "$(readlink "$X/AGENTS.md" 2>/dev/null)" != "$C/CLAUDE.md" ]; then
  { [ -e "$X/AGENTS.md" ] || [ -L "$X/AGENTS.md" ]; } && stash "$X/AGENTS.md"
  ln -s "$C/CLAUDE.md" "$X/AGENTS.md"
fi

# 2 Skills: one link for each Claude skill, and nothing else (.system stays).
#   Only folders with a SKILL.md: skills/synced holds the Claude app's own skills.
mkdir -p "$X/skills"
for s in "$C"/skills/*/SKILL.md; do
  # Link the folder of the real SKILL.md: Codex skips a SKILL.md that is a symlink.
  n=$(basename "$(dirname "$s")"); src=$(dirname "$(readlink -f "$s")"); cur="$X/skills/$n"
  [ "$(readlink "$cur" 2>/dev/null)" = "$src" ] && continue
  { [ -e "$cur" ] || [ -L "$cur" ]; } && stash "$cur"
  ln -s "$src" "$cur"
done
for cur in "$X"/skills/*; do [ -e "$C/skills/$(basename "$cur")/SKILL.md" ] || stash "$cur"; done

# 3 The shared ~/.agents/skills (Ovis and memex read it too): leave the files,
#   but Codex shows only the ones Claude also has (a skill link or a plugin).
plugin_skills=$(jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "$C/settings.json" |
  while IFS=@ read -r p m; do [ -d "$C/plugins/cache/$m/$p" ] && find "$C/plugins/cache/$m/$p" -path '*/skills/*' -name SKILL.md; done |
  xargs -I{} dirname {} | xargs -I{} basename {} | sort -u)
PLUGIN_SKILLS="$plugin_skills" python3 - "$X/config.toml" "$A" "$C/skills" <<'PY'
import os, re, sys, pathlib
cfg, shared, claude = map(pathlib.Path, sys.argv[1:])
keep = set(os.environ["PLUGIN_SKILLS"].split())
block = ["# >>> codex-sync (dotfiles) >>>"]
for md in sorted(shared.glob("*/SKILL.md")):
    name = md.parent.name
    if name in keep or (claude / name).exists():
        continue
    block += ["[[skills.config]]", f'path = "{md}"', "enabled = false"]
block.append("# <<< codex-sync (dotfiles) <<<")
text = cfg.read_text() if cfg.exists() else ""
text = re.sub(r"\n?# >>> codex-sync \(dotfiles\) >>>.*?# <<< codex-sync \(dotfiles\) <<<\n?", "\n", text, flags=re.S)
cfg.write_text(text.rstrip("\n") + "\n\n" + "\n".join(block) + "\n")
PY

# 4 Hooks: Claude's hooks for the events Codex has. Codex runs shell commands
#   as Bash, so file-tool matchers become Bash. Herdr keeps its Codex script.
#   ADHD mode: while the Claude plugin is on, the newest copy of its always-on hook.
adhd=""
if [ "$(jq -r '.enabledPlugins["i-have-adhd@i-have-adhd"] // false' "$C/settings.json")" = true ]; then
  # shellcheck disable=SC2012 # fixed plugin cache paths; ls feeds sort -V to pick the newest version
  adhd=$(ls -d "$C"/plugins/cache/i-have-adhd/i-have-adhd/*/hooks/always-on.js 2>/dev/null | sort -V | tail -1)
fi
hooks=$(jq --arg herdr "bash '$X/herdr-agent-state.sh' session" \
           --arg adhd "${adhd:+node '$adhd'}" '
  .hooks | with_entries(select(.key | IN("SessionStart", "UserPromptSubmit", "PreToolUse", "Stop")))
  | with_entries(.value |= (map(.hooks |= map(select(.type == "command" and (.command | test("8789/health") | not)))) | map(select(.hooks | length > 0))))
  # Codex has no http hooks, so it runs the command hooks that Claude now gets from hookd.
  | .Stop = [{hooks: [{type: "command", command: "bash \"$HOME/.claude/hooks/gauntlet.sh\"", timeout: 300},
                      {type: "command", command: "bash \"$HOME/.claude/hooks/page-drop-stop.sh\"", timeout: 60}]}]
  | .PreToolUse |= map(select(.matcher | test("Bash")) | .matcher = "Bash")
  | .SessionStart |= map(select(any(.hooks[]; .command | test("herdr")) | not))
  | .SessionStart += [{hooks: [{type: "command", command: $herdr, timeout: 10}]}]
  | if $adhd == "" then . else .SessionStart += [{matcher: "startup|resume|clear|compact",
                                                  hooks: [{type: "command", command: $adhd, timeout: 5}]}] end
  | {hooks: .}' "$C/settings.json")
if [ "$hooks" != "$(jq . "$X/hooks.json" 2>/dev/null)" ]; then
  [ -e "$X/hooks.json" ] && stash "$X/hooks.json"
  printf '%s\n' "$hooks" > "$X/hooks.json"
  echo "hooks.json changed: open codex and approve the hooks once (/hooks)."
fi
echo "codex-sync: done"
