// Maps Omarchy & system notification sources to authentic macOS 26 Tahoe
// gradient squircles + SF Symbols, and decides when a sender's image is a
// right-side rich media attachment (screenshots, screen recordings) vs. a
// leading app/contact icon.
.pragma library

function lower(v) { return String(v || "").toLowerCase() }

// Returns true when `sentUrl` should render as a macOS right-side media
// preview thumbnail (44x44 rounded square) while the left 38x38 slot displays
// the app squircle (e.g. Screenshot camera or Screen Recording badge).
function isMediaAttachment(row, sentUrl) {
  if (!sentUrl) return false
  var app = lower(row && row.app)
  var summary = lower(row && row.summary)
  var img = lower(row && row.image)
  var glyph = String((row && row.glyph) || "")

  if (app === "omasnap" || glyph === "\uf030") return true
  if (summary.indexOf("screenshot") >= 0) return true
  if (summary.indexOf("recording") >= 0 && (img.indexOf("video") >= 0 || img.indexOf("record") >= 0 || img.indexOf("thumb") >= 0 || img.indexOf(".png") >= 0 || img.indexOf(".jpg") >= 0))
    return true
  if (img.indexOf("/screenshots/") >= 0 || img.indexOf("screenshot-") >= 0) return true
  return false
}

