#!/usr/bin/env bash
# Run: bash gauntlet.test.sh
H="$(cd "$(dirname "$0")" && pwd)/gauntlet.sh"
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T"; fail=0
mk() { mkdir -p "$1/.claude" && git -C "$1" init -q && printf '%s\n' "$2" > "$1/.claude/gauntlet"; }
mk "$T/Projects/personal/red" 'echo broken; exit 1'
mk "$T/Projects/personal/green" 'true'
mk "$T/Projects/work/red" 'exit 1'
mkdir -p "$T/Projects/personal/none" && git -C "$T/Projects/personal/none" init -q && touch "$T/Projects/personal/none/x"
mk "$T/Projects/personal/clean" 'exit 1'; git -C "$T/Projects/personal/clean" add -A
git -C "$T/Projects/personal/clean" -c user.name=t -c user.email=t@t commit -qm init
run() { jq -n --arg d "$1" --argjson a "${2:-false}" '{cwd:$d,stop_hook_active:$a}' | bash "$H"; }
t() { [ "$2" = "$3" ] || { echo "FAIL $1: got [$2] want [$3]"; fail=1; }; }
t "red blocks" "$(run "$T/Projects/personal/red" | jq -r .decision)" block
t "red shows output" "$(run "$T/Projects/personal/red" | jq -r .reason | tail -1)" broken
t "red twice warns, no block" "$(run "$T/Projects/personal/red" true | jq -r '.decision // "none", (.systemMessage|startswith("Gauntlet still red"))' | tr -d '\r' | tr '\n' ' ')" "none true "
t "green passes" "$(run "$T/Projects/personal/green")" ""
t "work repo skipped" "$(run "$T/Projects/work/red")" ""
t "no gauntlet file skipped" "$(run "$T/Projects/personal/none")" ""
t "clean tree skipped" "$(run "$T/Projects/personal/clean")" ""
t "not a repo skipped" "$(run "$T")" ""
# Green is remembered: count real runs with a counter outside the repo.
C="$T/Projects/personal/cache"; mk "$C" "echo run >>'$T/count'"
echo a >"$C/f"; git -C "$C" add -A; git -C "$C" -c user.name=t -c user.email=t@t commit -qm init
runs() { run "$C" >/dev/null; wc -l <"$T/count" | tr -d ' '; }
echo b >"$C/f"
t "dirty tree runs" "$(runs)" 1
t "same tree again: cached" "$(runs)" 1
echo c >"$C/f"
t "same file edited again (same status line): runs" "$(runs)" 2
t "then cached again" "$(runs)" 2
echo n >"$C/new file"
t "new untracked file: runs" "$(runs)" 3
echo m >"$C/new file"
t "untracked file edited again: runs" "$(runs)" 4
git -C "$C" mv f g; runs >/dev/null
echo r >"$C/g"
t "renamed file edited again: runs" "$(runs)" 6
t "then cached again" "$(runs)" 6
mk "$T/Projects/personal/flaky" "echo run >>'$T/fcount'; exit 1"
run "$T/Projects/personal/flaky" >/dev/null; run "$T/Projects/personal/flaky" >/dev/null
t "red is never cached" "$(wc -l <"$T/fcount" | tr -d ' ')" 2
# Windows: git prints C:/... On Windows the real cygpath runs in every case above; elsewhere fake both.
if ! command -v cygpath >/dev/null; then
  mkdir -p "$T/bin"
  # shellcheck disable=SC2016 # the fake script's text, expanded when it runs
  printf '#!/bin/sh\necho "${2#C:}"\n' > "$T/bin/cygpath"; chmod +x "$T/bin/cygpath"
  # shellcheck disable=SC2329 # exported, so the hook's own bash calls it
  git() { if [ "$3" = rev-parse ]; then echo "C:$(command git "$@")"; else command git "$@"; fi; }; export -f git
  t "windows path blocks" "$(PATH="$T/bin:$PATH" run "$T/Projects/personal/red" | jq -r .decision)" block
  unset -f git
fi
[ $fail = 0 ] && echo "all passed"; exit $fail
