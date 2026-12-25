#!/bin/bash
# Gives three fingers up to Mission Control and three fingers down to App Exposé.
#   ./setup.sh on    build the Hyprland plugin and set the swipes
#   ./setup.sh off   give the swipes back to whatever had them
# None of your own config files are edited: the swipes live in a file of their own
# among Omarchy's toggles, which Hyprland reads at login and at every reload.
set -euo pipefail

here=$(dirname "$(realpath "$0")")
data="${XDG_DATA_HOME:-$HOME/.local/share}/macos-mission-control"
toggle="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/toggles/hypr/macos-mission-control.lua"

case "${1:-}" in
on)
  mkdir -p "$data" "$(dirname "$toggle")"
  # The same plugin again can stay as it is.
  same=$([[ -f $data/loaded ]] && diff -rq "$here/native" "$data/native" >/dev/null 2>&1 && echo yes || true)
  install -m755 "$here/native/load.sh" "$data/load.sh"
  if [[ -z $same ]]; then
    rm -rf "$data/native"
    cp -r "$here/native" "$data/native" # to build again after a Hyprland update
    "$data/load.sh" unload || echo "The previous plugin would not unload; log out and in to finish the update."
    rm -f "$data"/missioncontrol-*.so
  fi
  cp "$here/native/mission-control.lua" "$toggle"
  hyprctl reload >/dev/null
  if "$data/load.sh"; then echo "Ready. Swipe up with three fingers for Mission Control, down for App Exposé."
  else echo "Ready, but the swipes open in one motion: the Hyprland plugin did not load. $data/build.log says how building it went."; fi
  ;;
off)
  rm -f "$toggle"
  if [[ -d $data ]]; then install -m755 "$here/native/load.sh" "$data/load.sh"; "$data/load.sh" unload || true; fi
  hyprctl reload >/dev/null
  rm -rf "$data/native"
  rm -f "$data"/missioncontrol-*.so "$data/load.sh" "$data/build.log" "$data/loaded"
  rmdir "$data" 2>/dev/null || true
  echo "The three-finger swipes are back to what they were."
  ;;
*) echo "Usage: ./setup.sh on|off"; exit 1 ;;
esac
