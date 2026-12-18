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

-- Authentic macOS 26 Tahoe Core Animation spring & Liquid Glass dissolve curves.
-- Open: real physics spring (mass=1, stiffness=265, damping=27.5) paired with an early
-- opacity bloom so the window visibly scales from 78% -> 100% with a velvety macOS settle.
-- Close: smooth ~250ms inward contraction (100% -> 80%) locked in sync with a silky
-- S-curve alpha dissolve across ~13 frames @ 60fps (matching real macOS 26 Tahoe close).
hl.curve("tahoeOpen",    { type = "spring", mass = 1.0, stiffness = 265.0, damping = 27.5 })
hl.curve("tahoeMove",    { type = "spring", mass = 1.0, stiffness = 310.0, damping = 32.0 })
hl.curve("tahoeClose",   { type = "bezier", points = { { 0.34, 0.0 }, { 0.20, 1.0 } } })
hl.curve("tahoeFadeIn",  { type = "bezier", points = { { 0.16, 1.0 }, { 0.30, 1.0 } } })
hl.curve("tahoeFadeOut", { type = "bezier", points = { { 0.38, 0.0 }, { 0.62, 1.0 } } })
hl.curve("tahoeEase",    { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })

hl.animation({ leaf = "windows",       enabled = true, speed = 3.4, spring = "tahoeMove" })
hl.animation({ leaf = "windowsMove",   enabled = true, speed = 3.4, spring = "tahoeMove" })
hl.animation({ leaf = "windowsIn",     enabled = true, speed = 3.6, spring = "tahoeOpen",    style = "popin 78%" })
hl.animation({ leaf = "windowsOut",    enabled = true, speed = 2.5, bezier = "tahoeClose",   style = "popin 80%" })
hl.animation({ leaf = "fade",          enabled = true, speed = 2.4, bezier = "tahoeEase" })
hl.animation({ leaf = "fadeIn",        enabled = true, speed = 2.0, bezier = "tahoeFadeIn" })
hl.animation({ leaf = "fadeOut",       enabled = true, speed = 2.2, bezier = "tahoeFadeOut" })
hl.animation({ leaf = "layersIn",      enabled = true, speed = 2.8, bezier = "tahoeEase",    style = "fade" })
hl.animation({ leaf = "layersOut",     enabled = true, speed = 1.9, bezier = "tahoeFadeOut", style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 1.9, bezier = "tahoeFadeIn" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.7, bezier = "tahoeFadeOut" })
hl.animation({ leaf = "workspaces",    enabled = true, speed = 3.2, spring = "tahoeMove",    style = "slide" })

-- Authentic macOS 26 Tahoe frosted titlebars for floating windows.
-- Traffic light dots (with exact macOS SVG × / − / expand glyphs) are rendered uniformly
-- across T3 Code and every floating titlebar by nomanbinbasheer.macos-inline-lights.
if hl.plugin and hl.plugin.hyprbars then
  local add_btn = _G._macos_real_hyprbars_add_button or hl.plugin.hyprbars.add_button
  hl.plugin.hyprbars.add_button = add_btn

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

  -- T3 Code uses inline macOS traffic lights inside its own 52px topbar (like macOS Electron hiddenInset),
  -- so suppress the separate hyprbars strip above T3 Code.
  hl.window_rule({
    match = { class = "^com\\.t3tools\\.T3Code$" },
    ["hyprbars:no_bar"] = true,
  })

  -- macOS 26 Tahoe Finder & FileChooser render inline traffic lights inside their floating Liquid Glass sidebar.
  hl.window_rule({
    match = { class = "^tahoe-finder$" },
    ["hyprbars:no_bar"] = true,
    rounding = 18,
    float = true,
    center = true,
    size = { 1060, 680 },
  })
  hl.window_rule({
    match = { class = "^tahoe-finder-chooser$" },
    ["hyprbars:no_bar"] = true,
    rounding = 18,
    float = true,
    center = true,
    size = { 980, 640 },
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
  ignore_alpha = 0.32,
})

hl.layer_rule({
  match = { namespace = "^omarchy-macos-popup$" },
  blur = true,
  ignore_alpha = 0.15,
})

-- Omarchy's own shell popups (bar flyouts, launcher, OSD, polkit, clipboard,
-- emojis) are see-through with a popups background-alpha below 1; blur what is
-- behind them like Liquid Glass, without Omarchy's glassy-windows toggle.
hl.layer_rule({
  match = { namespace = "^(omarchy-keyboard-panel|omarchy-menu|omarchy-osd|omarchy-polkit|omarchy-clipboard|omarchy-emojis)$" },
  blur = true,
  ignore_alpha = 0.12,
})

hl.layer_rule({
  match = { namespace = "^omarchy-notifications$" },
  blur = true,
  ignore_alpha = 0.14,
})

