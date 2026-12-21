#!/usr/bin/env bash
# Stop hook (Claude and Codex): upload the repo's pages/ folder when a file in it changed since the last upload.
# Catches pages the Write hook cannot see: Codex edits (apply_patch) and HTML made by shell commands.
# Never blocks: a failed upload only warns.
input=$(cat)
cwd=$(jq -r '.cwd // empty' <<<"$input")
root=$(git -C "${cwd:-.}" rev-parse --show-toplevel 2>/dev/null) || exit 0
[ -d "$root/pages" ] || exit 0
stamp=$(git -C "$root" rev-parse --absolute-git-dir)/page-drop-stamp
shopt -s nullglob globstar
changed=
for f in "$root"/pages/**; do
  [ -f "$f" ] && [ "$f" -nt "$stamp" ] && { changed=1; break; }
done
[ -n "$changed" ] || exit 0
here=$(cd "$(dirname "$(realpath "$0")")" && pwd)
drop=${PAGE_DROP:-$here/../../../bin/.local/bin/page-drop}
if url=$(bash "$drop" "$root/pages" 2>&1 | tail -1) && [[ $url == https://* ]]; then
  touch "$stamp"
  jq -n --arg m "Pages uploaded: $url" '{systemMessage:$m}'
else
  jq -n --arg m "page-drop failed for $root/pages: $url" '{systemMessage:$m}'
fi
