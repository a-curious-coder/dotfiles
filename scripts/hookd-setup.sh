#!/usr/bin/env bash
# Install hookd (scripts/hookd.py) as an always-on service and point Claude Code's hooks at it.
# Mac: LaunchAgent com.callum.hookd. Windows (Git Bash): scheduled task "hookd" at startup.
# Settings: the command hooks hookd replaces (gauntlet.sh, page-drop-hook.sh, page-drop-stop.sh) are
# removed; Codex keeps them (codex-sync.sh). Safe to re-run.
set -euo pipefail
DOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PORT=8789
URL=http://127.0.0.1:$PORT
S="$HOME/.claude/settings.json"

case "$(uname -s)" in
  Darwin)
    plist="$HOME/Library/LaunchAgents/com.callum.hookd.plist"
    # launchd starts with a bare PATH; a login zsh gives the gauntlets their tools (mise, brew).
    cat >"$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.callum.hookd</string>
  <key>ProgramArguments</key><array><string>/bin/zsh</string><string>-lc</string>
    <string>exec python3 -I "$DOT/scripts/hookd.py" $PORT</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/hookd.log</string>
</dict></plist>
EOF
    target="gui/$(id -u)/com.callum.hookd"
    launchctl bootout "$target" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$plist"
    ;;
  MINGW* | MSYS* | CYGWIN*)
    ps1=$(mktemp --suffix=.ps1)
    # A login Git Bash gives the gauntlets their tools (npm, python); S4U runs it without a logged-on desktop.
    cat >"$ps1" <<EOF
\$ErrorActionPreference = 'Stop'
\$me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
\$a = New-ScheduledTaskAction -Execute 'C:\Program Files\Git\bin\bash.exe' -Argument '-lc "exec python -I $(cygpath -m "$DOT")/scripts/hookd.py $PORT"'
\$t = New-ScheduledTaskTrigger -AtStartup
\$p = New-ScheduledTaskPrincipal -UserId \$me -LogonType S4U
\$s = New-ScheduledTaskSettingsSet -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit 0 -AllowStartIfOnBatteries -Priority 4  # default 7 runs npm test 30x slower (79 s vs 2.7 s)
Register-ScheduledTask -TaskName 'hookd' -Action \$a -Trigger \$t -Principal \$p -Settings \$s -Force | Out-Null
Stop-ScheduledTask -TaskName 'hookd'
# Stopping the task ends the bash wrapper, not its python child; end that daemon too.
Get-CimInstance Win32_Process | Where-Object { \$_.CommandLine -like '*scripts/hookd.py $PORT*' } | ForEach-Object { Stop-Process -Id \$_.ProcessId -Force }
Start-ScheduledTask -TaskName 'hookd'
EOF
    powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$ps1")"
    rm -f "$ps1"
    ;;
  *) echo "hookd-setup: no service recipe for $(uname -s)" >&2; exit 1 ;;
esac

for _ in $(seq 1 40); do curl -sf -m 1 "$URL/health" >/dev/null && break; sleep 0.25; done
curl -sf -m 1 "$URL/health" >/dev/null || { echo "hookd-setup: hookd did not answer on $URL" >&2; exit 1; }

[ -f "$S" ] || echo '{}' >"$S"
cp "$S" "$S.pre-hookd.bak"
# shellcheck disable=SC2016 # jq program and the warning command are literal text
jq --arg url "$URL" --arg warn "curl -sf -m 1 $URL/health >/dev/null || echo '{\"systemMessage\":\"hookd is down: the gauntlet and page publishing are off. Run scripts/hookd-setup.sh in dotfiles.\"}'" '
  def replaced: (.command // "") | test("gauntlet\\.sh|page-drop-hook\\.sh|page-drop-stop\\.sh");
  def has_url($u): any(.[]?.hooks[]?; .url == $u);
  .hooks |= with_entries(.value |= (map(.hooks |= map(select(replaced | not))) | map(select(.hooks | length > 0))))
  | .hooks.PostToolUse = ((.hooks.PostToolUse // []) | if has_url($url + "/tool") then . else . + [{matcher: "Write|Edit|MultiEdit|NotebookEdit|Bash",
      hooks: [{type: "http", url: ($url + "/tool"), timeout: 5}]}] end)
  | .hooks.Stop = ((.hooks.Stop // []) | if has_url($url + "/stop") then . else . + [{hooks: [{type: "http", url: ($url + "/stop"), timeout: 300}]}] end)
  | .hooks.SessionStart = ((.hooks.SessionStart // []) | if any(.[]?.hooks[]?; .command == $warn) then . else . + [{matcher: "startup|resume",
      hooks: [{type: "command", command: $warn, timeout: 5}]}] end)
' "$S.pre-hookd.bak" >"$S"
echo "hookd running on $URL; settings updated (previous copy: $S.pre-hookd.bak)"
