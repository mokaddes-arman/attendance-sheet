#!/usr/bin/env bash
# Installs the Linux clock-in as systemd units. Run it as yourself (not with
# sudo); it asks for your password when it writes to /etc/systemd/system.
#
# The clock-in time is CLOCK_IN_AT in .env (Bangladesh time, 19:40 if not
# set). After changing it, run this script again.
#
#   attendance.timer      Mon-Fri 1 minute before CLOCK_IN_AT, Bangladesh
#                         time, whatever time zone the PC uses. Wakes the PC
#                         from suspend, and starts a missed run at the next
#                         boot.
#   attendance.service    Runs src/attendance.js --scheduled as you: it waits
#                         for the network, clocks in at CLOCK_IN_AT, then (unless
#                         --no-suspend) suspends the PC if nobody is using it.
#   attendance-weekend-off.service   Only with --weekend-off: powers the PC
#                         off again when the BIOS alarm switches it on at a
#                         weekend (see scripts/linux/weekend-off.sh).
#
# Output goes to logs/attendance.log.
#
# Usage:      scripts/linux/install.sh [--no-suspend] [--weekend-off]
# Uninstall:  scripts/linux/install.sh --uninstall
#
# Run it again after changing CLOCK_IN_AT, moving the folder or changing the
# Node.js version, so the units match.

set -euo pipefail

suspend=1
weekend_off=0
for arg in "$@"; do
  case "$arg" in
    --no-suspend) suspend=0 ;;
    --weekend-off) weekend_off=1 ;;
    --uninstall)
      sudo systemctl disable --now attendance.timer attendance-weekend-off.service 2>/dev/null || true
      sudo rm -f /etc/systemd/system/attendance.timer /etc/systemd/system/attendance.service \
        /etc/systemd/system/attendance-weekend-off.service
      sudo systemctl daemon-reload
      echo "Removed the attendance units."
      exit 0
      ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

if [ "$(id -u)" -eq 0 ]; then
  echo "Run this as your normal user, not with sudo or as root." >&2
  exit 1
fi

root=$(cd "$(dirname "$0")/../.." && pwd)
case "$root" in
  *[[:space:]]*) echo "The folder path has a space in it ($root); systemd can't log there. Move the folder." >&2; exit 1 ;;
esac
user=$(id -un)
node=$(command -v node) || { echo "Node.js not found. Install Node.js 20 or newer first." >&2; exit 1; }
inhibit=$(command -v systemd-inhibit) || { echo "systemd-inhibit not found: this needs systemd." >&2; exit 1; }

[ -f "$root/.env" ] || { echo "No .env file: copy .env.example to .env and fill it in first." >&2; exit 1; }
[ -d "$root/node_modules" ] || { echo "No node_modules: run 'npm ci' first." >&2; exit 1; }

source "$root/scripts/linux/clock-in-time.sh"
clock_in=$(clock_in_minutes "$root/.env")
[ "$clock_in" -ge 1 ] || { echo "CLOCK_IN_AT must be 00:01 or later." >&2; exit 1; }
clock_in_at=$(hhmm "$clock_in")
start_at=$(hhmm $((clock_in - 1))) # the timer fires 1 minute early

# Create the log as you, so it isn't owned by root.
mkdir -p "$root/logs"
touch "$root/logs/attendance.log"
chmod +x "$root"/scripts/linux/*.sh

log="$root/logs/attendance.log"

suspend_line=
if [ "$suspend" -eq 1 ]; then
  # "+" runs it as root, which systemctl suspend needs.
  suspend_line="ExecStopPost=+$root/scripts/linux/suspend-if-idle.sh"
fi

sudo tee /etc/systemd/system/attendance.service >/dev/null <<EOF
[Unit]
Description=Clock in to the CRM (attendance-sheet)
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
User=$user
WorkingDirectory=$root
# A blank line in the log between runs.
ExecStartPre=/bin/echo
# Stops the desktop from suspending the PC while the clock-in runs.
ExecStart="$inhibit" --what=idle --who=attendance-sheet "--why=Clocking in" "$node" src/attendance.js --scheduled
$suspend_line
StandardOutput=append:$log
StandardError=append:$log
TimeoutStartSec=30min
EOF

sudo tee /etc/systemd/system/attendance.timer >/dev/null <<EOF
[Unit]
Description=Clock in Mon-Fri at $clock_in_at Bangladesh time (CLOCK_IN_AT in .env)

[Timer]
OnCalendar=Mon..Fri *-*-* $start_at:00 Asia/Dhaka
Persistent=true
WakeSystem=true

[Install]
WantedBy=timers.target
EOF

if [ "$weekend_off" -eq 1 ]; then
  sudo tee /etc/systemd/system/attendance-weekend-off.service >/dev/null <<EOF
[Unit]
Description=Power off again when the evening BIOS alarm starts the PC at a weekend

[Service]
Type=oneshot
ExecStart=$root/scripts/linux/weekend-off.sh
StandardOutput=append:$log
StandardError=append:$log

[Install]
WantedBy=multi-user.target
EOF
else
  sudo systemctl disable attendance-weekend-off.service 2>/dev/null || true
  sudo rm -f /etc/systemd/system/attendance-weekend-off.service
fi

sudo systemctl daemon-reload
sudo systemctl enable --now attendance.timer
if [ "$weekend_off" -eq 1 ]; then sudo systemctl enable attendance-weekend-off.service; fi

echo
echo "Installed. Clock-in at $clock_in_at Bangladesh time. Suspend after clock-in: $([ "$suspend" -eq 1 ] && echo on || echo off)." \
  "Weekend power-off: $([ "$weekend_off" -eq 1 ] && echo on || echo off)."
systemctl list-timers attendance.timer --no-pager
