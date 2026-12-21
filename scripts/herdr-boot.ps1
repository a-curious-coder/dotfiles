# Start herdr at boot, before anyone signs in (S4U, like hookd), so a reboot brings it back unattended.
# herdr registers its own "herdr-server" task at log on; this keeps herdr's action (its versioned path)
# and swaps only the trigger, principal and settings. -Check exits 1 if that was reverted (herdr update).
param([switch]$Check)
$ErrorActionPreference = 'Stop'
$t = Get-ScheduledTask -TaskName 'herdr-server' -ErrorAction SilentlyContinue
if (-not $t) { 'herdr-boot: no herdr-server task (herdr not installed); skipping'; exit 0 }
$boot = $t.Principal.LogonType -eq 'S4U' -and @($t.Triggers | Where-Object { $_.CimClass.CimClassName -eq 'MSFT_TaskBootTrigger' }).Count -eq 1
if ($Check) {
  if ($boot) { exit 0 }
  'rot: herdr-server starts at log on again (herdr update?); run scripts/herdr-boot.ps1'
  exit 1
}
$me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$p = New-ScheduledTaskPrincipal -UserId $me -LogonType S4U
# Priority 4: the default 7 runs agent tooling about 30x slower (see hookd-setup.sh).
$s = New-ScheduledTaskSettingsSet -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit 0 -AllowStartIfOnBatteries -Priority 4
Set-ScheduledTask -TaskName 'herdr-server' -Trigger (New-ScheduledTaskTrigger -AtStartup) -Principal $p -Settings $s | Out-Null
'herdr-server now starts at boot'
