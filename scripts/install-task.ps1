# Creates (or updates) two Windows scheduled tasks. No admin rights needed.
#
# "Attendance clock-in": Mon-Fri at 07:39 PM (this PC is on Bangladesh time)
#   runs scripts\run-attendance.ps1, which waits for the network, clocks in at
#   07:40:00, then puts the PC to sleep if nobody is using it.
#   - Wakes the PC from sleep or hibernate to run.
#   - Runs in your signed-in session (locked is fine). From shut down, the
#     BIOS "RTC Alarm Power On" switches the PC on at 07:30 PM and Autologon
#     signs you in; see SETUP.md.
#   - A missed run starts as soon as you are signed in again; the script
#     itself only clocks in within 3 hours of 07:40 PM.
#
# "Attendance lock after auto sign-in": at sign-in, runs
#   scripts\lock-after-autologon.ps1, which locks the screen if Windows just
#   signed you in automatically for the evening clock-in. On a Saturday or
#   Sunday it also shuts the PC down again (the BIOS alarm fires every day).
#
# Run:     powershell -ExecutionPolicy Bypass -File scripts\install-task.ps1
# Remove:  Unregister-ScheduledTask -TaskName 'Attendance clock-in'
#          Unregister-ScheduledTask -TaskName 'Attendance lock after auto sign-in'

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$user = "$env:USERDOMAIN\$env:USERNAME"
# Interactive: runs in your session, so run-attendance.ps1 can tell whether
# you are using the PC before it sleeps it.
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited

# conhost --headless runs PowerShell without a console window popping up
# (closing that window would stop the clock-in).
function New-HiddenPsAction([string]$script) {
  New-ScheduledTaskAction -Execute 'conhost.exe' -WorkingDirectory $root -Argument (
    '--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{0}"' -f (Join-Path $root $script))
}

$taskName = 'Attendance clock-in'
Register-ScheduledTask -TaskName $taskName -Force `
  -Description 'Clocks in to the CRM at 07:40 PM BST, Mon-Fri, then sleeps the PC if idle.' `
  -Action (New-HiddenPsAction 'scripts\run-attendance.ps1') `
  -Trigger (New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday, Tuesday, Wednesday, Thursday, Friday -At '19:39') `
  -Settings (New-ScheduledTaskSettingsSet -WakeToRun -StartWhenAvailable `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -MultipleInstances IgnoreNew) `
  -Principal $principal | Out-Null
Write-Output "Registered '$taskName'. Next run: $((Get-ScheduledTaskInfo -TaskName $taskName).NextRunTime)"

$lockTask = 'Attendance lock after auto sign-in'
Register-ScheduledTask -TaskName $lockTask -Force `
  -Description 'Locks the screen right after an automatic sign-in for the evening clock-in.' `
  -Action (New-HiddenPsAction 'scripts\lock-after-autologon.ps1') `
  -Trigger (New-ScheduledTaskTrigger -AtLogOn -User $user) `
  -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 5)) `
  -Principal $principal | Out-Null
Write-Output "Registered '$lockTask'."
