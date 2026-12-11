# Dot-sourced by install-task.ps1 and lock-after-autologon.ps1.
#
# Get-ClockInAt returns CLOCK_IN_AT from .env (24-hour HH:MM, Bangladesh time)
# as a TimeSpan, or 19:40 if .env doesn't set it. Throws on a bad value.

function Get-ClockInAt([string]$root) {
  $value = $null
  $envFile = Join-Path $root '.env'
  if (Test-Path $envFile) {
    foreach ($line in Get-Content $envFile) {
      if ($line -match '^\s*CLOCK_IN_AT\s*=\s*(.*)$') { $value = $Matches[1] }
    }
  }
  if ($value) { $value = ($value -replace '\s+#.*$', '').Trim().Trim('"', "'") }
  if (-not $value) { $value = '19:40' }
  if ($value -notmatch '^(\d{1,2}):(\d{2})$' -or [int]$Matches[1] -gt 23 -or [int]$Matches[2] -gt 59) {
    throw "Bad CLOCK_IN_AT `"$value`" in .env: use 24-hour HH:MM, e.g. 20:30."
  }
  New-TimeSpan -Hours ([int]$Matches[1]) -Minutes ([int]$Matches[2])
}
