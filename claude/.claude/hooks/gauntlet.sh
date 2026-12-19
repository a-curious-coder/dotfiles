#!/usr/bin/env bash
# Stop hook: the agent proves "done" to a machine. A repo opts in with .claude/gauntlet,
# one fast shell command run from the repo root. Slow suites do not belong in it.
# Red on the first stop: block, and give the agent the output. Red again: let it stop, and tell Callum.
input=$(cat)
cwd=$(jq -r '.cwd // empty' <<<"$input")
active=$(jq -r '.stop_hook_active // false' <<<"$input")
root=$(git -C "${cwd:-.}" rev-parse --show-toplevel 2>/dev/null) || exit 0
# Git for Windows prints C:/Users/...; Git Bash $HOME is /c/Users/..., so compare in one form.
command -v cygpath >/dev/null && root=$(cygpath -u "$root")
# The gauntlet file is code that runs on every stop, so only Callum's own repos may run it, never a fresh clone.
case "$root/" in "$HOME/Projects/personal/"*) ;; *) exit 0 ;; esac
[ -f "$root/.claude/gauntlet" ] || exit 0
[ -n "$(git -C "$root" status --porcelain)" ] || exit 0 # nothing changed, nothing to prove
out=$(cd "$root" && bash .claude/gauntlet 2>&1) && exit 0
out=$(tail -c 4000 <<<"$out")
if [ "$active" = true ]; then
  jq -n --arg m "Gauntlet still red in $root after one retry. Last output: $out" '{systemMessage:$m}'
else
  jq -n --arg r "The repo gauntlet (.claude/gauntlet) fails. Fix it, or say why it cannot pass, before you stop.
$out" '{decision:"block",reason:$r}'
fi
