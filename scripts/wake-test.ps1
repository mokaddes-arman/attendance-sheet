# Checks that a scheduled task can wake this PC from sleep.
#
#   powershell -ExecutionPolicy Bypass -File scripts\wake-test.ps1
#     Schedules a test task 3 minutes ahead and puts the PC to sleep.
#     Don't touch the PC until at least 3 minutes later.
#
#   powershell -ExecutionPolicy Bypass -File scripts\wake-test.ps1 -Check
#     Shows the result and removes the test task.

param([switch]$Check)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$logDir = Join-Path $root 'logs'
$log = Join-Path $logDir 'wake-test.log'
$taskName = 'Attendance wake test'
New-Item -ItemType Directory -Force $logDir | Out-Null

if ($Check) {
  if (Test-Path $log) { Get-Content $log } else { Write-Output 'No wake-test log yet.' }
  Write-Output '--- Last wake source (powercfg /lastwake) ---'
  powercfg /lastwake
  Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
  return
}

$at = (Get-Date).AddMinutes(3)
$action = New-ScheduledTaskAction -Execute 'cmd.exe' `
  -Argument "/c echo Task ran at %date% %time% >> `"$log`""
$trigger = New-ScheduledTaskTrigger -Once -At $at
$settings = New-ScheduledTaskSettingsSet -WakeToRun -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings `
  -Principal $principal -Force | Out-Null

"Going to sleep at $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); test task due at $($at.ToString('yyyy-MM-dd HH:mm:ss'))" |
  Out-File -Append -Encoding utf8 $log
Write-Output "Test task due at $($at.ToString('HH:mm:ss')). Sleeping in 10 seconds..."
Start-Sleep -Seconds 10
Add-Type -AssemblyName System.Windows.Forms
[System.Windows.Forms.Application]::SetSuspendState('Suspend', $false, $false) | Out-Null
