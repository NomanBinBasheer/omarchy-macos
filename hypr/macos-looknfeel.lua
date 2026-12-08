-- BEGIN omarchy-macos
-- Suppress Omarchy's default right-aligned hyprbars buttons during toggles so
-- the omarchy-macos block in hyprland.lua can install macOS traffic lights cleanly.
if hl.plugin and hl.plugin.hyprbars and hl.plugin.hyprbars.add_button then
  _G._macos_real_hyprbars_add_button = _G._macos_real_hyprbars_add_button or hl.plugin.hyprbars.add_button
  hl.plugin.hyprbars.add_button = function() end
end
-- END omarchy-macos
