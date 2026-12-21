#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

fail_count=0

run_check() {
  local label="$1"
  shift

  printf '==> %s\n' "$label"
  if "$@"; then
    printf 'ok: %s\n' "$label"
  else
    printf 'fail: %s\n' "$label" >&2
    fail_count=$((fail_count + 1))
  fi
}

run_check "shellcheck" ./scripts/check-shell.sh
run_check "stow targets" ./scripts/check-stow-targets.sh
run_check "vault guard" ./scripts/test-vault-guard.sh
run_check "gauntlet hook" bash claude/.claude/hooks/gauntlet.test.sh
run_check "page-drop hook" bash claude/.claude/hooks/page-drop-hook.test.sh
run_check "page-drop Stop hook" bash claude/.claude/hooks/page-drop-stop.test.sh
run_check "page-drop" bash scripts/page-drop.test.sh
run_check "pages server" python3 -I scripts/pages-server.test.py
run_check "hookd" python3 -I scripts/hookd.test.py
run_check "setup claims test" bash scripts/check-setup-claims.test.sh
run_check "setup claims" ./scripts/check-setup-claims.sh
case "$(uname -s)" in MINGW* | MSYS* | CYGWIN*)
  run_check "herdr starts at boot" powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w scripts/herdr-boot.ps1)" -Check ;;
esac

if [ "$fail_count" -ne 0 ]; then
  printf 'doctor: %s check(s) failed\n' "$fail_count" >&2
  exit 1
fi

printf 'doctor: all checks passed\n'
