// Pure-JS model for macOS Active App / File / Window menu bar dropdowns.
// Shared between QML (BarWidget.qml) and Node unit tests.

var KNOWN_APPS = {
  "com.mitchellh.ghostty": "Ghostty",
  "ghostty": "Ghostty",
  "alacritty": "Alacritty",
  "kitty": "Kitty",
  "foot": "Foot",
  "footclient": "Foot",
  "org.codeberg.dnkl.foot": "Foot",
  "google-chrome": "Chrome",
  "chromium": "Chromium",
  "brave-browser": "Brave",
  "brave-origin": "Brave",
  "vivaldi-stable": "Vivaldi",
  "microsoft-edge": "Edge",
  "helium": "Helium",
  "firefox": "Firefox",
  "zen": "Zen",
  "ladybird": "Ladybird",
  "org.gnome.nautilus": "Finder",
  "folio": "Finder",
  "tahoe-finder": "Finder",
  "tahoe-finder-chooser": "Finder",
  "folio-chooser": "Finder",
  "code": "VS Code",
  "code-url-handler": "VS Code",
  "cursor": "Cursor",
  "zed": "Zed",
  "dev.zed.zed": "Zed",
  "spotify": "Spotify",
  "discord": "Discord",
  "slack": "Slack",
  "obsidian": "Obsidian",
  "telegram-desktop": "Telegram",
  "org.telegram.desktop": "Telegram",
  "signal": "Signal",
  "1password": "1Password",
  "superwhisper": "Superwhisper",
  "t3-code": "T3 Code",
  "t3code": "T3 Code",
  "com.t3tools.t3code": "T3 Code",
  "omaview": "Preview",
  "omasnap": "Screenshot",
  "plain": "TextEdit",
  "omawrite": "Notes",
  "omacalc": "Calculator",
  "org.omarchy.btop": "Activity Monitor",
  "org.omarchy.nvim": "Neovim",
  "org.omarchy.terminal": "Terminal",
  "org.omarchy.about": "About"
}

