# Run by the "Attendance clock-in" scheduled task (see install-task.ps1).
#
#   1. Keeps the PC awake while the script runs: after a wake from a timer
#      with nobody at the PC, Windows goes back to sleep after about 2 minutes,
#      which could cut off the clock-in.
#   2. Runs src\attendance.js --scheduled and appends its timestamped step log
#      to logs\attendance.log.
#   3. Puts the PC to sleep afterwards, but only if nobody has used the mouse
#      or keyboard for IDLE_MINUTES, so it never sleeps while you are working.
#
# -NoSleep skips step 3 (for testing).

param([switch]$NoSleep)

$IDLE_MINUTES = 5

$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
New-Item -ItemType Directory -Force (Join-Path $root 'logs') | Out-Null
$logFile = Join-Path $root 'logs\attendance.log'

function Write-Log([string]$msg) {
  $line = "[{0} BST] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'), $msg
  [IO.File]::AppendAllText($logFile, $line + "`r`n")
}

Add-Type -Namespace Win32 -Name Power -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);

[StructLayout(LayoutKind.Sequential)]
public struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
[DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO info);

// Milliseconds since the last mouse or keyboard input in this session.
public static uint IdleMs() {
  var info = new LASTINPUTINFO();
  info.cbSize = (uint)Marshal.SizeOf(info);
  GetLastInputInfo(ref info);
  return unchecked((uint)Environment.TickCount - info.dwTime);
}
'@
$ES_CONTINUOUS = [uint32]'0x80000000'
$ES_SYSTEM_REQUIRED = [uint32]'0x00000001'
[Win32.Power]::SetThreadExecutionState($ES_CONTINUOUS -bor $ES_SYSTEM_REQUIRED) | Out-Null

try {
  # node.exe from PATH (nvm-windows, Scoop, ...), else the default install folder.
  $node = (Get-Command node.exe -ErrorAction SilentlyContinue).Source
  if (-not $node) { $node = Join-Path $env:ProgramFiles 'nodejs\node.exe' }
  # cmd does the redirection so the log stays plain UTF-8.
  cmd /c "echo.>> logs\attendance.log & `"$node`" src\attendance.js --scheduled >> logs\attendance.log 2>&1"
  $code = $LASTEXITCODE
} finally {
  [Win32.Power]::SetThreadExecutionState($ES_CONTINUOUS) | Out-Null
}

$idleMin = [math]::Floor([Win32.Power]::IdleMs() / 60000)
if ($NoSleep) {
  Write-Log "Sleep: skipped (-NoSleep), PC idle for $idleMin min"
} elseif ($idleMin -lt $IDLE_MINUTES) {
  Write-Log "Sleep: not sleeping, the PC was used $idleMin min ago"
} else {
  Write-Log "Sleep: PC idle for $idleMin min, going to sleep"
  Add-Type -AssemblyName System.Windows.Forms
  [System.Windows.Forms.Application]::SetSuspendState('Suspend', $false, $false) | Out-Null
}
exit $code
