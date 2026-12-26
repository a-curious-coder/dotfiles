#!/usr/bin/env bash
# Windows (Git Bash) stand-in for `stow claude`. Symlinks need admin rights here, so it uses
# directory junctions and a CLAUDE.md import stub instead. Safe to re-run: it changes only what is missing.
# Usage: scripts/claude-windows.sh [real vault folder]   (default: ~/Documents/my-vault)
set -euo pipefail
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) ;; *) echo "Windows only. On macOS/Linux run: stow claude" >&2; exit 1 ;; esac
command -v jq >/dev/null || { echo "Needs jq: winget install jqlang.jq" >&2; exit 1; }

DOT="$(cd "$(dirname "$0")/.." && pwd)"
PKG="$DOT/claude/.claude"
C="$HOME/.claude"
VAULT_REAL="${1:-$HOME/Documents/my-vault}"
BACKUP="$C/skills-removed/$(date +%F)"
BASH_EXE="C:/Program Files/Git/bin/bash.exe"
mkdir -p "$C/skills"

junction() { MSYS2_ARG_CONV_EXCL='*' cmd /c mklink /J "$(cygpath -w "$2")" "$(cygpath -w "$1")" >/dev/null; }
link_dir() {
  local src="$1" dst="$2"
  if [ -L "$dst" ]; then
    [ "$(readlink "$dst")" = "$src" ] || echo "CONFLICT: $dst links to $(readlink "$dst"), not $src"
    return 0
  fi
  if [ -e "$dst" ]; then mkdir -p "$BACKUP"; mv "$dst" "$BACKUP/"; echo "backed up: $dst -> $BACKUP"; fi
  junction "$src" "$dst" && echo "linked: $dst"
}

