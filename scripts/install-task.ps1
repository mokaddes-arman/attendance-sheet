# Creates (or updates) two Windows scheduled tasks. No admin rights needed.
#
# The clock-in time is CLOCK_IN_AT in .env (19:40 if not set; this PC is on
# Bangladesh time). After changing it, run this script again.
#
# "Attendance clock-in": Mon-Fri 1 minute before CLOCK_IN_AT, runs
#   scripts\run-attendance.ps1, which waits for the network, clocks in at
#   CLOCK_IN_AT, then puts the PC to sleep if nobody is using it.
#   - Wakes the PC from sleep or hibernate to run.
#   - Runs in your signed-in session (locked is fine). From shut down, the
#     BIOS "RTC Alarm Power On" switches the PC on 10 min before and Autologon
#     signs you in; see SETUP.md.
#   - A missed run starts as soon as you are signed in again; the script
#     itself only clocks in within 3 hours of CLOCK_IN_AT.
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
. (Join-Path $PSScriptRoot 'clock-in-time.ps1')
$clockInAt = Get-ClockInAt $root
$startAt = $clockInAt - (New-TimeSpan -Minutes 1)
if ($startAt -lt [TimeSpan]::Zero) { throw 'CLOCK_IN_AT must be 00:01 or later.' }
$clockInText = '{0:hh\:mm}' -f $clockInAt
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
  -Description "Clocks in to the CRM at $clockInText BST (CLOCK_IN_AT in .env), Mon-Fri, then sleeps the PC if idle." `
  -Action (New-HiddenPsAction 'scripts\run-attendance.ps1') `
  -Trigger (New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday, Tuesday, Wednesday, Thursday, Friday -At ([datetime]::Today + $startAt)) `
  -Settings (New-ScheduledTaskSettingsSet -WakeToRun -StartWhenAvailable `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -MultipleInstances IgnoreNew) `
  -Principal $principal | Out-Null
Write-Output "Registered '$taskName': clock-in at $clockInText. Next run: $((Get-ScheduledTaskInfo -TaskName $taskName).NextRunTime)"

$lockTask = 'Attendance lock after auto sign-in'
Register-ScheduledTask -TaskName $lockTask -Force `
  -Description 'Locks the screen right after an automatic sign-in for the evening clock-in.' `
  -Action (New-HiddenPsAction 'scripts\lock-after-autologon.ps1') `
  -Trigger (New-ScheduledTaskTrigger -AtLogOn -User $user) `
  -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 5)) `
  -Principal $principal | Out-Null
Write-Output "Registered '$lockTask'."
