-- BEGIN omarchy-macos
-- macOS 26 Tahoe Liquid Glass windows, blur, shadows, motion, and traffic-light titlebars
-- (applied after Omarchy toggles so macOS polish wins cleanly).
local macos_snap = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/omarchy/bin/macos-window-snap"

hl.config({
  general = {
    gaps_in = 2,
    gaps_out = 0,
    border_size = 1,
    col = {
      active_border = "rgba(ffffff34)",
      inactive_border = "rgba(ffffff14)",
    },
    resize_on_border = true,
    extend_border_grab_area = 10,
    hover_icon_on_border = true,
  },

  decoration = {
    rounding = 14,
    rounding_power = 3.0,

    shadow = {
      enabled = true,
      range = 28,
      render_power = 4,
      offset = { 0, 8 },
      color = "rgba(00000072)",
      color_inactive = "rgba(00000038)",
    },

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

-- Smooth macOS-like spring/quintic curves for window snapping and Spaces transitions.
hl.curve("macosSpring", { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 3.2, bezier = "macosSpring" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3.4, bezier = "macosSpring" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.8, bezier = "macosSpring", style = "popin 92%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.6, bezier = "almostLinear", style = "popin 92%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.0, bezier = "macosSpring", style = "slide" })

-- Authentic macOS 26 Tahoe Traffic-Light Titlebars for floating windows.
if hl.plugin and hl.plugin.hyprbars then
  local add_btn = _G._macos_real_hyprbars_add_button or hl.plugin.hyprbars.add_button
  hl.plugin.hyprbars.add_button = add_btn

  local win_ref = [[window = "address:%WINDOW%"]]

  hl.config({
    plugin = {
      hyprbars = {
        enabled = true,
        bar_height = 28,
        bar_color = "rgba(16171de8)",
        bar_color_inactive = "rgba(121318d8)",
        bar_blur = true,
        col = { text = "rgba(f2f4faeb)" },
        bar_text_font = "Adwaita Sans",
        bar_text_size = 12,
        bar_text_weight = "semibold",
        bar_text_align = "center",
        bar_title_enabled = true,
        bar_app_icon = false,
        bar_buttons_alignment = "left",
        bar_part_of_window = true,
        bar_precedence_over_border = true,
        bar_padding = 12,
        bar_button_padding = 8,
        button_rounding = 7,
        button_border_size = 1,
        button_border_color = "rgba(00000030)",
        inactive_button_color = "rgba(ffffff24)",
        icon_on_hover = true,
        on_double_click = macos_snap .. " zoom %WINDOW%",
      },
    },
  })

  if add_btn then
    -- macOS traffic lights: Close (Red), Minimize to Dock (Yellow), Zoom/Fill (Green)
    for _, btn in ipairs({
      {
        bg_color = "rgb(FF5F57)",
        fg_color = "rgb(4D0000)",
        size = 13,
        icon = "×",
        shape = "close",
        action = "hyprctl dispatch 'hl.dsp.window.close({ " .. win_ref .. " })'",
      },
      {
        bg_color = "rgb(FEBC2E)",
        fg_color = "rgb(8F5100)",
        size = 13,
        icon = "−",
        shape = "minimize",
        action = "omarchy-hyprland-window-minimize %WINDOW%",
      },
      {
        bg_color = "rgb(28C840)",
        fg_color = "rgb(005A00)",
        size = 13,
        icon = "+",
        shape = "maximize",
        action = macos_snap .. " zoom %WINDOW%",
      },
    }) do
      add_btn(btn)
    end
  end

  -- T3 Code uses inline macOS traffic lights inside its own 52px topbar (like macOS Electron hiddenInset),
  -- so suppress the separate hyprbars strip above T3 Code.
  hl.window_rule({
    match = { class = "^com\\.t3tools\\.T3Code$" },
    ["hyprbars:no_bar"] = true,
  })
end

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