# 1. Skills in this repo.
for d in "$PKG"/skills/*/; do d="${d%/}"; link_dir "$d" "$C/skills/$(basename "$d")"; done
# The whole hooks folder: the PowerShell hooks find their files and state at ~/.claude/hooks.
# Their state files (.speak.txt, speak.off) land in the repo folder, where .gitignore skips them.
link_dir "$PKG/hooks" "$C/hooks"

# 2. CLAUDE.md: a file cannot be a junction, so a stub imports the repo copy.
MARK="<!-- written by dotfiles/scripts/claude-windows.sh -->"
if [ -f "$C/CLAUDE.md" ] && ! grep -qF "$MARK" "$C/CLAUDE.md"; then
  mkdir -p "$BACKUP"; mv "$C/CLAUDE.md" "$BACKUP/CLAUDE.md"; echo "backed up: CLAUDE.md -> $BACKUP"
fi
cat > "$C/CLAUDE.md" <<EOF
$MARK
@$(cygpath -m "$PKG/CLAUDE.md")

## This machine: Windows
- \`~/Desktop/the-vault\` is a junction to \`$(cygpath -m "$VAULT_REAL")\`, the same vault through Obsidian Sync.
- Open a local page with \`start\`, not \`open\`.
- \`my-taste.py\`, \`work-log.py\` and commit-review run only on the Mac.
EOF
echo "wrote: $C/CLAUDE.md"

# 3. The vault alias that every rule and skill uses.
if [ -d "$VAULT_REAL" ]; then
  link_dir "$VAULT_REAL" "$HOME/Desktop/the-vault"
  attrib +h "$(cygpath -w "$HOME/Desktop/the-vault")" //L >/dev/null 2>&1 || true
else
  echo "SKIPPED vault alias: $VAULT_REAL does not exist"
fi

# 4. Portable hooks and settings, merged into settings.json. Existing entries are kept.
H="$(cygpath -m "$PKG/hooks")"
# The guard makes the hook a no-op when WSL Claude loads this file as project settings (cwd C:\Users\callu).
run() { printf '[ -x "%s" ] || exit 0; "%s" "%s/%s"' "$BASH_EXE" "$BASH_EXE" "$H" "$1"; }
# shellcheck disable=SC2016 # the hook expands $(date) when it runs, not now
NIGHT='h=$(date +%H); if [ "$h" -ge 23 ] || [ "$h" -lt 5 ]; then echo "Local time is $(date +%H:%M), after 11 PM. CLAUDE.md session boundary: before starting new agent-driven work (not a quick question), ask Callum to confirm he wants to keep going, unless he already confirmed tonight in this session."; fi'
SD='[ -d .seeds ] && command -v sd >/dev/null && sd prime || true'
[ -f "$C/settings.json" ] || echo '{}' > "$C/settings.json"
cp "$C/settings.json" "$C/settings.json.bak"
jq --arg guard "$(run vault-private-guard.sh)" --arg rgfd "$(run prefer-rg-fd.sh)" \
   --arg skill "$(run log-skill-usage.sh)" --arg night "$NIGHT" --arg sd "$SD" \
   --arg doctor "[ -f \"$H/ai-doctor.py\" ] || exit 0; python3 -I \"$H/ai-doctor.py\" --hook" \
   --arg vault "$(cygpath -u "$VAULT_REAL")" \
   --arg herdr "command -v powershell >/dev/null || exit 0; powershell -NoProfile -ExecutionPolicy Bypass -File \"$(cygpath -w "$PKG/hooks/herdr-agent-state.ps1")\" session" \
   --arg usage "command -v powershell >/dev/null || exit 0; powershell -NoProfile -ExecutionPolicy Bypass -File \"$(cygpath -w "$PKG/hooks/claude-usage-context.ps1")\"" \
   --arg status "command -v powershell >/dev/null || exec bash \"\$HOME/.claude/statusline-command.sh\"; powershell -ExecutionPolicy Bypass -File \"$(cygpath -w "$PKG/hooks/ponytail-statusline.ps1")\"" '
  def add($ev; $matcher; $cmd; $timeout):
    .hooks[$ev] = ((.hooks[$ev] // []) as $a
      | if any($a[]?.hooks[]?; .command == $cmd) then $a
        else $a + [({hooks: [{type: "command", command: $cmd, timeout: $timeout}]}
                    + (if $matcher == "" then {} else {matcher: $matcher} end))] end);
  def add($ev; $matcher; $cmd): add($ev; $matcher; $cmd; 10);
  .env.CLAUDE_VAULT = $vault
  | .attribution = {commit: "", pr: ""}
  | .permissions.deny = (((.permissions.deny // []) + ["mcp__claude-in-chrome", "mcp__claude-in-chrome__*", "mcp__claude-artifacts__publish_version", "mcp__claude-artifacts__publish_files", "mcp__claude-artifacts__edit_version", "mcp__claude-artifacts__create_from_type", "mcp__claude-artifacts__copy_file", "mcp__claude-artifacts__copy_asset", "mcp__claude-artifacts__upload_asset", "mcp__claude_ai_Claude_Docs__batch", "mcp__claude_ai_Claude_Docs__create", "mcp__claude_ai_Claude_Docs__update"]) | unique)
  | add("PreToolUse"; "Read|Grep|Bash|PowerShell"; $guard)
  | add("PreToolUse"; "Bash"; $rgfd)
  | add("PostToolUse"; "Skill"; $skill)
  | add("UserPromptSubmit"; ""; $night)
  | add("SessionStart"; "startup|clear|compact"; $sd)
  | add("SessionStart"; "startup"; $doctor)
  | add("SessionStart"; "^(startup|resume|clear|compact|fork)$"; $herdr)
  | add("SessionStart"; "^(startup|resume|clear|compact|fork)$"; $usage)
  | .statusLine //= {type: "command", command: $status}
' "$C/settings.json.bak" > "$C/settings.json"
echo "merged hooks into: $C/settings.json (previous copy: settings.json.bak)"

# 5. hookd answers the gauntlet and page hooks over HTTP (no process per hook).
bash "$DOT/scripts/hookd-setup.sh"

echo
echo "Done. Check: bash \"$PKG/hooks/prefer-rg-fd.test.sh\" && bash \"$PKG/hooks/vault-private-guard.test.sh\" && bash \"$PKG/hooks/gauntlet.test.sh\" && bash \"$PKG/hooks/page-drop-hook.test.sh\" && bash \"$PKG/hooks/page-drop-stop.test.sh\""
