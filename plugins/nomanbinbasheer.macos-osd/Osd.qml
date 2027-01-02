import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "OsdModel.js" as OsdModel

// The volume, brightness and status overlay, drawn as macOS 27 does: a Liquid
// Glass capsule under the menu bar icon it belongs to. It answers to
// omarchy.osd, so Omarchy's keys and scripts reach it unchanged.
Item {
  id: root

  property var shell: null

  property bool opened: false
  property string role: "sound"
  property string symbol: "speaker"
  property string glyph: ""
  property int waves: 0
  property bool hasProgress: true
  property real fraction: 0
  property string message: ""
  property bool wide: false
  property int duration: 1200

  readonly property color popupBg: Commons.Color.popups.background
  readonly property bool isDark: (popupBg.r * 0.299 + popupBg.g * 0.587 + popupBg.b * 0.114) < 0.5

  function show(iconName, rawMessage, rawValue, rawMax, rawDuration, audioSink) {
    var port = audioSink ? PulseAudio.ports[audioSink] : PulseAudio.defaultPort
    var next = OsdModel.stateForShow(iconName, rawMessage, rawValue, rawMax, rawDuration, !!(port && port.headphones))
    // Before opening, so a fresh overlay starts at its level and only later
    // changes move the bar.
    role = next.role
    symbol = next.symbol
    glyph = next.glyph
    waves = next.waves
    hasProgress = next.hasProgress
    fraction = next.fraction
    message = next.message
    wide = next.wide
    duration = next.duration
    findIcon()
    opened = true
    if (duration > 0) hideTimer.restart()
    else hideTimer.stop()
  }

  function open(payloadJson) {
    try {
      var p = JSON.parse(payloadJson || "{}")
      show(p.icon || "", p.message || "", p.value === undefined ? "" : String(p.value), p.max === undefined ? "100" : String(p.max), p.duration === undefined ? "1200" : String(p.duration), p.audioSink)
      return true
    } catch (e) {
      return false
    }
  }

  function close() { opened = false }

  Timer {
    id: hideTimer
    interval: root.duration
    onTriggered: root.opened = false
  }

  ShellIpc {
    target: "osd"
    function show(payloadJson: string): string {
      return root.open(payloadJson) ? "ok" : "invalid payload: " + payloadJson
    }
    function close(): string { root.close(); return "ok" }
    function state(): string { return root.opened ? "open" : "closed" }
    function ping(): string { return "ok" }
  }

  // ------------------------------------------------------ the icon above it
  //
  // The Sound and Control Center icons each leave their center in a small file
  // per screen, as a plugin can't see another's widgets. Control Center stands
  // in for an icon that isn't on the bar.
  readonly property var bar: shell && shell.bar ? shell.bar : null
  readonly property bool underBar: !bar || (bar.position === "top" && !bar.barHidden)
  readonly property var iconWidgets: ({
    "sound": "nomanbinbasheer.macos-sound",
    "control-center": "nomanbinbasheer.macos-control-center"
  })
  property real iconX: 0

  function iconOnBar(which) {
    var config = shell ? shell.barConfig : null
    return !config || JSON.stringify(config).indexOf('"' + iconWidgets[which] + '"') !== -1
  }

  function readIcon(which) {
    if (!iconOnBar(which)) return 0
    iconFile.path = (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/omarchy-macos-icon-" + which + "-" + panel.screenName
    iconFile.failed = false
    iconFile.reload()
    iconFile.waitForJob()
    var x = iconFile.failed ? NaN : parseFloat(iconFile.text())
    return x > 0 ? x : 0
  }

  function findIcon() {
    iconX = underBar && panel.screenName !== "" ? (readIcon(role) || readIcon("control-center")) : 0
  }

  FileView {
    id: iconFile
    property bool failed: false
    blockLoading: true
    printErrors: false
    onLoadFailed: failed = true
  }

  // ------------------------------------------------------------------- font
  property string fontDir: ""
  Process {
    running: true
    command: ["sh", "-c", 'for d in macos-lock macos-airpods; do f="${XDG_DATA_HOME:-$HOME/.local/share}/$d/fonts"; if [ -f "$f/SF-Pro-Text-Semibold.otf" ]; then printf %s "$f"; exit; fi; done']
    stdout: StdioCollector { onStreamFinished: root.fontDir = String(text || "") }
  }
  FontLoader { id: sfText; source: root.fontDir !== "" ? "file://" + root.fontDir + "/SF-Pro-Text-Semibold.otf" : "" }

  OverlayWindow {
    id: panel
    // Stays mapped until the fade out is over.
    shown: root.opened || hud.opacity > 0.01
    shownKeyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "omarchy-osd"
    // Only to look at: clicks go to whatever is below.
    mask: Region {}

    // Known once the compositor has placed the overlay on the focused screen,
    // which is before anything is drawn.
    readonly property string screenName: targetScreen ? String(targetScreen.name) : ""
    onScreenNameChanged: if (screenName !== "") root.findIcon()

    readonly property real barHeight: {
      if (!root.bar || !root.underBar) return 0
      var sizes = root.bar.barSizes
      return Math.max(0, Number(sizes && sizes[screenName]) || root.bar.barSize || 0)
    }

    Hud {
      id: hud
      LayoutMirroring.enabled: Commons.I18n.rightToLeft
      LayoutMirroring.childrenInherit: true
      isDark: root.isDark
      symbol: root.symbol
      glyph: root.glyph
      waves: root.waves
      hasProgress: root.hasProgress
      fraction: root.fraction
      message: root.message
      wide: root.wide
      animated: root.opened
      fontFamily: sfText.status === FontLoader.Ready ? sfText.name : "Adwaita Sans"
      pixelRatio: panel.devicePixelRatio

      x: snap(OsdModel.capsuleX(root.iconX, width, panel.width, 12))
      y: snap(panel.barHeight + 10)

      readonly property bool up: root.opened && panel.contentRevealed
      transformOrigin: Item.Top
      opacity: up ? 1 : 0
      scale: up ? 1 : 0.97
      Behavior on opacity { NumberAnimation { duration: Style.duration(hud.up ? 110 : 180); easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: Style.duration(hud.up ? 160 : 180); easing.type: Easing.OutCubic } }
    }
  }
}