-- Keep floating macOS workspaces from getting stuck behind allowedOverFullscreen
-- floating windows when a window enters Hyprland's maximized state (fullscreen == 1).
-- Converting maximized -> normal floating fill preserves the exact geometry while
-- keeping z-order switching (Alt+Tab, Super+Arrows, Dock) rock-solid.
do
  local INLINE_LIGHT_CLASSES = { ["com.t3tools.T3Code"] = true, ["tahoe-finder"] = true, ["tahoe-finder-chooser"] = true }
  local CHROME_PREFS = {
    ["google-chrome"] = (os.getenv("HOME") or "") .. "/.config/google-chrome/Default/Preferences",
    ["chromium"] = (os.getenv("HOME") or "") .. "/.config/chromium/Default/Preferences",
    ["brave-browser"] = (os.getenv("HOME") or "") .. "/.config/BraveSoftware/Brave-Browser/Default/Preferences",
  }
  local converting = {}
  local parked_fs = {}
  local fs_busy = false

  local function chrome_uses_csd(cls, addr)
    local path = CHROME_PREFS[cls or ""]
    if not path then
      return false
    end
    local f = io.open(path, "r")
    if not f then
      return false
    end
    local content = f:read("*a") or ""
    f:close()
    local val = content:match('"custom_chrome_frame"%s*:%s*(%a+)')
    if val == "false" then
      return false
    end
    if addr then
      local uid = os.getenv("UID")
      if not uid then
        local p = io.popen("id -u")
        if p then
          uid = (p:read("*l") or ""):match("%d+")
          p:close()
        end
      end
      if uid then
        local cf = io.open("/tmp/omarchy-chrome-csd-cache-" .. uid .. ".json", "r")
        if cf then
          local ctxt = cf:read("*a") or ""
          cf:close()
          local norm = tostring(addr):lower()
          local esc = norm:gsub("([^%w])", "%%%1")
          local seg = ctxt:match('"' .. esc .. '"%s*:%s*(%b{})')
          if seg then
            local csd_val = seg:match('"csd"%s*:%s*(%a+)')
            if csd_val == "false" then
              return false
            elseif csd_val == "true" then
              return true
            end
          end
        end
      end
    end
    return true
  end

  local function find_window_by_address(addr)
    for _, w in ipairs(hl.get_windows()) do
      if w.address == addr then
        return w
      end
    end
    return nil
  end

  local function macos_fill_rect(win)
    local mon = win.monitor
    if not mon or not mon.width then
      return nil
    end

    local scale = mon.scale or 1.0
    local mw = math.floor(mon.width / scale + 0.5)
    local mh = math.floor(mon.height / scale + 0.5)
    if (mon.transform or 0) % 2 == 1 then
      mw, mh = mh, mw
    end

    local res = mon.reserved or {}
    local r_left = math.floor((res.left or 0) + 0.5)
    local r_top = math.floor((res.top or 0) + 0.5)
    local r_right = math.floor((res.right or 0) + 0.5)
    local r_bottom = math.floor((res.bottom or 0) + 0.5)

    local ax = (mon.x or 0) + r_left
    local ay = (mon.y or 0) + r_top
    local aw = mw - r_left - r_right
    local ah = mh - r_top - r_bottom

    local border = tonumber(hl.get_config("general.border_size")) or 1
    local bar_h = 0
    local cls = win.class or ""
    if not INLINE_LIGHT_CLASSES[cls]
      and not chrome_uses_csd(cls, win.address)
      and hl.get_config("plugin.hyprbars.enabled")
      and o.has_tag(win, "omarchy-titlebar")
    then
      bar_h = tonumber(hl.get_config("plugin.hyprbars.bar_height")) or 28
    end

    return {
      x = ax + border,
      y = ay + bar_h + border,
      w = math.max(320, aw - 2 * border),
      h = math.max(240, ah - bar_h - 2 * border),
    }
  end

  local function unmaximize_to_fill(win)
    if not win or not win.address then
      return
    end
    if not o.has_tag(win, "omarchy-floating-workspace") then
      return
    end
    if (win.fullscreen or 0) ~= 1 then
      return
    end

    local addr = win.address
    if converting[addr] then
      return
    end
    converting[addr] = true

    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = win }))
    if not win.floating then
      hl.dispatch(hl.dsp.window.float({ action = "on", window = win }))
    end

    hl.timer(function()
      local fresh = find_window_by_address(addr)
      if fresh and o.has_tag(fresh, "omarchy-floating-workspace") and (fresh.fullscreen or 0) == 0 then
        if not fresh.floating then
          hl.dispatch(hl.dsp.window.float({ action = "on", window = fresh }))
        end
        local rect = macos_fill_rect(fresh)
        if rect then
          hl.dispatch(hl.dsp.window.resize({ x = rect.w, y = rect.h, relative = false, window = fresh }))
          hl.dispatch(hl.dsp.window.move({ x = rect.x, y = rect.y, relative = false, window = fresh }))
        end
        local active = hl.get_active_window()
        if active and active.address == addr then
          hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = fresh }))
        end
      end
      hl.timer(function()
        converting[addr] = nil
      end, { type = "oneshot", timeout = 120 })
    end, { type = "oneshot", timeout = 25 })
  end

  local function sanitize_workspace(ws_id)
    local id = tonumber(ws_id)
    if not id or id < 1 then
      return
    end
    for _, w in ipairs(hl.get_workspace_windows(tostring(id))) do
      if o.has_tag(w, "omarchy-floating-workspace") and (w.fullscreen or 0) == 1 then
        unmaximize_to_fill(w)
      end
    end
  end

  hl.on("window.fullscreen", function(win)
    if not win or not win.address then
      return
    end
    if not fs_busy and (win.fullscreen or 0) == 0 and (win.fullscreen_client or 0) == 0 then
      parked_fs[win.address] = nil
      local addr = win.address
      local active = hl.get_active_window()
      if active and active.address == addr and win.floating then
        hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = win }))
        hl.timer(function()
          local fresh = find_window_by_address(addr)
          local cur = hl.get_active_window()
          if fresh and cur and cur.address == addr and fresh.floating and (fresh.fullscreen or 0) == 0 then
            hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = fresh }))
          end
        end, { type = "oneshot", timeout = 20 })
      end
    end
    if (win.fullscreen or 0) == 1 and o.has_tag(win, "omarchy-floating-workspace") then
      unmaximize_to_fill(win)
    end
  end)

  hl.on("window.destroy", function(win)
    if win and win.address then
      parked_fs[win.address] = nil
    end
  end)

  hl.on("window.move_to_workspace", function(win, workspace)
    if win and win.address then
      parked_fs[win.address] = nil
    end
    local id = workspace and workspace.id
    hl.timer(function()
      if id then
        sanitize_workspace(id)
      elseif win and win.workspace then
        sanitize_workspace(win.workspace.id)
      end
    end, { type = "oneshot", timeout = 20 })
  end)

  hl.on("window.active", function(win)
    if not win or not win.address or fs_busy then
      return
    end

    if (win.fullscreen or 0) == 1 and o.has_tag(win, "omarchy-floating-workspace") then
      unmaximize_to_fill(win)
    end

    local ws_id = win.workspace and tonumber(win.workspace.id)
    if not ws_id or ws_id < 1 or not o.has_tag(win, "omarchy-floating-workspace") then
      return
    end

    -- 1. If another window on this floating workspace is in true fullscreen (mode 2),
    -- park its compositor fullscreen while keeping its client fullscreen state so the
    -- top bar, traffic lights, and z-order work cleanly for the newly focused window.
    local parked_any = false
    for _, other in ipairs(hl.get_workspace_windows(tostring(ws_id))) do
      if other.address ~= win.address and (other.fullscreen or 0) == 2 then
        local client_mode = other.fullscreen_client or 2
        parked_fs[other.address] = { client = client_mode, ws_id = ws_id }
        fs_busy = true
        hl.dispatch(hl.dsp.window.fullscreen_state({
          internal = 0,
          client = client_mode,
          action = "set",
          window = other,
        }))
        fs_busy = false
        parked_any = true
      end
    end

    if parked_any then
      fs_busy = true
      hl.dispatch(hl.dsp.focus({ window = win }))
      if win.floating and (win.fullscreen or 0) == 0 then
        hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = win }))
      end
      fs_busy = false
      local target_addr = win.address
      hl.timer(function()
        local fresh = find_window_by_address(target_addr)
        local active = hl.get_active_window()
        if fresh and active and active.address == target_addr and fresh.floating and (fresh.fullscreen or 0) == 0 then
          hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = fresh }))
        end
      end, { type = "oneshot", timeout = 20 })
      return
    end

    -- 2. If the newly focused window was previously parked from true fullscreen and
    -- still expects fullscreen, restore true fullscreen cleanly on top.
    local parked = parked_fs[win.address]
    if parked then
      parked_fs[win.address] = nil
      local current_client = win.fullscreen_client or 0
      if (win.fullscreen or 0) == 0 and (parked.client ~= 2 or current_client == 2) then
        fs_busy = true
        if win.floating then
          hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = win }))
        end
        hl.dispatch(hl.dsp.window.fullscreen_state({
          internal = 2,
          client = parked.client == 2 and 2 or current_client,
          action = "set",
          window = win,
        }))
        fs_busy = false
      end
    end
  end)

  hl.timer(function()
    for _, w in ipairs(hl.get_windows()) do
      if o.has_tag(w, "omarchy-floating-workspace") and (w.fullscreen or 0) == 1 then
        unmaximize_to_fill(w)
      end
    end
  end, { type = "oneshot", timeout = 50 })
end
-- END omarchy-macos
