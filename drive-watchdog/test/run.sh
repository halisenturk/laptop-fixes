#!/usr/bin/env bash
# bash test/run.sh      Fake rclone, systemctl and notifications. No real account, mount or service is touched.
B=$(readlink -f "$(dirname "$0")/../drive-watchdog.sh"); D=$(mktemp -d); F=0
mkdir -p "$D/bin" "$D/G"; export D XDG_STATE_HOME="$D/state" PATH="$D/bin:$PATH"
fake() { printf '#!/bin/bash\n%s\n' "$2" >"$D/bin/$1"; chmod +x "$D/bin/$1"; }
fake rclone 'case "$*" in *reconnect*) echo "reconnect" >> $D/did; exit 0;; esac
case $(cat $D/token) in expired) echo "ERROR: oauth2: \"invalid_grant\" maybe token expired?" >&2; exit 1;; offline) echo "dial tcp: lookup www.googleapis.com: no such host" >&2; exit 1;; esac'
fake systemctl 'case "$*" in *ExecStart*) echo "{ path=/usr/bin/rclone ; argv[]=/usr/bin/rclone mount My Drive: $D/G --vfs-cache-mode full ; ignore }";; *ActiveState*) cat $D/unit;; *restart*) echo restart >> $D/did; [ -e $D/blocked ] || { echo active > $D/unit; touch $D/mounted; };; esac'
fake mountpoint '[ -e $D/mounted ]'; fake sleep ':'
fake notify-send 'echo "NOTIFY ${@: -1}" >> $D/did; [ -e $D/click ] && echo go; true'
t() { # name | token | unit state | mounted 0/1 | expected actions | expected text
  : >"$D/did"; echo "$2" >"$D/token"; echo "$3" >"$D/unit"; rm -f "$D/mounted"; [ "$4" = 0 ] || touch "$D/mounted"
  local out did; out=$(bash "$B" | cat); did=$(tr '\n' '+' <"$D/did")
  # shellcheck disable=SC2053
  if [[ $did == $5 && $out == *$6* ]]; then echo "PASS  $1"; else echo "FAIL  $1 | did=[$did] | $out"; F=1; fi; }
t 'everything is fine'                     fine    active   1 '' 'permission valid'
t 'expired: one notification'              expired failed   0 'NOTIFY The permission has expired*' 'expired'
t 'expired: does not nag'                  expired failed   0 '' 'expired'
rm -rf "$D/state"; touch "$D/click"
t 'expired: the button reconnects'         expired active   1 'NOTIFY*reconnect+restart+' ''
rm "$D/click"
t 'no internet: hands off'                 offline failed   0 '' 'Cannot be reached'
t 'service gave up: mounted again'         fine    failed   0 'restart+' 'Mounted again'
t 'looks active but is not mounted'        fine    active   0 'restart+' 'Mounted again'
t 'stopped by hand: hands off'             fine    inactive 0 '' 'Stopped by hand'
rm -rf "$D/state"; touch "$D/blocked" "$D/G/file"
t 'local files are in the way'             fine    failed   0 'restart+NOTIFY*Move them to another folder.+' 'Move them'
rm -rf "$D"; exit $F
