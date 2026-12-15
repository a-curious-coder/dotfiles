# Surfaces current Claude usage (5h / 7d windows) at session start.
# Reads usage from the mac via `ssh work "~/.cargo/bin/clauth status --json"`.
# Must never block session start: short SSH timeout, fails silently on any error.

$inputText = [Console]::In.ReadToEnd()
try {
    $payload = if ([string]::IsNullOrWhiteSpace($inputText)) { $null } else { $inputText | ConvertFrom-Json }
} catch {
    exit 0
}

if ($null -eq $payload) { exit 0 }

try {
    $json = ssh -o ConnectTimeout=3 -o BatchMode=yes work "~/.cargo/bin/clauth status --json" 2>$null
} catch {
    exit 0
}

if ([string]::IsNullOrWhiteSpace($json)) { exit 0 }

try {
    $status = $json | ConvertFrom-Json
} catch {
    exit 0
}

$activeName = $status.active_profile
if ([string]::IsNullOrWhiteSpace($activeName)) { exit 0 }

$profile = $status.profiles | Where-Object { $_.name -eq $activeName } | Select-Object -First 1
if ($null -eq $profile -or $null -eq $profile.windows -or $profile.windows.Count -eq 0) { exit 0 }

$parts = @()
foreach ($w in $profile.windows) {
    if ($null -eq $w.label -or $null -eq $w.utilization_pct) { continue }
    $pct = [math]::Round([double]$w.utilization_pct)
    $entry = "$($w.label) window $pct%"
    if ($w.label -eq "7d" -and $w.resets_at) {
        try {
            $resets = [DateTimeOffset]::Parse($w.resets_at).ToString("yyyy-MM-dd")
            $entry += " (resets $resets)"
        } catch {}
    }
    $parts += $entry
}

if ($parts.Count -eq 0) { exit 0 }

$context = "Claude usage ($activeName): " + ($parts -join ", ")

$output = [ordered]@{
    hookSpecificOutput = [ordered]@{
        hookEventName     = "SessionStart"
        additionalContext = $context
    }
}
$output | ConvertTo-Json -Depth 5 -Compress
exit 0
