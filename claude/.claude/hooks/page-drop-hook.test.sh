#!/usr/bin/env bash
# page-drop-hook.sh with a fake page-drop that logs its argument and prints a URL.
set -uo pipefail
hook="$(cd "$(dirname "$0")" && pwd)/page-drop-hook.sh"
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$T"' EXIT
fails=0
printf '#!/usr/bin/env bash\necho "$1" >>"%s/log"\n[ -f "%s/down" ] && { echo "ssh: timed out"; exit 1; }\necho https://pages.test/x/\n' "$T" "$T" >"$T/fake"
mkdir -p "$T/repo/pages" "$T/repo/src" "$T/loose"
git -C "$T/repo" init -q
for f in repo/pages/a.html repo/src/index.html loose/s.html loose/n.md; do echo x >"$T/$f"; done

# check <name> <file> <expected log line or "none"> <expected text in output>
check() {
  : >"$T/log"
  out=$(jq -n --arg f "$T/$2" '{tool_input:{file_path:$f}}' | PAGE_DROP=$T/fake bash "$hook" | tr -d '\r')
  logged=$(cat "$T/log")
  if [ "${logged:-none}" = "$3" ] && [[ $out == *"$4"* ]]; then echo "ok: $1"; else
    echo "FAIL: $1 (logged '$logged', out '$out')"; fails=$((fails + 1)); fi
}
check "pages file drops its pages folder" repo/pages/a.html "$T/repo/pages" "https://pages.test/x/a.html"
check "app source HTML stays local" repo/src/index.html none ""
check "loose sketch drops the file" loose/s.html "$T/loose/s.html" "https://pages.test/x/"
check "non-HTML ignored" loose/n.md none ""
check "missing file ignored" loose/gone.html none ""
touch "$T/down"
check "failed drop warns, does not block" loose/s.html "$T/loose/s.html" '"systemMessage"'
[ "$fails" -eq 0 ]
