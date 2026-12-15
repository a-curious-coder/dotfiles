# Stop hook: cleans Claude's final reply and hands it to the resident reader
# (speech-reader.ps1), which speaks it, highlights words and handles hotkeys.
# Disable: create ~/.claude/hooks/speak.off   Enable: delete it.
# Settings: ~/.claude/hooks/speak.config.json  {"rate":2,"maxChars":1800,"voice":"","window":true}

$dir = Join-Path $env:USERPROFILE ".claude\hooks"
$textFile = Join-Path $dir ".speak.txt"
$cmdFile = Join-Path $dir ".speak.cmd"

if (Test-Path (Join-Path $dir "speak.off")) { exit 0 }

$inputText = [Console]::In.ReadToEnd()
try { $payload = $inputText | ConvertFrom-Json } catch { exit 0 }
if ($payload.stop_hook_active) { exit 0 }

$msg = $payload.last_assistant_message
if ([string]::IsNullOrWhiteSpace($msg) -and $payload.transcript_path -and (Test-Path $payload.transcript_path)) {
    # Fallback: last assistant text block in the transcript
    foreach ($line in (Get-Content $payload.transcript_path -Tail 60 | Sort-Object { $true } -Descending)) {
        try {
            $o = $line | ConvertFrom-Json
            if ($o.type -eq "assistant") {
                $t = ($o.message.content | Where-Object { $_.type -eq "text" } | ForEach-Object { $_.text }) -join "`n"
                if ($t) { $msg = $t; break }
            }
        } catch {}
    }
}
if ([string]::IsNullOrWhiteSpace($msg)) { exit 0 }

$max = 1800
$cfgPath = Join-Path $dir "speak.config.json"
if (Test-Path $cfgPath) { try { $c = Get-Content $cfgPath -Raw | ConvertFrom-Json; if ($c.maxChars) { $max = [int]$c.maxChars } } catch {} }

# Clean markdown so it sounds natural
$t = $msg
$t = [regex]::Replace($t, '(?s)```.*?```', ' (code block skipped). ')
$t = [regex]::Replace($t, '`([^`]*)`', '$1')
$t = [regex]::Replace($t, '\[([^\]]+)\]\([^)]*\)', '$1')
$t = [regex]::Replace($t, 'https?://\S+', ' link ')
$t = [regex]::Replace($t, '(?m)^\s*\|.*\|\s*$', '')
$t = [regex]::Replace($t, '(?m)^\s*[-*]{3,}\s*$', '')
$t = [regex]::Replace($t, '(?m)^\s{0,3}#{1,6}\s*(.*)$', '$1.')
$t = [regex]::Replace($t, '(?m)^\s*[-*+]\s+', '')
$t = [regex]::Replace($t, '(?m)^\s*\d+\.\s+', '')
$t = [regex]::Replace($t, '[*_>~]+', '')
$t = [regex]::Replace($t, '\b[A-Za-z]:\\[^\s]+', ' a file path ')
$t = [regex]::Replace($t, '\s*\n\s*', '. ')
$t = [regex]::Replace($t, '\.\s*\.', '.')
$t = [regex]::Replace($t, '\s{2,}', ' ').Trim()
if ($t.Length -gt $max) {
    $cut = $t.Substring(0, $max)
    $i = $cut.LastIndexOf('. ')
    if ($i -gt 200) { $cut = $cut.Substring(0, $i + 1) }
    $t = $cut + " The rest is in the terminal."
}
if ([string]::IsNullOrWhiteSpace($t)) { exit 0 }

[IO.File]::WriteAllText($textFile, $t, (New-Object Text.UTF8Encoding($true)))
Set-Content $cmdFile "new"

# Start the resident reader if it isn't already running
$m = $null
if ([Threading.Mutex]::TryOpenExisting("Local\ClaudeSpeechReader", [ref]$m)) { $m.Dispose() }
else {
    Start-Process powershell -WindowStyle Hidden -ArgumentList @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$dir\speech-reader.ps1`"")
}
exit 0
