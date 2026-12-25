#!/usr/bin/env bash
# power-lock: on mains power the KDE screen does not lock by itself, on battery it does.
# It waits for UPower events instead of polling. If the power state cannot be read, the safe side wins: the lock stays on.
POWER=${POWER_FOLDER:-/sys/class/power_supply}
last=""

plugged_in() {
  local d
  for d in "$POWER"/*; do
    [ "$(cat "$d/type" 2>/dev/null)" = Mains ] && [ "$(cat "$d/online" 2>/dev/null)" = 1 ] && return 0
  done
  return 1
}

apply() {
  local lock=true
  plugged_in && lock=false
  [ "$lock" = "$last" ] && return 0
  if ! kwriteconfig6 --file kscreenlockerrc --group Daemon --key Autolock "$lock"; then
    echo "The setting could not be written, trying again soon"; return 1
  fi
  # Ask KDE to read it now. At login KDE may not be ready yet: then this is not done, and it is tried again.
  if ! dbus-send --session --print-reply --reply-timeout=5000 --dest=org.freedesktop.ScreenSaver \
       /ScreenSaver org.kde.screensaver.configure >/dev/null 2>&1; then
    echo "KDE does not answer yet, trying again soon"; return 1
  fi
  last=$lock
  if [ "$lock" = true ]; then echo "On battery: automatic lock on"; else echo "Plugged in: automatic lock off"; fi
}

exec 3< <(exec gdbus monitor --system --dest org.freedesktop.UPower --object-path /org/freedesktop/UPower 2>&1)
watcher=$!
trap 'kill "$watcher" 2>/dev/null' EXIT
trap 'exit 0' TERM INT

while true; do
  wait_for=300                    # even if an event is missed, look every 5 minutes
  apply || wait_for=${RETRY:-5}
  if ! read -r -t "$wait_for" -u 3 _; then
    kill -0 "$watcher" 2>/dev/null || { echo "The event watcher ended; systemd starts this service again"; exit 1; }
  fi
done
