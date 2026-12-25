-- Written by macOS Mission Control; `setup.sh off` removes it.

-- The overview starts out looking like the desktop, so a fade would only hide
-- the first part of the motion.
hl.layer_rule({ match = { namespace = "^omarchy-macos-mission-control$" }, no_anim = true, animation = "none" })

-- Three fingers up and down: follow the fingers if the Hyprland plugin is loaded.
-- Otherwise load.sh makes them open in one motion, from outside: here, replacing
-- a swipe that may not exist would put an error on the screen.
local load = '"${XDG_DATA_HOME:-$HOME/.local/share}/macos-mission-control/load.sh"'
if hl.plugin and hl.plugin.missioncontrol then
  hl.plugin.missioncontrol.bind(3)
else
  hl.exec_cmd(load .. " swipe")
end

hl.on("hyprland.start", function() hl.exec_cmd(load) end)
