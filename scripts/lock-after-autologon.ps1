# Run at sign-in by the "Attendance lock after auto sign-in" task (see
# install-task.ps1). Handles the sign-in that follows the BIOS alarm switching
# the PC on about 10 minutes before CLOCK_IN_AT (.env, 19:40 if not set):
#   - Mon-Fri: lock the screen straight away, so the PC isn't left open at
#     your desk. The clock-in task still runs while the PC is locked.
#   - Sat-Sun: the BIOS alarm can't skip weekends, so lock and shut the PC
#     down again after 2 minutes (cancel with: shutdown /a).
#
# Acts only when all of these hold, so a normal sign-in is left alone:
#   - automatic sign-in is on (AutoAdminLogon = 1, set by Autologon)
#   - Windows started less than 10 minutes ago
#   - it is between 25 minutes before and 20 minutes after CLOCK_IN_AT
#
# For testing: -DryRun logs what it would do without doing it; -Now,
# -BootedAt and -AssumeAutoLogon fake the conditions.

param([switch]$DryRun, [datetime]$Now = (Get-Date), [datetime]$BootedAt, [switch]$AssumeAutoLogon)

if (-not $PSBoundParameters.ContainsKey('BootedAt')) {
  $BootedAt = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
}
$autoLogon = $AssumeAutoLogon -or (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon').AutoAdminLogon -eq '1'
$justBooted = ($Now - $BootedAt).TotalMinutes -lt 10
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'clock-in-time.ps1')
$clockInAt = Get-ClockInAt $root
$windowFrom = $clockInAt - (New-TimeSpan -Minutes 25)
$windowTo = $clockInAt + (New-TimeSpan -Minutes 20)
$inWindow = $Now.TimeOfDay -ge $windowFrom -and $Now.TimeOfDay -le $windowTo
$windowText = '{0:hh\:mm}-{1:hh\:mm}' -f $windowFrom, $windowTo
$weekend = $Now.DayOfWeek -in 'Saturday', 'Sunday'

$logFile = Join-Path $root 'logs\attendance.log'
function Write-Log([string]$msg) {
  $prefix = if ($DryRun) { 'DRY RUN: ' } else { '' }
  $line = "[{0} BST] {1}{2}" -f $Now.ToString('yyyy-MM-dd HH:mm:ss.fff'), $prefix, $msg
  New-Item -ItemType Directory -Force (Split-Path $logFile) | Out-Null
  [IO.File]::AppendAllText($logFile, "`r`n" + $line + "`r`n")
  Write-Output $line
}

if (-not ($autoLogon -and $justBooted -and $inWindow)) {
  if ($DryRun) {
    Write-Log ("Sign-in left alone (auto sign-in: $autoLogon, booted {0:N0} min ago, ${windowText}: $inWindow)" -f
      ($Now - $BootedAt).TotalMinutes)
  }
  return
}

if ($weekend) {
  Write-Log ("Auto sign-in after boot at {0:HH:mm:ss} on a {1}: locking, shutting down in 2 min (no clock-in at weekends)" -f
    $BootedAt, $Now.DayOfWeek)
  if (-not $DryRun) {
    rundll32.exe user32.dll, LockWorkStation
    shutdown.exe /s /t 120 /c 'Weekend: no clock-in today. Shutting down in 2 minutes. To cancel: shutdown /a'
  }
} else {
  Write-Log ("Auto sign-in after boot at {0:HH:mm:ss}, locking the screen" -f $BootedAt)
  if (-not $DryRun) { rundll32.exe user32.dll, LockWorkStation }
}
