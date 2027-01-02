// What the overlay shows for a payload from omarchy-osd or the shell. The
// payload is Omarchy's own (icon, message, value, max, duration); only the
// look is different, so every key and script that shows an OSD keeps working.

var SEGMENTS = 16

function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value))
}

// Icon names Omarchy sends, and the glyphs it passes straight through.
var symbols = {
  "microphone": "mic", "mic": "mic",
  "microphone-muted": "mic-slash", "microphone-off": "mic-slash", "mic-muted": "mic-slash", "mic-off": "mic-slash",
  "keyboard": "keyboard",
  "brightness": "sun", "display": "sun",
  "touchpad": "touch", "touch": "hand", "touchscreen": "hand",
  "reboot": "restart", "restart": "restart",
  "shutdown": "power", "power": "power", "poweroff": "power",
  "logout": "logout", "sign-out": "logout", "leave": "logout",
  "media": "music", "player": "music", "media-source": "music", "player-source": "music",
  "media-play": "play", "player-play": "play",
  "media-pause": "pause", "player-pause": "pause",
  "media-next": "next", "player-next": "next",
  "media-previous": "previous", "player-previous": "previous",
  "\u{F14DE}": "launch",
  "\u{F01DA}": "download"
}

function isMuted(name) {
  return name === "volume-muted" || name === "volume-mute" || name === "muted" || name === "mute"
}

function isVolume(name) {
  return name === "volume" || name === "volume-low" || name === "volume-medium" || name === "volume-high"
}

// Sound waves beside the speaker: one, two or three, a third of the range each.
function wavesFor(name, percent) {
  if (percent >= 0) return percent === 0 ? 0 : percent <= 33 ? 1 : percent <= 66 ? 2 : 3
  return name === "volume-low" ? 1 : name === "volume-medium" ? 2 : 3
}

// The menu bar icon the overlay hangs under.
function roleFor(name) {
  return isMuted(name) || isVolume(name) || /^(mic|media|player)/.test(name) ? "sound" : "control-center"
}

function stateForShow(iconName, rawMessage, rawValue, rawMax, rawDuration, headphones) {
  var name = String(iconName || "").toLowerCase()
  var message = String(rawMessage || "")
  var maxValue = Math.max(1, parseInt(rawMax || "100", 10) || 100)
  var parsedValue = parseInt(rawValue, 10)
  var hasProgress = message === "" && !isNaN(parsedValue)
  var fraction = hasProgress ? clamp(parsedValue, 0, maxValue) / maxValue : 0
  var percent = hasProgress ? Math.round(fraction * 100) : -1
  var duration = parseInt(rawDuration || "1200", 10)

  var symbol = symbols[name] || ""
  if (isMuted(name)) symbol = "speaker-slash"
  else if (isVolume(name)) symbol = headphones ? "headphones" : "speaker"
  else if (name === "" && hasProgress) symbol = "speaker"

  return {
    role: name === "" && hasProgress ? "sound" : roleFor(name),
    symbol: symbol,
    // An icon with no symbol here is a Nerd Font glyph, drawn as it came.
    glyph: symbol === "" ? String(iconName || "") : "",
    waves: wavesFor(name, percent),
    hasProgress: hasProgress,
    // A muted Mac shows an empty bar, whatever volume it will come back to.
    fraction: isMuted(name) ? 0 : fraction,
    message: message,
    wide: /^(media|player)/.test(name),
    duration: isNaN(duration) ? 1200 : Math.max(0, duration)
  }
}

// How full one segment is. Omarchy's keys move 5% and a segment is 6.25%, so a
// press can end inside one.
function segmentFill(fraction, index) {
  return clamp(fraction * SEGMENTS - index, 0, 1)
}

// Left edge of a capsule centered under its icon, kept on the screen. With no
// icon to hang from it sits in the top-right corner.
function capsuleX(anchorX, width, screenWidth, margin) {
  var right = screenWidth - width - margin
  return anchorX > 0 ? Math.max(margin, Math.min(right, anchorX - width / 2)) : Math.max(margin, right)
}

if (typeof module !== "undefined") {
  module.exports = {
    SEGMENTS: SEGMENTS, symbols: symbols, stateForShow: stateForShow,
    segmentFill: segmentFill, capsuleX: capsuleX, wavesFor: wavesFor
  }
}
