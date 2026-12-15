#!/usr/bin/env bash
# Run: bash prefer-rg-fd.test.sh
H="$(dirname "$0")/prefer-rg-fd.sh"; fail=0
t(){ printf '{"tool_input":{"command":%s}}' "$(printf '%s' "$1" | jq -Rs .)" | bash "$H" 2>/dev/null; r=$?
  [ "$r" = "$2" ] || { echo "FAIL got $r want $2: $1"; fail=1; }; }
t 'grep foo x' 2; t 'ls | grep foo' 2; t 'find . -name x' 2; t 'cd a && find .' 2; t 'echo $(grep a b)' 2; t 'xargs grep x' 2
t 'rg foo' 0; t 'git grep foo' 0; t 'fd x' 0; t 'echo "find me"' 0; t 'rg --find-thing' 0; t 'ls ./grepper' 0; t 'brew install findutils' 0
[ $fail = 0 ] && echo "all passed"; exit $fail
