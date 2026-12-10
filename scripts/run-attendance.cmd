@echo off
rem Run by the "Attendance clock-in" scheduled task (see install-task.ps1).
rem Appends the script's timestamped step log to logs\attendance.log.
cd /d "%~dp0.."
if not exist logs mkdir logs
set CLOCK_IN_AT=19:40
set CLOCK_IN_DEADLINE=19:45
echo.>> logs\attendance.log
"%ProgramFiles%\nodejs\node.exe" src\attendance.js --scheduled >> logs\attendance.log 2>&1
exit /b %ERRORLEVEL%
