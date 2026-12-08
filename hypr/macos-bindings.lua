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
-- END omarchy-macos
