#!/usr/bin/env bash
# drive-watchdog: keeps an rclone mount honest. A timer runs it every half hour; run it by hand to see the state.
#   - permission expired  → a notification with a button (at most once in 12 hours). Without it the folder is simply empty, in silence.
#   - permission is fine, but the folder is not mounted → mounts it again
#   - no internet, or stopped by hand → leaves it alone
UNIT=${DRIVE_UNIT:-rclone-drive.service}
MARK="${XDG_STATE_HOME:-$HOME/.local/state}/drive-watchdog-notified"

command=$(systemctl --user show -p ExecStart --value "$UNIT")
remote=$(sed -n 's/.*argv\[\]=[^ ]* mount \([^/;]*:\) \/.*/\1/p' <<<"$command")
folder=$(sed -n 's/.*argv\[\]=[^ ]* mount [^/;]*: \(\/[^ ;]*\).*/\1/p' <<<"$command")
[[ -n $remote && -n $folder ]] || { echo "$UNIT does not exist or is not an rclone mount"; exit 1; }

mounted() { timeout 10 mountpoint -q -- "$folder"; }
tell() { # <text> [button]
  echo "$1"
  [[ -t 1 ]] && return
  [[ -n $(find "$MARK" -mmin -720 2>/dev/null) ]] && return
  mkdir -p "$(dirname "$MARK")"; : > "$MARK"
  if [[ -n ${2:-} ]]; then
    [[ $(timeout 6h notify-send -a 'Cloud folder' -i folder-cloud -u critical -A "go=$2" -- 'Cloud folder not connected' "$1") == go ]] || return
    rclone config reconnect "$remote" --auto-confirm && systemctl --user restart "$UNIT"
  else notify-send -a 'Cloud folder' -i folder-cloud -- 'Cloud folder' "$1"; fi
}

error=$(timeout 60 rclone about --contimeout 15s --timeout 30s --retries 1 --low-level-retries 2 "$remote" 2>&1 >/dev/null); code=$?
if grep -qiE "invalid_grant|token expired|couldn't fetch token|empty token" <<<"$error"; then
  tell 'The permission has expired and the folder looks empty. Your files are safe: confirm in the browser to see them again.' 'Reconnect'
  exit 0
elif (( code )); then
  echo "Cannot be reached now (no internet, or a temporary error): $(tail -n1 <<<"$error" | cut -c1-200)"; exit 0
fi

state=$(systemctl --user show -p ActiveState --value "$UNIT")
if [[ $state == active ]] && mounted; then rm -f "$MARK"; echo "Connected, permission valid: $folder"; exit 0; fi
if [[ $state == inactive ]]; then echo "Stopped by hand. Start it with: systemctl --user start $UNIT"; exit 0; fi
[[ $state == activating ]] && { echo 'Connecting right now.'; exit 0; }
echo "The permission is valid but the folder is not mounted ($state); mounting it again"
systemctl --user reset-failed "$UNIT" 2>/dev/null
systemctl --user restart "$UNIT"
for (( i = 0; i < 20; i++ )); do mounted && { rm -f "$MARK"; echo "Mounted again: $folder"; exit 0; }; sleep 1; done
if [[ -n $(timeout 10 ls -A -- "$folder" 2>/dev/null) ]]; then
  tell "Files were saved in $folder while it was disconnected, so it cannot be mounted. Move them to another folder."
else tell "The folder could not be mounted. Details: journalctl --user -u $UNIT -n 20"; fi
