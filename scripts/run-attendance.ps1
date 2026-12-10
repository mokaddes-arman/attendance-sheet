# Run by the "Attendance clock-in" scheduled task (see install-task.ps1).
#
# Keeps the PC awake while the script runs: after a wake from a timer with
# nobody at the PC, Windows goes back to sleep after about 2 minutes, which
# could cut off the clock-in. Appends the script's timestamped step log to
# logs\attendance.log.

$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
New-Item -ItemType Directory -Force (Join-Path $root 'logs') | Out-Null

Add-Type -Namespace Win32 -Name Power -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);
'@
$ES_CONTINUOUS = [uint32]'0x80000000'
$ES_SYSTEM_REQUIRED = [uint32]'0x00000001'
[Win32.Power]::SetThreadExecutionState($ES_CONTINUOUS -bor $ES_SYSTEM_REQUIRED) | Out-Null

try {
  $env:CLOCK_IN_AT = '19:40'
  $env:CLOCK_IN_DEADLINE = '19:45'
  $node = Join-Path $env:ProgramFiles 'nodejs\node.exe'
  # cmd does the redirection so the log stays plain UTF-8.
  cmd /c "echo.>> logs\attendance.log & `"$node`" src\attendance.js --scheduled >> logs\attendance.log 2>&1"
  $code = $LASTEXITCODE
} finally {
  [Win32.Power]::SetThreadExecutionState($ES_CONTINUOUS) | Out-Null
}
exit $code
