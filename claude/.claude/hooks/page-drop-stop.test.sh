#!/usr/bin/env bash
# page-drop-stop.sh with a fake page-drop that logs its argument.
set -uo pipefail
hook="$(cd "$(dirname "$0")" && pwd)/page-drop-stop.sh"
T="$(cd "$(mktemp -d)" && pwd -P)"
command -v cygpath >/dev/null && T=$(cygpath -m "$T") # the form native git uses on Windows
trap 'rm -rf "$T"' EXIT
fails=0
printf '#!/usr/bin/env bash\necho "$1" >>"%s/log"\n[ -f "%s/down" ] && { echo "timed out"; exit 1; }\necho https://p/x/\n' "$T" "$T" >"$T/fake"
mkdir -p "$T/repo/pages" "$T/bare" "$T/nopages"
git -C "$T/repo" init -q
git -C "$T/nopages" init -q

# check <name> <cwd> <expected log line or "none"> <expected text in output>
check() {
  : >"$T/log"
  out=$(jq -n --arg c "$T/$2" '{cwd:$c}' | PAGE_DROP=$T/fake bash "$hook" | tr -d '\r')
  logged=$(cat "$T/log")
  if [ "${logged:-none}" = "$3" ] && [[ $out == *"$4"* ]]; then echo "ok: $1"; else
    echo "FAIL: $1 (logged '$logged', out '$out')"; fails=$((fails + 1)); fi
}
check "not a repo: nothing" bare none ""
check "repo without pages/: nothing" nopages none ""
check "empty pages/: nothing" repo none ""
echo x >"$T/repo/pages/a.html"
check "new page uploads the folder" repo "$T/repo/pages" "Pages uploaded: https://p/x/"
check "no change since upload: nothing" repo none ""
sleep 1 # mtime resolution on some file systems is one second
echo y >"$T/repo/pages/a.html"
touch "$T/down"
check "failed upload warns" repo "$T/repo/pages" "page-drop failed"
check "failed upload retries next stop" repo "$T/repo/pages" "page-drop failed"
[ "$fails" -eq 0 ]
