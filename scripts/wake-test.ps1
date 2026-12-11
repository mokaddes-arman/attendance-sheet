# Checks that the clock-in flow runs when the PC is asleep.
#
#   powershell -ExecutionPolicy Bypass -File scripts\wake-test.ps1
#     Schedules a one-off run of scripts\run-attendance.ps1 (the same thing the
#     daily task runs) 3 minutes ahead, then puts the PC to sleep. Don't touch
#     the PC for at least 4 minutes, or the test can't tell who woke it.
#     From 30 min before CLOCK_IN_AT (.env) until 3 h after it, it runs the
#     whole flow (and clocks in if you are not clocked in yet); at other times
#     it logs "SKIP".
#
#   powershell -ExecutionPolicy Bypass -File scripts\wake-test.ps1 -Check
#     Shows what happened and removes the test task.

param([switch]$Check)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$logDir = Join-Path $root 'logs'
$log = Join-Path $logDir 'wake-test.log'
$taskName = 'Attendance wake test'
New-Item -ItemType Directory -Force $logDir | Out-Null

if ($Check) {
  Write-Output '--- wake-test.log ---'
  if (Test-Path $log) { Get-Content $log -Tail 5 }
  Write-Output '--- last 16 lines of attendance.log ---'
  Get-Content (Join-Path $logDir 'attendance.log') -Tail 16 -ErrorAction SilentlyContinue
  Write-Output '--- last wake from sleep (System event log) ---'
  Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Power-Troubleshooter'; Id = 1 } -MaxEvents 1 |
    ForEach-Object { "$($_.TimeCreated): " + (($_.Message -split "`n" | Select-String 'Wake Source').ToString().Trim()) }
  $info = Get-ScheduledTaskInfo -TaskName $taskName -ErrorAction SilentlyContinue
  if ($info) { Write-Output "Test task last ran: $($info.LastRunTime), result $($info.LastTaskResult)" }
  Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
  return
}

$at = (Get-Date).AddMinutes(3)
$action = New-ScheduledTaskAction -Execute 'conhost.exe' -WorkingDirectory $root -Argument (
  '--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{0}"' -f
  (Join-Path $root 'scripts\run-attendance.ps1'))
$trigger = New-ScheduledTaskTrigger -Once -At $at
$settings = New-ScheduledTaskSettingsSet -WakeToRun -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
  -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings `
  -Principal $principal -Force | Out-Null

"Going to sleep at $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); test run due at $($at.ToString('yyyy-MM-dd HH:mm:ss'))" |
  Out-File -Append -Encoding utf8 $log
Write-Output "Test run due at $($at.ToString('HH:mm:ss')). Sleeping in 10 seconds..."
Start-Sleep -Seconds 10
Add-Type -AssemblyName System.Windows.Forms
[System.Windows.Forms.Application]::SetSuspendState('Suspend', $false, $false) | Out-Null
Write-Output "Awake again at $(Get-Date -Format 'HH:mm:ss')."
