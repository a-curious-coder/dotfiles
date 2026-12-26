#!/usr/bin/env bash
# Run: bash vault-private-guard.test.sh   (Windows-path cases run only where cygpath exists)
G="$(cd "$(dirname "$0")" && pwd)/vault-private-guard.sh"; fail=0
V=$(mktemp -d); trap 'rm -rf "$V"' EXIT; mkdir -p "$V/sub"
printf -- '---\ntags:\n  - private\n---\nsecret\n' > "$V/sub/secret.md"
printf -- '---\ntags:\n  - x\n---\nok\n' > "$V/sub/open.md"
t(){ printf '%s' "$1" | CLAUDE_VAULT="$V" bash "$G" >/dev/null 2>&1; r=$?
  [ "$r" = "$2" ] || { echo "FAIL got $r want $2: $3"; fail=1; }; }
j(){ jq -Rn --arg p "$1" '$p'; }
t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(j "$V/sub/secret.md")}}" 2 "read private"
t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(j "$V/sub/open.md")}}" 0 "read open"
t "{\"tool_name\":\"Grep\",\"tool_input\":{\"pattern\":\"secret\",\"path\":$(j "$V")}}" 2 "grep finds private"
t "{\"tool_name\":\"Grep\",\"tool_input\":{\"pattern\":\"nomatch\",\"path\":$(j "$V")}}" 0 "grep no match"
t "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(j "cat $V/sub/secret.md")}}" 2 "bash cat private"
t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"sub/secret.md\"},\"cwd\":$(j "$V")}" 2 "relative path"
if command -v cygpath >/dev/null 2>&1; then
  W=$(cygpath -w "$V")
  t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(j "$W\\sub\\secret.md")}}" 2 "windows backslash path"
  t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(j "$(cygpath -m "$V")/sub/secret.md")}}" 2 "windows forward-slash path"
  t "{\"tool_name\":\"Grep\",\"tool_input\":{\"pattern\":\"secret\",\"path\":$(j "$W")}}" 2 "windows grep path"
  t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"sub/secret.md\"},\"cwd\":$(j "$W")}" 2 "windows cwd"
  t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(j "$W\sub\secret.md")},\"cwd\":$(j "$(cygpath -w "$HOME")")}" 2 "windows absolute path with a cwd (the Read tool sends both)"
  # settings.json sets CLAUDE_VAULT as C:/x, so run the same checks in that form.
  U=$V; V=$(cygpath -m "$U")
  t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(j "$V/sub/secret.md")}}" 2 "C:/ vault, C:/ path"
  t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(j "$U/sub/secret.md")}}" 2 "C:/ vault, unix path"
  t "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(j "cat $V/sub/secret.md")}}" 2 "C:/ vault, bash cat"
  t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(j "$V/sub/open.md")}}" 0 "C:/ vault, open note"
  V=$U
  # PowerShell ways to write a path. A fake HOME keeps the real one out of the test.
  mkdir -p "$V/home/v"; cp "$V/sub/secret.md" "$V/home/v/a secret.md"; cp "$V/sub/open.md" "$V/home/v/open.md"
  ps(){ jq -nc --arg c "$1" '{tool_name:"PowerShell",tool_input:{command:$c}}' |
    HOME="$V/home" CLAUDE_VAULT="$V/home/v" bash "$G" >/dev/null 2>&1; r=$?
    [ "$r" = "$2" ] || { echo "FAIL got $r want $2: PowerShell $1"; fail=1; }; }
  P=$(cygpath -w "$V/home/v")
  ps "Get-Content '$P\\a secret.md'" 2
  ps "Get-Content \"${P^^}\\A SECRET.MD\"" 2
  ps "[IO.File]::ReadAllText('$P\\a secret.md')" 2
  ps 'Get-Content "$HOME\v\a secret.md"' 2
  ps 'Get-Content "$env:USERPROFILE\v\a secret.md"' 2
  ps "Get-Content '~\\v\\a secret.md'" 2
  ps "Get-Content '$P\\open.md'" 0
  ps 'Get-ChildItem C:\Windows | Select-Object -First 3' 0
fi
if command -v wslpath >/dev/null 2>&1 && [ -d /mnt/c/Windows ]; then
  # WSL: the vault is on /mnt/c and CLAUDE_VAULT may come from the Windows settings as C:/x.
  U=$V; V=$(mktemp -d -p /mnt/c/Users/callu/AppData/Local/Temp); mkdir -p "$V/sub"; cp "$U"/sub/*.md "$V/sub/"
  M=$V; V=$(wslpath -m "$M")
  t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(j "$M/sub/secret.md")}}" 2 "WSL: C:/ vault, /mnt/c path"
  t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(j "${M/\/Users\//\/USERS\/}/sub/secret.md")}}" 2 "WSL: other letter case"
  t "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(j "$M/sub/open.md")}}" 0 "WSL: open note"
  rm -rf "$M"; V=$U
fi
# A timed-out hook does not block, so a long command must finish inside the 10 s limit.
long="$(printf 'word%s ' $(seq 1 1500)) $V/sub/secret.md"
SECONDS=0
t "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(j "$long")}}" 2 "long command, private path last"
[ "$SECONDS" -lt 8 ] || { echo "FAIL long command took ${SECONDS}s"; fail=1; }
[ $fail = 0 ] && echo "all passed"; exit $fail
