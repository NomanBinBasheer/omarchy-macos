-- BEGIN omarchy-macos
-- macOS 26 Tahoe Liquid Glass frosted blur (applied after Omarchy toggles).
hl.config({
  decoration = {
    blur = {
      enabled = true,
      size = 11,
      passes = 3,
      new_optimizations = true,
      xray = false,
      contrast = 1.08,
      brightness = 0.86,
      noise = 0.012,
      vibrancy = 0.52,
      vibrancy_darkness = 0.30,
      popups = true,
      popups_ignorealpha = 0.15,
    },
  },
})

hl.layer_rule({
  match = { namespace = "^omarchy-bar$" },
  blur = true,
  blur_popups = true,
  ignore_alpha = 0.15,
})

hl.layer_rule({
  match = { namespace = "^omarchy-dock-apps$" },
  blur = true,
  ignore_alpha = 0.2,
})

hl.layer_rule({
  match = { namespace = "^omarchy-macos-popup$" },
  blur = true,
  ignore_alpha = 0.15,
})
-- END omarchy-macos
