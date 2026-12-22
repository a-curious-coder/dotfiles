#!/usr/bin/env bash
# page-drop with a fake curl on PATH that logs each upload URL. No network.
# shellcheck disable=SC2016 # the fake curl body is written with literal $ on purpose
set -uo pipefail
drop="$(cd "$(dirname "$0")/.." && pwd)/bin/.local/bin/page-drop"
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$T"' EXIT
fails=0
mkdir -p "$T/bin" "$T/home" "$T/loose" "$T/repo/pages/sub"
printf '#!/usr/bin/env bash\nfor a; do last=$a; done\necho "$last" >>"%s/log"\n[ ! -f "%s/down" ]\n' "$T" "$T" >"$T/bin/curl"
chmod +x "$T/bin/curl"
git -C "$T/repo" init -q
touch "$T/loose/s.html" "$T/loose/style.css" "$T/loose/notes.md" "$T/repo/pages/a b.html" "$T/repo/pages/sub/c.svg" "$T/repo/pages/README.md"

# check <name> <arg> <expected printed URL> <expected upload log, sorted, space-joined>
check() {
  : >"$T/log"
  out=$(cd "$T" && HOME=$T/home PATH="$T/bin:$PATH" PAGES_URL=https://p bash "$drop" "$2" 2>&1)
  log=$(sort "$T/log" | tr '\n' ' ')
  if [ "$out" = "$3" ] && [ "$log" = "$4" ]; then echo "ok: $1"; else
    echo "FAIL: $1 (out '$out', log '$log')"; fails=$((fails + 1)); fi
}
device=$(case "$(uname -s)" in Darwin) echo mac ;; *) hostname | cut -d. -f1 | tr '[:upper:]' '[:lower:]' ;; esac)
check "loose file goes with its CSS, not other files" "$T/loose/s.html" "https://p/$device/scratch/s.html" \
  "https://p/$device/scratch/base.css https://p/$device/scratch/s.html https://p/$device/scratch/style.css "
check "pages folder goes whole, nested, encoded, web types only" "$T/repo/pages" "https://p/$device/repo/" \
  "https://p/$device/repo/a%20b.html https://p/$device/repo/base.css https://p/$device/repo/sub/c.svg "
if cmp -s "$T/repo/pages/base.css" "$(dirname "$drop")/../../../pages-theme/base.css"; then echo "ok: house theme copied next to the pages"; else
  echo "FAIL: base.css not copied"; fails=$((fails + 1)); fi
touch "$T/down"
if (cd "$T" && HOME=$T/home PATH="$T/bin:$PATH" PAGES_URL=https://p bash "$drop" "$T/loose/s.html" >/dev/null 2>&1); then
  echo "FAIL: failed upload must exit non-zero"; fails=$((fails + 1)); else echo "ok: failed upload exits non-zero"; fi
[ "$fails" -eq 0 ]
