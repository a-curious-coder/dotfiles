#!/usr/bin/env bash
# Stop hook: the agent proves "done" to a machine. A repo opts in with .claude/gauntlet,
# one fast shell command run from the repo root. Slow suites do not belong in it.
# Red on the first stop: block, and give the agent the output. Red again: let it stop, and tell Callum.
# Green is remembered: a later stop with the same tree skips the run (one git call plus bash builtins).
input=$(cat)
{ read -r cwd; read -r active; } < <(jq -r '(.cwd // "."), (.stop_hook_active // false)' <<<"$input")
cwd=${cwd%$'\r'} active=${active%$'\r'} # Windows jq ends lines with CRLF; read keeps the CR
{ read -r root; read -r gitdir; } < <(git -C "$cwd" rev-parse --show-toplevel --absolute-git-dir 2>/dev/null)
[ -n "$root" ] || exit 0
# Git for Windows prints C:/Users/...; Git Bash $HOME is /c/Users/..., so compare in one form.
command -v cygpath >/dev/null && root=$(cygpath -u "$root")
# The gauntlet file is code that runs on every stop, so only Callum's own repos may run it, never a fresh clone.
case "$root/" in "$HOME/Projects/personal/"*) ;; *) exit 0 ;; esac
[ -f "$root/.claude/gauntlet" ] || exit 0

# HEAD, staged, unstaged and untracked in one call. Lines that do not start with "#" are changes.
state=$(git -C "$root" status --porcelain=v2 --branch --untracked-files=all)
[[ $'\n'$state == *$'\n'[!#]* ]] || exit 0 # nothing changed, nothing to prove

# Fresh = same status as the last green run, and no changed file edited since that run started.
stamp=$gitdir/gauntlet-green
fresh() {
  [ -f "$stamp" ] || return 1
  local saved line path
  IFS= read -r -d '' saved <"$stamp"
  [ "$saved" == "$state" ] || return 1
  while IFS= read -r line; do
    case "$line" in
      '#'*) continue ;;
      '? '*) path=${line#? } ;;
      '1 '*) path=${line#* * * * * * * * } ;;
      '2 '*) path=${line#* * * * * * * * * }; path=${path%%$'\t'*} ;;
      *) return 1 ;; # unmerged: always run
    esac
    [[ $path == '"'* ]] && return 1 # git quoted an odd name; do not guess
    [ -e "$root/$path" ] || continue  # deleted: the status line already says so
    [ "$root/$path" -nt "$stamp" ] && return 1
  done <<<"$state"
  return 0
}
fresh && exit 0

printf '%s' "$state" >"$stamp.run" # its mtime marks the start of this run
if out=$(cd "$root" && bash .claude/gauntlet 2>&1); then
  mv -f "$stamp.run" "$stamp"
  exit 0
fi
rm -f "$stamp.run" "$stamp"
out=$(tail -c 4000 <<<"$out")
if [ "$active" = true ]; then
  jq -n --arg m "Gauntlet still red in $root after one retry. Last output: $out" '{systemMessage:$m}'
else
  jq -n --arg r "The repo gauntlet (.claude/gauntlet) fails. Fix it, or say why it cannot pass, before you stop.
$out" '{decision:"block",reason:$r}'
fi
