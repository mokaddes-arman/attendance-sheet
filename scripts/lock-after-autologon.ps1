# Run at sign-in by the "Attendance lock after auto sign-in" task (see
# install-task.ps1). When Windows signed you in automatically after the BIOS
# switched the PC on for the evening clock-in, lock the screen straight away
# so the PC isn't left open at your desk. The clock-in task still runs while
# the PC is locked.
#
# Locks only when all of these hold, so a normal sign-in is never locked:
#   - automatic sign-in is on (AutoAdminLogon = 1, set by Autologon)
#   - Windows started less than 10 minutes ago
#   - it is between 07:15 PM and 08:00 PM

$winlogon = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
$bootedAt = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
$now = Get-Date
$inWindow = $now.TimeOfDay -ge [TimeSpan]'19:15' -and $now.TimeOfDay -le [TimeSpan]'20:00'

if ($winlogon.AutoAdminLogon -eq '1' -and ($now - $bootedAt).TotalMinutes -lt 10 -and $inWindow) {
  $logFile = Join-Path (Split-Path -Parent $PSScriptRoot) 'logs\attendance.log'
  [IO.File]::AppendAllText($logFile,
    ("`r`n[{0} BST] Auto sign-in after boot at {1:HH:mm:ss}, locking the screen`r`n" -f
      $now.ToString('yyyy-MM-dd HH:mm:ss.fff'), $bootedAt))
  rundll32.exe user32.dll, LockWorkStation
}
