#!/usr/bin/env bash
# Run as root by attendance.service after each clock-in (see install.sh).
# Suspends the PC, unless someone is using it: that is, unless a user session
# is active and not idle. GNOME (and most desktops that report idleness to
# systemd-logind) mark a session idle once the screen blanks or locks. A
# login screen with nobody signed in counts as not in use.

# Bangladesh time, to the millisecond: cut %N's nanoseconds to 3 digits.
log() { local ts; ts=$(TZ=Asia/Dhaka date '+%F %T.%N'); echo "[${ts:0:23} BST] $*"; }

for s in $(loginctl list-sessions --no-legend | awk '{print $1}'); do
  props=$(loginctl show-session "$s" -p Class -p Active -p IdleHint 2>/dev/null) || continue
  if grep -qx 'Class=user' <<<"$props" && grep -qx 'Active=yes' <<<"$props" &&
     grep -qx 'IdleHint=no' <<<"$props"; then
    log "Sleep: not suspending, session $s is in use"
    exit 0
  fi
done

log "Sleep: nobody is using the PC, suspending"
systemctl suspend
