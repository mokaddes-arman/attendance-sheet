#!/usr/bin/env bash
# Run as root at every boot by attendance-weekend-off.service (installed with
# install.sh --weekend-off). The BIOS alarm switches the PC on about 10
# minutes before the clock-in every day, because most BIOSes can't skip
# weekends. On a Saturday or Sunday
# there is nothing to clock in, so power the PC off again after 2 minutes.
# To keep it on, run within those 2 minutes:  sudo shutdown -c
#
# Acts only when the PC started less than 10 minutes ago, between 25 minutes
# before and 20 minutes after CLOCK_IN_AT (.env, Bangladesh time), so a
# normal weekend start is left alone.

root=$(cd "$(dirname "$0")/../.." && pwd)
source "$root/scripts/linux/clock-in-time.sh"
clock_in=$(clock_in_minutes "$root/.env") || exit 1

dow=$(TZ=Asia/Dhaka date +%u) # 6 = Saturday, 7 = Sunday
now=$((10#$(TZ=Asia/Dhaka date +%H) * 60 + 10#$(TZ=Asia/Dhaka date +%M)))
uptime_s=$(cut -d. -f1 /proc/uptime)

if [ "$dow" -ge 6 ] && [ "$now" -ge $((clock_in - 25)) ] && [ "$now" -le $((clock_in + 20)) ] &&
   [ "$uptime_s" -lt 600 ]; then
  ts=$(TZ=Asia/Dhaka date '+%F %T.%N')
  echo "[${ts:0:23} BST] Weekend: started by the evening alarm, powering off in 2 min" \
    "(to keep it on: sudo shutdown -c)"
  shutdown -P +2
fi