// Resolves a bespoke Apple macOS 26 Tahoe squircle descriptor:
//   { svg: "<filename>.svg", top: "#...", bottom: "#...", scale: 0.56 }
// Returns null if a real desktop app/site icon should be preferred first.
function resolve(row) {
  row = row || {}
  var app = lower(row.app)
  var source = lower(row.source)
  var appIcon = lower(row.appIcon)
  var summary = lower(row.summary)
  var body = lower(row.body)
  var glyph = String(row.glyph || "")
  var urgency = Number(row.urgency)
  var text = summary + " " + body

  // 1. Screenshot (omasnap)
  if (app === "omasnap" || glyph === "\uf030" || summary.indexOf("screenshot") >= 0) {
    return { svg: "camera-viewfinder.svg", top: "#637288", bottom: "#374152", scale: 0.58 }
  }

  // 2. Screen Recording / Webcam
  if (summary.indexOf("recording") >= 0 || summary.indexOf("webcam") >= 0 || appIcon.indexOf("camera-video") >= 0) {
    return { svg: "videocam-fill.svg", top: "#FF5147", bottom: "#C81D18", scale: 0.56 }
  }

  // 3. QR Code Capture
  if (glyph === "\u{f0432}" || summary.indexOf("qr ") >= 0 || summary.indexOf("qr code") >= 0) {
    return { svg: "qrcode.svg", top: "#6866F2", bottom: "#3D3BBF", scale: 0.56 }
  }

  // 4. OCR / Text Capture
  if (glyph === "\u{f0d11}" || summary.indexOf("text copied") >= 0) {
    return { svg: "doc-text-fill.svg", top: "#38BDF8", bottom: "#0A84FF", scale: 0.54 }
  }

  // 5. Clipboard / URL Copied
  if (glyph === "\u{f0147}" || glyph === "\u{f014d}" || summary.indexOf("clipboard") >= 0 || summary.indexOf("url copied") >= 0) {
    return { svg: "doc-on-clipboard-fill.svg", top: "#38B6FF", bottom: "#007AFF", scale: 0.54 }
  }

  // 6. Reminders
  if (glyph === "\u{f088c}" || summary.indexOf("reminder") >= 0) {
    return { svg: "bell-fill.svg", top: "#FFB340", bottom: "#E67600", scale: 0.54 }
  }

  // 7. Battery Low / Power Caution
  if (appIcon.indexOf("battery-caution") >= 0 || appIcon.indexOf("battery-low") >= 0
      || glyph === "\u{f140b}" || summary.indexOf("recharge") >= 0 || summary.indexOf("low battery") >= 0) {
    return { svg: "bolt-fill.svg", top: "#FF9F0A", bottom: "#FF3B30", scale: 0.56 }
  }

  // 8. Battery Status
  if (glyph === "\u{f0079}" || appIcon.indexOf("battery") >= 0 || summary.indexOf("battery") >= 0) {
    return { svg: "bolt-circle-fill.svg", top: "#34C759", bottom: "#1E8E3E", scale: 0.58 }
  }

  // 9. Coding Agents / AI
  if (app === "omarchy agents" || glyph === "\u{f06a9}" || summary.indexOf("agent") >= 0) {
    return { svg: "sparkles.svg", top: "#8165FF", bottom: "#BF5AF2", scale: 0.58 }
  }

  // 10. Tailscale / Network / Captive Portal / Wi-Fi
  if (glyph === "\u{e90f}" || glyph === "\u{f048a}" || summary.indexOf("tailscale") >= 0
      || summary.indexOf("exit node") >= 0 || summary.indexOf("wi-fi") >= 0 || summary.indexOf("wifi") >= 0) {
    return { svg: "antenna-radiowaves-left-right.svg", top: "#2997FF", bottom: "#0055D4", scale: 0.56 }
  }

  // 11. Downloads (yt-dlp / file transfers)
  if (glyph === "\u{f012c}" || (summary.indexOf("download") >= 0 && urgency !== 2)) {
    return { svg: "arrow-down-circle-fill.svg", top: "#32ADE6", bottom: "#0A84FF", scale: 0.58 }
  }

  // 12. Crash / Failure / Critical System Alert (anonymous or system)
  if (glyph === "\u{f0156}" || summary.indexOf("crash") >= 0 || summary.indexOf("failed") >= 0
      || (urgency === 2 && (app === "omarchy-action" || app === "notify-send" || !app))) {
    return { svg: "xmark-octagon.svg", top: "#FF453A", bottom: "#C41E1A", scale: 0.56 }
  }

  // 13. Verification / 2FA Code (when anonymous)
  if ((row.code || row.codes) && (app === "omarchy-action" || app === "notify-send" || !app)) {
    return { svg: "key-fill.svg", top: "#FFB340", bottom: "#D97706", scale: 0.54 }
  }

  // 14. Clock / Time / Timezone / World Clock
  if (glyph === "\uf43a" || glyph === "\u{f00f0}" || summary.indexOf("timezone") >= 0 || summary.indexOf("clock") >= 0) {
    return { svg: "clock-fill.svg", top: "#484D5C", bottom: "#262933", scale: 0.58 }
  }

  // 15. Weather
  if (summary.indexOf("weather") >= 0 || text.indexOf("°c") >= 0 || text.indexOf("°f") >= 0) {
    return { svg: "cloud-sun-fill.svg", top: "#3BA9FF", bottom: "#0066CC", scale: 0.60 }
  }

  // 16. Appearance / Theme / Font / Background / Animations
  if (glyph === "\u{f05d8}" || summary.indexOf("theme") >= 0 || summary.indexOf("background") >= 0
      || summary.indexOf("font") >= 0 || summary.indexOf("animation") >= 0) {
    return { svg: "paintbrush-fill.svg", top: "#BF5AF2", bottom: "#6D4AFF", scale: 0.54 }
  }

  // 17. Lock / Sleep / Suspend / Screensaver / Do Not Disturb
  if (glyph === "\u{f033e}" || summary.indexOf("lock") >= 0 || summary.indexOf("sudo") >= 0) {
    return { svg: "lock-fill.svg", top: "#6361F0", bottom: "#3634A3", scale: 0.54 }
  }
  if (glyph === "\u{f1104}" || glyph === "\u{f009a}" || summary.indexOf("screensaver") >= 0
      || summary.indexOf("suspend") >= 0 || summary.indexOf("sleep") >= 0 || summary.indexOf("silenced") >= 0) {
    return { svg: "moon-stars-fill.svg", top: "#6865F2", bottom: "#3A37AD", scale: 0.54 }
  }

  // 18. Display / Monitor / Window / Layout / Corners
  if (summary.indexOf("monitor") >= 0 || summary.indexOf("display") >= 0 || summary.indexOf("window") >= 0
      || summary.indexOf("layout") >= 0 || summary.indexOf("corner") >= 0) {
    return { svg: "macwindow.svg", top: "#536E8C", bottom: "#2F4054", scale: 0.56 }
  }

  // 19. Plugins / Extensions / Browser / Default App
  if (glyph === "\u{f0431}" || summary.indexOf("plugin") >= 0) {
    return { svg: "puzzlepiece-fill.svg", top: "#30D158", bottom: "#1E8E3E", scale: 0.56 }
  }
  if (glyph === "\u{f059f}" || summary.indexOf("browser") >= 0) {
    return { svg: "globe.svg", top: "#2997FF", bottom: "#0055CC", scale: 0.56 }
  }

  // 20. Snapshot / Boot / System / Update
  if (glyph === "\u{f006f}" || glyph === "\u{f02ca}" || summary.indexOf("snapshot") >= 0
      || summary.indexOf("update") >= 0 || summary.indexOf("kernel") >= 0) {
    return { svg: "gear.svg", top: "#6B7280", bottom: "#3D424D", scale: 0.58 }
  }

  // 21. Default fallback for anonymous/system Omarchy toasts (omarchy-action, notify-send)
  if (app === "omarchy-action" || app === "notify-send" || !app || !source) {
    return { svg: "omarchy-apple-bar.svg", top: "#545C6E", bottom: "#303542", scale: 0.54 }
  }

  return null
}

// Formats macOS-authentic relative timestamps:
//   < 60s   -> "now"
//   < 3600s -> "<n>m ago"
//   sameDay -> "h:mm AP" (or locale short time)
//   yest    -> "Yesterday"
//   else    -> "ddd"
function formatTimestamp(tsSec, nowMs, locale, i18n) {
  var t = Number(tsSec || 0) * 1000
  if (!t) return "now"
  var s = Math.max(0, (nowMs - t) / 1000)
  if (s < 60) return "now"
  if (s < 3600) {
    var mins = Math.max(1, Math.floor(s / 60))
    return i18n ? i18n.t("notifications.minutesAgo").arg(i18n.formatNumber(mins)) : (mins + "m ago")
  }
  var then = new Date(t)
  var sameDay = new Date(nowMs).toDateString() === then.toDateString()
  if (sameDay) return locale.toString(then, "h:mm AP")
  var yest = new Date(nowMs - 86400000).toDateString() === then.toDateString()
  if (yest) return i18n ? i18n.t("notifications.yesterday") : "Yesterday"
  return locale.toString(then, "ddd")
}
