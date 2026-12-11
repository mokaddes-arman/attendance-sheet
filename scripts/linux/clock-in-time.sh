# Sourced by install.sh and weekend-off.sh.
#
# clock_in_minutes ENV_FILE prints CLOCK_IN_AT from ENV_FILE (24-hour HH:MM,
# Bangladesh time) as minutes after midnight, or 19:40's if it isn't set.
# Fails on a bad value.
clock_in_minutes() {
  local value
  value=$(sed -n 's/^[[:space:]]*CLOCK_IN_AT[[:space:]]*=[[:space:]]*//p' "$1" 2>/dev/null | tail -n 1)
  value=${value%%[[:space:]]#*}     # drop a trailing comment
  value=$(printf '%s' "$value" | tr -d "\"' \t\r")
  [ -n "$value" ] || value=19:40
  if [[ ! $value =~ ^([0-9]{1,2}):([0-9]{2})$ ]] || ((10#${BASH_REMATCH[1]} > 23 || 10#${BASH_REMATCH[2]} > 59)); then
    echo "Bad CLOCK_IN_AT \"$value\" in $1: use 24-hour HH:MM, e.g. 20:30." >&2
    return 1
  fi
  echo $((10#${BASH_REMATCH[1]} * 60 + 10#${BASH_REMATCH[2]}))
}

# hhmm MINUTES prints minutes after midnight as HH:MM.
hhmm() { printf '%02d:%02d\n' $(($1 / 60)) $(($1 % 60)); }
