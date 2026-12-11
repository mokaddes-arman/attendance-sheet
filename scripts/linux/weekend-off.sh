#!/usr/bin/env bash
# Run as root at every boot by attendance-weekend-off.service (installed with
# install.sh --weekend-off). The BIOS alarm switches the PC on at 07:30 PM
# every day, because most BIOSes can't skip weekends. On a Saturday or Sunday
# there is nothing to clock in, so power the PC off again after 2 minutes.
# To keep it on, run within those 2 minutes:  sudo shutdown -c
#
# Acts only when the PC started less than 10 minutes ago, between 07:15 PM
# and 08:00 PM Bangladesh time, so a normal weekend start is left alone.

dow=$(TZ=Asia/Dhaka date +%u) # 6 = Saturday, 7 = Sunday
hm=$(TZ=Asia/Dhaka date +%H%M)
uptime_s=$(cut -d. -f1 /proc/uptime)

if [ "$dow" -ge 6 ] && [ "$hm" -ge 1915 ] && [ "$hm" -le 2000 ] && [ "$uptime_s" -lt 600 ]; then
  ts=$(TZ=Asia/Dhaka date '+%F %T.%N')
  echo "[${ts:0:23} BST] Weekend: started by the evening alarm, powering off in 2 min" \
    "(to keep it on: sudo shutdown -c)"
  shutdown -P +2
fi
