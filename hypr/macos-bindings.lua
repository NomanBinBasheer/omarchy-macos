-- BEGIN omarchy-macos
-- macOS Sequoia/Tahoe-style window snapping & tiling shortcuts (Ctrl + Alt + ...)
local macos_snap = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/omarchy/bin/macos-window-snap"
o.bind("CTRL + ALT + LEFT", "Snap window left half", macos_snap .. " left")
o.bind("CTRL + ALT + RIGHT", "Snap window right half", macos_snap .. " right")
o.bind("CTRL + ALT + UP", "Fill / Zoom window", macos_snap .. " zoom")
o.bind("CTRL + ALT + RETURN", "Fill / Zoom window", macos_snap .. " zoom")
o.bind("CTRL + ALT + DOWN", "Center window", macos_snap .. " center")
o.bind("CTRL + ALT + C", "Center window", macos_snap .. " center")
o.bind("CTRL + ALT + P", "Tile two windows side-by-side", macos_snap .. " pair")

-- Ensure window switching on macOS floating workspaces always raises the newly focused
-- floating window to the top (replacing deprecated bring_to_top and raising on Super+Arrows).
local function raise_if_floating()
  local w = hl.get_active_window()
  if w and w.floating and (w.fullscreen or 0) == 0 then
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = w }))
  end
end

o.rebind("ALT + TAB", "Focus on next window", function()
  hl.dispatch(hl.dsp.window.cycle_next())
  raise_if_floating()
end)

for _, dir in ipairs({
  { key = "LEFT",  arg = "l", next = false, label = "Focus on left window" },
  { key = "RIGHT", arg = "r", next = true,  label = "Focus on right window" },
  { key = "UP",    arg = "u", next = false, label = "Focus on above window" },
  { key = "DOWN",  arg = "d", next = true,  label = "Focus on below window" },
}) do
  o.rebind("SUPER + " .. dir.key, dir.label, function()
    local before = hl.get_active_window()
    if before and (before.fullscreen or 0) == 2 and o.has_tag(before, "omarchy-floating-workspace") then
      hl.dispatch(hl.dsp.window.cycle_next({ next = dir.next }))
    else
      hl.dispatch(hl.dsp.focus({ direction = dir.arg }))
    end
    raise_if_floating()
  end)
end

-- Launch macOS 26 Tahoe Finder via Super+Shift+F and Super+Alt+Shift+F (cwd)
-- Falls back to Omarchy's file manager where tahoe-finder isn't installed.
o.rebind("SUPER + SHIFT + F", "File manager", "command -v tahoe-finder >/dev/null && exec tahoe-finder || exec omarchy launch files")
o.rebind("SUPER + ALT + SHIFT + F", "File manager (cwd)", 'command -v tahoe-finder >/dev/null && exec tahoe-finder "$(omarchy-cmd-terminal-cwd)" || exec omarchy launch files cwd')

-- Mission Control and App Exposé (the keyboard side; three fingers up and down on the
-- trackpad are set by the plugin's setup.sh)
o.bind("SUPER + F3", "Mission Control", hl.dsp.global("missioncontrol:toggle"))
o.bind("XF86LaunchA", "Mission Control", hl.dsp.global("missioncontrol:toggle"))
o.bind("SUPER + CTRL + F3", "App Exposé", hl.dsp.global("missioncontrol:expose"))

-- On floating workspaces, use macOS Fill/Zoom instead of Hyprland's maximized state
-- so overlapping floating windows never trap focus underneath allowedOverFullscreen windows.
o.rebind("SUPER + ALT + F", "Full width", function()
  local w = hl.get_active_window()
  if w and o.has_tag(w, "omarchy-floating-workspace") then
    hl.exec_cmd(macos_snap .. " zoom " .. w.address)
  else
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized" }))
  end
end)
-- END omarchy-macos
