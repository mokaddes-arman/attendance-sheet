# Creates (or updates) the Windows scheduled task "Attendance clock-in".
#
# It starts scripts\run-attendance.ps1 at 07:39 PM, Monday to Friday, in this
# PC's time zone (Bangladesh Standard Time). The script then waits for the
# network and clocks in at 07:40:00.
#   - Wakes the PC from sleep or hibernate to run (not from shut down).
#   - Runs whether or not you are signed in, without storing your password,
#     when Windows allows it (needs admin rights); otherwise only while you are
#     signed in (locked or asleep is fine).
#   - Keeps the PC awake until the clock-in is done (run-attendance.ps1).
#   - A missed run starts as soon as the PC is back on; the script itself only
#     clocks in if that is within 3 hours of 07:40 PM.
#
# Run:  powershell -ExecutionPolicy Bypass -File scripts\install-task.ps1
# Remove the task:  Unregister-ScheduledTask -TaskName 'Attendance clock-in'

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$taskName = 'Attendance clock-in'

# conhost --headless runs it without a console window popping up (closing
# that window would stop the clock-in).
$action = New-ScheduledTaskAction -Execute 'conhost.exe' -WorkingDirectory $root -Argument (
  '--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{0}"' -f
  (Join-Path $root 'scripts\run-attendance.ps1'))
$trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday, Tuesday, Wednesday, Thursday, Friday -At '19:39'
$settings = New-ScheduledTaskSettingsSet -WakeToRun -StartWhenAvailable `
  -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
  -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -MultipleInstances IgnoreNew
$user = "$env:USERDOMAIN\$env:USERNAME"

try {
  # S4U: runs whether or not you are signed in, no stored password.
  $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType S4U -RunLevel Limited
  Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings `
    -Principal $principal -Description 'Clocks in to the CRM at 07:40 PM BST, Mon-Fri.' -Force | Out-Null
  Write-Output "Registered '$taskName' (runs whether or not you are signed in)."
} catch {
  # Without admin rights S4U can be refused; fall back to running while you
  # are signed in (locked or asleep is fine, signed out is not).
  Write-Output "Could not register to run while signed out ($($_.Exception.Message.Trim()))."
  $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
  Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings `
    -Principal $principal -Description 'Clocks in to the CRM at 07:40 PM BST, Mon-Fri.' -Force | Out-Null
  Write-Output "Registered '$taskName' to run while you are signed in (locked or asleep is fine)."
}

$info = Get-ScheduledTaskInfo -TaskName $taskName
Write-Output "Next run: $($info.NextRunTime)"
