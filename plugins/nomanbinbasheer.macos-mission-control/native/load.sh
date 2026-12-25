#!/bin/bash
# Loads the Hyprland plugin and hands it the swipes. Runs at login. A plugin only
# fits the Hyprland it was built for, so after an update it is built again.
#   load.sh swipe    only set the swipes, with whatever is loaded
#   load.sh unload   take the plugin out
# Hyprland can hold on to a plugin file after unloading it, and loading another
# under the same name then brings the old one back. So every build has a name of
# its own, and `loaded` says which one is in. (After Liftoff, MIT.)
set -uo pipefail
cd "$(dirname "$(realpath "$0")")" || exit 1
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/macos-mission-control-load.lock"
flock 9
shopt -s nullglob

loaded() { hyprctl plugin list | grep -q "^Plugin missioncontrol "; }
load() {
  local so=(missioncontrol-*.so)
  ((${#so[@]})) && [[ $(hyprctl plugin load "$PWD/${so[-1]}") == ok ]] && echo "${so[-1]}" >loaded
}
build() {
  local out so
  so="missioncontrol-$(date +%s%N).so"
  out=$(mktemp -d "$PWD/build.XXXXXX") || return 1
  { cmake -S native -B "$out" && cmake --build "$out" --target missioncontrol; } >build.log 2>&1 &&
    rm -f missioncontrol-*.so && install -m755 "$out/missioncontrol.so" "$so"
  local ok=$?
  rm -rf "$out"
  return $ok
}
unload() {
  local so
  for so in $(cat loaded 2>/dev/null) missioncontrol-*.so; do
    loaded || break
    hyprctl plugin unload "$PWD/$so" >/dev/null
  done
  rm -f loaded
  ! loaded
}

# Without the plugin each swipe opens its view in one motion.
plain() {
  local pair
  for pair in up:toggle down:expose; do
    hyprctl eval "hl.gesture({ fingers = 3, direction = \"${pair%:*}\", action = \"unset\" })" >/dev/null # there may be none
    hyprctl eval "hl.gesture({ fingers = 3, direction = \"${pair%:*}\", action = function() hl.dispatch(hl.dsp.global(\"missioncontrol:${pair#*:}\")) end })" >/dev/null
  done
}

if [[ ${1:-} == unload ]]; then unload; exit; fi
if ! loaded; then
  if [[ ${1:-} == swipe ]]; then plain; exit; fi # after a config reload: only the swipes
  load || { build && load; } || { plain; exit 1; }
fi
[[ $(hyprctl eval 'assert(hl.plugin.missioncontrol.bind(3))') == ok ]]
