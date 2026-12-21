#!/usr/bin/env bash
# PostToolUse (Write|Edit|MultiEdit): every HTML sketch goes to https://pages.chimera-tiyanki.ts.net.
# A sketch is .html outside any git repo (scratchpad) or in a repo's pages/ folder.
# Other HTML in a repo is app source and stays local. Never blocks: a failed drop only warns.
input=$(cat)
f=$(jq -r '.tool_input.file_path // empty' <<<"$input")
command -v cygpath >/dev/null && [ -n "$f" ] && f=$(cygpath -m "$f") # Windows: C:\x and /c/x both become C:/x, the form git prints
case "$f" in *.html | *.htm) ;; *) exit 0 ;; esac
[ -f "$f" ] || exit 0
here=$(cd "$(dirname "$(realpath "$0")")" && pwd)
drop=${PAGE_DROP:-$here/../../../bin/.local/bin/page-drop} # the script's own spot in dotfiles; PATH differs per OS

if root=$(git -C "$(dirname "$f")" rev-parse --show-toplevel 2>/dev/null); then
  case "$f" in "$root"/pages/*) arg=$root/pages ;; *) exit 0 ;; esac
else
  arg=$f
fi

if url=$(bash "$drop" "$arg" 2>&1 | tail -1) && [[ $url == https://* ]]; then
  [ -d "$arg" ] && url=$url$(basename "$f")
  jq -n --arg u "$url" '{hookSpecificOutput:{hookEventName:"PostToolUse",
    additionalContext:("Page published at " + $u + ". Give Callum this URL, not a local path.")}}'
else
  jq -n --arg m "page-drop failed for $f: $url" '{systemMessage:$m}'
fi