function shellQuote(value) {
  return "'" + String(value || "").replace(/'/g, "'\\''") + "'"
}

function sanitizeAddress(addr) {
  var s = String(addr || "").trim().toLowerCase()
  if (s.indexOf("address:") === 0) s = s.slice(8)
  if (/^0x[0-9a-f]+$/.test(s)) return s
  return ""
}

function sanitizePid(pid) {
  var n = Math.floor(Number(pid || 0))
  return (isFinite(n) && n > 0) ? n : 0
}

function clampText(text, maxLen) {
  var s = String(text || "").replace(/[\r\n\t]+/g, " ").trim()
  if (maxLen > 3 && s.length > maxLen) return s.slice(0, maxLen - 1) + "…"
  return s
}

function format1(template, value) {
  return String(template || "").replace("%1", String(value || ""))
}

function prettyAppName(appId, title, fallbackFinder) {
  var finderLabel = String(fallbackFinder || "Finder")
  var id = String(appId || "").trim()
  var low = id.toLowerCase()
  if (!id) return finderLabel

  if (KNOWN_APPS[low]) return KNOWN_APPS[low]

  // Chromium / Brave web apps use classes like chrome-discord.com__channels-Default
  if (low.indexOf("chrome-") === 0 || low.indexOf("brave-") === 0) {
    var cleanTitle = clampText(title, 32)
    if (cleanTitle) {
      var dashParts = cleanTitle.split(" - ")
      var tail = dashParts[dashParts.length - 1].trim()
      if (tail && tail.length <= 24) return tail
      return clampText(cleanTitle, 24)
    }
    var hostMatch = /^(?:chrome|brave)-([^_]+)/i.exec(id)
    if (hostMatch && hostMatch[1]) {
      var host = hostMatch[1].replace(/^www\./i, "").split(".")[0]
      if (host) return host.charAt(0).toUpperCase() + host.slice(1)
    }
  }

  if (low === "electron" && title) {
    var parts = String(title).split(" - ")
    var last = parts[parts.length - 1].trim()
    if (last.length > 0 && last.length <= 24) return last
  }

  var segment = id
  if (segment.indexOf(".") !== -1) {
    var segs = segment.split(".")
    segment = segs[segs.length - 1]
  }
  segment = segment.replace(/[-_]+/g, " ").trim()
  if (!segment) return finderLabel
  return clampText(segment.replace(/\b\w/g, function(ch) { return ch.toUpperCase() }), 24)
}

function layoutDisplayName(layout, t) {
  var mode = String(layout || "").toLowerCase()
  if (mode === "dwindle" || mode === "tiling") return t("layoutTiling")
  if (mode === "scrolling") return t("layoutScrolling")
  return t("layoutFloating")
}

function windowRowLabel(win, fallbackFinder) {
  var app = prettyAppName(win.class, win.title, fallbackFinder)
  var rawTitle = clampText(win.title, 44)
  if (!rawTitle || rawTitle.toLowerCase() === app.toLowerCase()) return app
  // Strip redundant trailing " - AppName" or " — AppName"
  var suffixRe = new RegExp("\\s[-—·|]\\s*" + app.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "(?:\\s*\\([^)]*\\))?$", "i")
  var trimmed = rawTitle.replace(suffixRe, "").trim()
  if (!trimmed) return app
  if (trimmed.toLowerCase().indexOf(app.toLowerCase()) === 0) return clampText(trimmed, 36)
  return clampText(app + " — " + trimmed, 38)
}

function snapCmd(snapBin, args) {
  var parts = ["python3", shellQuote(snapBin)]
  for (var i = 0; i < args.length; i++) {
    if (args[i] !== undefined && args[i] !== null && String(args[i]) !== "") {
      parts.push(shellQuote(String(args[i])))
    }
  }
  return parts.join(" ")
}

function buildItems(menuName, ctx, t, paths) {
  var menu = String(menuName || "")
  var state = ctx || {}
  var active = state.active || null
  var snapshotReady = state.snapshotReady === true
  var addr = (active && sanitizeAddress(active.address)) ? sanitizeAddress(active.address) : ""
  var hasActive = addr !== "" || (!snapshotReady && state.hasFallbackActive === true)
  var activePid = (active && addr !== "") ? sanitizePid(active.pid) : 0
  var fallbackFinder = t("finder")
  var appName = (active && addr !== "")
    ? prettyAppName(active.class, active.title, fallbackFinder)
    : (state.fallbackAppName || fallbackFinder)

  var snapBin = (paths && paths.snapBin) ? String(paths.snapBin) : "macos-window-snap"
  var dockOff = state.dockOff === true
  var hasMC = state.hasMissionControl !== false
  var isFullscreen = !!(active && active.fullscreen)
  var isFloating = !!(active && active.floating)
  var isPinned = !!(active && active.pinned)
  var appWinCount = Math.max(0, Number(state.appWindowCount || 0))
  var otherVisCount = Math.max(0, Number(state.otherVisibleCount || 0))
  var minCount = Math.max(0, Number(state.minimizedForWorkspaceCount || state.minimizedCount || 0))
  var wsVisCount = Math.max(0, Number(state.workspaceVisibleCount || 0))
  var activeSlot = Math.max(1, Number(state.activeWorkspaceSlot || 1))
  var nextSlot = Math.max(1, Number(state.nextSpaceSlot || ((activeSlot % 10) + 1)))
  var recording = state.recording === true
  var layoutName = layoutDisplayName(state.layout, t)

  if (menu === "app") {
    var appItems = []
    if (hasMC) {
      if (hasActive) {
        appItems.push({
          kind: "item",
          id: "appExpose",
          icon: "rectangle-3-offgrid-fill",
          label: t("showAllWindows"),
          shortcut: "⌃❖F3",
          badge: appWinCount > 1 ? String(appWinCount) : "",
          enabled: true,
          delayMode: "overlay",
          cmd: "omarchy-shell -q shell toggle nomanbinbasheer.macos-mission-control '{\"mode\":\"expose\"}'"
        })
      } else {
        appItems.push({
          kind: "item",
          id: "missionControl",
          icon: "rectangle-3-offgrid-fill",
          label: t("missionControl"),
          shortcut: "❖F3",
          enabled: true,
          delayMode: "overlay",
          cmd: "omarchy-shell -q shell toggle nomanbinbasheer.macos-mission-control '{\"mode\":\"mission\"}'"
        })
      }
      appItems.push({ kind: "sep" })
    }

    appItems.push({
      kind: "item",
      id: "hideApp",
      icon: "minus-circle-fill",
      label: format1(t("hideApp"), appName),
      shortcut: "❖M",
      enabled: hasActive && !dockOff,
      delayMode: "instant",
      cmd: snapCmd(snapBin, ["hide-app", addr])
    })
    appItems.push({
      kind: "item",
      id: "hideOthers",
      icon: "layers-fill",
      label: t("hideOthers"),
      shortcut: "",
      enabled: hasActive && !dockOff && otherVisCount > 0,
      delayMode: "instant",
      cmd: snapCmd(snapBin, ["hide-others", addr])
    })
    appItems.push({
      kind: "item",
      id: "showAll",
      icon: "square-stack-3d-up-fill",
      label: t("showAll"),
      shortcut: "",
      badge: minCount > 0 ? String(minCount) : "",
      enabled: minCount > 0,
      delayMode: "instant",
      cmd: snapCmd(snapBin, ["show-all"])
    })
    appItems.push({ kind: "sep" })
    appItems.push({
      kind: "item",
      id: "quitApp",
      icon: "xmark",
      label: format1(t("quitApp"), appName),
      shortcut: "",
      badge: appWinCount > 1 ? String(appWinCount) : "",
      enabled: hasActive,
      delayMode: "instant",
      cmd: snapCmd(snapBin, ["quit-app", addr])
    })
    appItems.push({
      kind: "item",
      id: "forceQuitApp",
      icon: "xmark-octagon",
      label: format1(t("forceQuitApp"), appName),
      shortcut: "",
      destructive: true,
      enabled: hasActive,
      delayMode: "instant",
      cmd: snapCmd(snapBin, ["force-quit", addr])
    })
    return appItems
  }

  if (menu === "file") {
    var terminalCmd = activePid > 0
      ? ("omarchy-launch-terminal --pid=" + activePid)
      : "omarchy-launch-terminal"
    var finderCmd = "if command -v tahoe-finder >/dev/null 2>&1; then exec setsid uwsm-app -- tahoe-finder; else exec omarchy-launch-files; fi"

    var fileItems = [
      {
        kind: "item",
        id: "newTerminal",
        icon: "chevron-left-slash-chevron-right",
        label: t("newTerminal"),
        shortcut: "❖⏎",
        enabled: true,
        delayMode: "instant",
        cmd: terminalCmd
      },
      {
        kind: "item",
        id: "newBrowser",
        icon: "globe",
        label: t("newBrowser"),
        shortcut: "⇧❖B",
        enabled: true,
        delayMode: "instant",
        cmd: "omarchy-launch-browser"
      },
      {
        kind: "item",
        id: "newPrivateBrowser",
        icon: "lock-shield-fill",
        label: t("newPrivateBrowser"),
        shortcut: "⇧⌥❖B",
        enabled: true,
        delayMode: "instant",
        cmd: "omarchy-launch-browser --private"
      },
      {
        kind: "item",
        id: "openFiles",
        icon: "compass-fill",
        label: t("openFiles"),
        shortcut: "⇧❖F",
        enabled: true,
        delayMode: "instant",
        cmd: finderCmd
      },
      {
        kind: "item",
        id: "openEditor",
        icon: "pencil",
        label: t("openEditor"),
        shortcut: "⇧❖N",
        enabled: true,
        delayMode: "instant",
        cmd: "omarchy-launch-editor"
      },
      { kind: "sep" },
      {
        kind: "item",
        id: "screenshot",
        icon: "camera-viewfinder",
        label: t("screenshot"),
        shortcut: "Print",
        enabled: true,
        delayMode: "capture",
        cmd: "omarchy-capture-screenshot"
      },
      {
        kind: "item",
        id: "captureText",
        icon: "textformat",
        label: t("captureText"),
        shortcut: "⌃❖Print",
        enabled: true,
        delayMode: "capture",
        cmd: "omarchy-capture-text"
      },
      recording ? {
        kind: "item",
        id: "stopRecording",
        icon: "videocam-fill",
        label: t("stopRecording"),
        shortcut: "⌥Print",
        recordingDot: true,
        enabled: true,
        delayMode: "instant",
        cmd: "omarchy-capture-screenrecording --stop-recording"
      } : {
        kind: "item",
        id: "recordScreen",
        icon: "videocam-fill",
        label: t("recordScreen"),
        shortcut: "⌥Print",
        enabled: true,
        delayMode: "overlay",
        cmd: "omarchy-shell -q shell summon omarchy.menu '{\"menu\":\"trigger.capture.screenrecord\"}'"
      },
      {
        kind: "item",
        id: "colorPicker",
        icon: "drop-fill",
        label: t("colorPicker"),
        shortcut: "❖Print",
        enabled: true,
        delayMode: "capture",
        cmd: "pkill hyprpicker || hyprpicker -a"
      },
      { kind: "sep" },
      {
        kind: "item",
        id: "clipboard",
        icon: "doc-on-clipboard-fill",
        label: t("clipboard"),
        shortcut: "⌃❖V",
        enabled: true,
        delayMode: "overlay",
        cmd: "omarchy-shell -q shell summon omarchy.clipboard '{}'"
      },
      {
        kind: "item",
        id: "emojis",
        icon: "smiley-fill",
        label: t("emojis"),
        shortcut: "⌃❖E",
        enabled: true,
        delayMode: "overlay",
        cmd: "omarchy-shell -q shell summon omarchy.emojis '{}'"
      },
      { kind: "sep" },
      {
        kind: "item",
        id: "closeWindow",
        icon: "xmark",
        label: t("closeWindow"),
        shortcut: "❖W",
        enabled: hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["close", addr])
      }
    ]
    return fileItems
  }

  if (menu === "window") {
    var winItems = [
      {
        kind: "item",
        id: "minimize",
        icon: "minus-circle-fill",
        label: t("minimize"),
        shortcut: "❖M",
        enabled: hasActive && !dockOff,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["minimize", addr])
      },
      {
        kind: "item",
        id: "zoomWindow",
        icon: "macwindow",
        label: t("zoomWindow"),
        shortcut: "⌃⌥↑",
        enabled: hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["zoom", addr])
      },
      {
        kind: "item",
        id: "centerWindow",
        icon: "rectangle-on-rectangle",
        label: t("centerWindow"),
        shortcut: "⌃⌥C",
        enabled: hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["center", addr])
      },
      { kind: "sep" },
      { kind: "header", label: t("sectionMoveResize") },
      {
        kind: "item",
        id: "tileLeft",
        icon: "sidebar-left",
        label: t("tileLeft"),
        shortcut: "⌃⌥←",
        enabled: hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["left", addr])
      },
      {
        kind: "item",
        id: "tileRight",
        icon: "sidebar-left",
        iconFlipX: true,
        label: t("tileRight"),
        shortcut: "⌃⌥→",
        enabled: hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["right", addr])
      },
      {
        kind: "item",
        id: "tileTop",
        icon: "rectangle-dock",
        iconFlipY: true,
        label: t("tileTop"),
        shortcut: "",
        enabled: hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["top", addr])
      },
      {
        kind: "item",
        id: "tileBottom",
        icon: "rectangle-dock",
        label: t("tileBottom"),
        shortcut: "",
        enabled: hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["bottom", addr])
      },
      {
        kind: "item",
        id: "tilePair",
        icon: "square-grid-2x2-fill",
        label: t("tilePair"),
        shortcut: "⌃⌥P",
        enabled: wsVisCount >= 1 || hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["pair"])
      },
      { kind: "sep" },
      {
        kind: "item",
        id: "fullscreen",
        icon: "square-arrow-up-fill",
        label: isFullscreen ? t("exitFullscreen") : t("enterFullscreen"),
        shortcut: "❖F",
        checked: isFullscreen,
        enabled: hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["fullscreen", addr])
      },
      {
        kind: "item",
        id: "toggleFloat",
        icon: "layers-fill",
        label: t("floatingWindow"),
        shortcut: "❖T",
        checked: isFloating,
        enabled: hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["float", addr])
      },
      {
        kind: "item",
        id: "keepOnTop",
        icon: "plus-circle-fill",
        label: t("keepOnTop"),
        shortcut: "❖O",
        checked: isPinned,
        enabled: hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["pin", addr])
      },
      {
        kind: "item",
        id: "moveNextSpace",
        icon: "arrow-right-square-fill",
        label: format1(t("moveToSpace"), String(nextSlot)),
        shortcut: "",
        enabled: hasActive,
        delayMode: "instant",
        cmd: snapCmd(snapBin, ["move-space", "next", addr])
      },
      {
        kind: "item",
        id: "cycleLayout",
        icon: "arrow-2-circlepath",
        label: format1(t("spaceLayout"), layoutName),
        shortcut: "❖L",
        enabled: true,
        delayMode: "instant",
        cmd: "omarchy-hyprland-workspace-layout-toggle"
      },
      { kind: "sep" }
    ]

    if (hasMC) {
      winItems.push({
        kind: "item",
        id: "missionControl",
        icon: "rectangle-3-offgrid-fill",
        label: t("missionControl"),
        shortcut: "❖F3",
        enabled: true,
        delayMode: "overlay",
        cmd: "omarchy-shell -q shell toggle nomanbinbasheer.macos-mission-control '{\"mode\":\"mission\"}'"
      })
    }

    winItems.push({
      kind: "item",
      id: "bringAllFront",
      icon: "square-stack-3d-up-fill",
      label: t("bringAllFront"),
      shortcut: "",
      enabled: hasActive,
      delayMode: "instant",
      cmd: snapCmd(snapBin, ["bring-all-front", addr])
    })

    var windows = Array.isArray(state.windows) ? state.windows : []
    var listed = windows.slice(0, 6)
    if (listed.length > 0) {
      winItems.push({ kind: "sep" })
      winItems.push({ kind: "header", label: t("sectionOpenWindows") })
      for (var w = 0; w < listed.length; w++) {
        var entry = listed[w]
        var wAddr = sanitizeAddress(entry && entry.address)
        if (!wAddr) continue
        var meta = ""
        if (entry.minimized) {
          meta = t("minimizedBadge")
        } else if (entry.workspaceSlot && Number(entry.workspaceSlot) !== activeSlot) {
          meta = format1(t("spaceBadge"), String(entry.workspaceSlot))
        }
        winItems.push({
          kind: "item",
          id: "win-" + wAddr,
          isWindowRow: true,
          windowFocused: entry.focused === true,
          windowMinimized: entry.minimized === true,
          label: windowRowLabel(entry, fallbackFinder),
          shortcut: meta,
          enabled: true,
          delayMode: "instant",
          cmd: snapCmd(snapBin, ["focus", wAddr])
        })
      }
    }

    return winItems
  }

  return []
}

function nextSelectableIndex(items, currentIndex, delta) {
  if (!Array.isArray(items) || items.length === 0) return -1
  var total = items.length
  var idx = currentIndex
  if (idx < 0 || idx >= total) {
    idx = delta >= 0 ? -1 : total
  }
  for (var i = 0; i < total; i++) {
    idx = (idx + delta + total) % total
    var it = items[idx]
    if (it && it.kind === "item" && it.enabled !== false) return idx
  }
  return -1
}

if (typeof module !== "undefined") {
  module.exports = {
    KNOWN_APPS: KNOWN_APPS,
    shellQuote: shellQuote,
    sanitizeAddress: sanitizeAddress,
    sanitizePid: sanitizePid,
    clampText: clampText,
    format1: format1,
    prettyAppName: prettyAppName,
    layoutDisplayName: layoutDisplayName,
    windowRowLabel: windowRowLabel,
    snapCmd: snapCmd,
    buildItems: buildItems,
    nextSelectableIndex: nextSelectableIndex
  }
}
