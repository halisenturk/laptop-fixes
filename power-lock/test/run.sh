#!/usr/bin/env bash
# dbus-run-session bash test/run.sh      Fake plug, fake KDE, fake settings: the real ones are not touched.
set -u
HERE=$(dirname "$(readlink -f "$0")"); D=$(mktemp -d); F=0
mkdir -p "$D"/power/{AC,BAT0} "$D/bin"; echo Mains >"$D/power/AC/type"; echo 1 >"$D/power/AC/online"; echo Battery >"$D/power/BAT0/type"
printf '#!/bin/bash\necho "${@: -1}" > "%s/lock"\n' "$D" >"$D/bin/kwriteconfig6"; chmod +x "$D/bin/kwriteconfig6"
export PATH="$D/bin:$PATH" POWER_FOLDER="$D/power" RETRY=1 DBUS_SYSTEM_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"
is() { for _ in $(seq 30); do [ "$(cat "$D/lock" 2>/dev/null)" = "$2" ] && { echo "PASS  $1"; return; }; sleep 0.1; done; echo "FAIL  $1"; F=1; }
event() { touch "$D/event"; }
python3 "$HERE/fakes.py" "$D" up & U=$!; sleep 1
bash "$HERE/../power-lock.sh" >"$D/log" 2>&1 & P=$!
sleep 1.5; if grep -q 'does not answer yet' "$D/log" && [ ! -e "$D/configured" ]; then echo "PASS  KDE is late: it keeps trying"; else echo "FAIL  KDE is late"; F=1; fi
python3 "$HERE/fakes.py" "$D" kde & K=$!
for _ in $(seq 40); do [ -e "$D/configured" ] && break; sleep 0.1; done; [ -e "$D/configured" ] && echo "PASS  applied when KDE is ready" || { echo "FAIL  applied when KDE is ready"; F=1; }
is "plugged in: no lock" false
echo 0 >"$D/power/AC/online"; event; is "unplugged: lock" true
echo 1 >"$D/power/AC/online"; event; is "plugged in again: no lock" false
rm "$D/power/AC/online"; event; is "state cannot be read: lock" true
kill "$(pgrep -P $P gdbus)"; sleep 1; if kill -0 $P 2>/dev/null; then echo "FAIL  dead watcher noticed"; F=1; else echo "PASS  dead watcher noticed"; fi
kill $P $K $U 2>/dev/null; wait 2>/dev/null; rm -rf "$D"; exit $F
