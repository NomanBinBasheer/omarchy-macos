import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// macOS AirPods menu bar item: the macOS 27 Sound menu in dark mode.
//
// Data comes from macos-airpodsd (~/.config/omarchy/bin/macos-airpodsd), which
// writes $XDG_RUNTIME_DIR/macos-airpods/state.json and takes commands on the
// session bus as org.omarchy.MacosAirPods1. Everything read from that file is
// treated as untrusted text: plain-text sinks only, bounded strings.
//
// Type and symbols come from Apple's SF Pro Text when it is installed in
// ~/.local/share/macos-airpods/fonts (loaded into the shell only, not
// fontconfig); without it the menu falls back to Adwaita Sans and SVG icons.
// Measurements in pt follow Apple's macOS 27 Sound menu illustration.
BarWidget {
  id: root
  moduleName: "nomanbinbasheer.macos-airpods"

  // ---------------------------------------------------------------- state
  property var st: null
  property real lastSeq: -1
  property bool fileOk: false
  property bool popupOpen: false
  property bool expanded: true
  property bool alertShown: false
  property string alertKind: "connected"
  property string pendingMode: ""
  property int pendingStrength: -1
  property int pendingAwareness: -1      // -1 none, 0 off, 1 on
  property real anchorX: 0

  readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ""
  readonly property string statePath: runtimeDir ? runtimeDir + "/macos-airpods/state.json" : ""

  readonly property bool connected: !!(st && st.connected === true)
  readonly property string deviceName: connected ? clip(st.name || st.modelName || "AirPods", 64) : ""
  readonly property string deviceMac: connected ? clip(st.address, 17) : ""
  readonly property string modelName: connected ? clip(st.modelName, 32) : ""
  readonly property var leftCell: cell("left")
  readonly property var rightCell: cell("right")
  readonly property var singleCell: cell("single")
  readonly property int lowest: (connected && typeof st.lowest === "number") ? Math.max(0, Math.min(100, Math.round(st.lowest))) : -1
  readonly property bool budsCharging: {
    var cells = [leftCell, rightCell, singleCell]
    var any = false
    for (var i = 0; i < cells.length; i++) {
      if (!cells[i]) continue
      if (!cells[i].charging) return false
      any = true
    }
    return any
  }
  readonly property bool aapReady: connected && st.aap === "open"
  readonly property string reportedMode: (connected && typeof st.listeningMode === "string") ? st.listeningMode : ""
  readonly property string listeningMode: pendingMode !== "" ? pendingMode : reportedMode
  readonly property bool allowOff: connected && st.allowOff === true
  readonly property int adaptiveStrength: pendingStrength >= 0 ? pendingStrength
    : ((connected && typeof st.adaptiveStrength === "number") ? Math.max(0, Math.min(100, Math.round(st.adaptiveStrength))) : 50)
  // null when the AirPods have not reported it (older firmware, other models)
  readonly property var awareness: pendingAwareness >= 0 ? pendingAwareness === 1
    : ((connected && typeof st.conversationAwareness === "boolean") ? st.conversationAwareness : null)

  function clip(value, max) {
    var s = String(value === undefined || value === null ? "" : value)
    return s.length > max ? s.slice(0, max) : s
  }

  function cell(name) {
    if (!connected || !st.battery || typeof st.battery !== "object") return null
    var c = st.battery[name]
    if (!c || typeof c.level !== "number") return null
    return { level: Math.max(0, Math.min(100, Math.round(c.level))), charging: c.charging === true }
  }

  function ingest(txt) {
    var s = null
    if (txt) {
      try { s = JSON.parse(txt) } catch (e) { return }   // keep the last good state
      if (!s || typeof s !== "object" || Array.isArray(s)) return
    }
    root.st = s
    if (pendingMode !== "" && s && s.listeningMode === pendingMode) pendingMode = ""
    if (pendingStrength >= 0 && s && s.adaptiveStrength === pendingStrength) pendingStrength = -1
    if (pendingAwareness >= 0 && s && s.conversationAwareness === (pendingAwareness === 1)) pendingAwareness = -1

    var ev = (s && s.event && typeof s.event === "object") ? s.event : null
    var seq = (ev && typeof ev.seq === "number") ? ev.seq : -1
    if (seq !== -1 && seq !== lastSeq) {
      lastSeq = seq
      // Only an event from the last few seconds: a shell restart must not replay it.
      var fresh = typeof ev.at === "number" && Math.abs(Date.now() - ev.at) < 6000
      if (fresh && (ev.kind === "connected" || ev.kind === "low-battery")) showAlert(ev.kind)
    }
    if (!root.connected) {
      alertShown = false
      if (popupOpen) close()
    }
  }

  // --------------------------------------------------------------- daemon
  function daemonCall(method, sig, value) {
    Util.execArgv(["busctl", "--user", "call", "org.omarchy.MacosAirPods1", "/org/omarchy/MacosAirPods1",
                   "org.omarchy.MacosAirPods1", method, sig, String(value)])
  }

  function setMode(mode) {
    if (!aapReady || mode === listeningMode) return
    pendingMode = mode
    pendingTimer.restart()
    daemonCall("SetListeningMode", "s", mode)
  }

  function setStrength(level) {
    if (!aapReady) return
    var v = Math.max(0, Math.min(100, Math.round(level)))
    pendingStrength = v
    pendingTimer.restart()
    daemonCall("SetAdaptiveStrength", "u", v)
  }

  function setAwareness(on) {
    if (!aapReady || awareness === on) return
    pendingAwareness = on ? 1 : 0
    pendingTimer.restart()
    daemonCall("SetConversationAwareness", "b", on ? "true" : "false")
  }

  // The AirPods report the change back; drop the optimistic value if they don't.
  Timer {
    id: pendingTimer
    interval: 3000
    onTriggered: { root.pendingMode = ""; root.pendingStrength = -1; root.pendingAwareness = -1 }
  }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    printErrors: false
    onLoaded: { root.fileOk = true; root.ingest(text()) }
    onLoadFailed: { root.fileOk = false; root.ingest("") }
    onFileChanged: reload()
  }

  // The watch cannot follow a file that does not exist yet (daemon stopped or
  // starting): look again every few seconds until it appears.
  Timer {
    interval: 3000
    repeat: true
    running: !root.fileOk && root.statePath !== ""
    onTriggered: stateFile.reload()
  }

  // ---------------------------------------------------------------- audio
  readonly property var sink: Pipewire.defaultAudioSink
  readonly property real volume: sink && sink.audio ? Math.max(0, Math.min(1, sink.audio.volume)) : 0
  readonly property string macKey: deviceMac.replace(/:/g, "_")

  PwObjectTracker { objects: root.sink ? [root.sink] : [] }

  function isAirPodsNode(n) {
    return !!(n && macKey !== "" && String(n.name || "").indexOf(macKey) !== -1)
  }

  readonly property var airpodsSink: {
    var nodes = Pipewire.nodes ? Pipewire.nodes.values : []
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i]
      if (n && n.isSink && !n.isStream && n.audio && isAirPodsNode(n)) return n
    }
    return null
  }

  // macOS lists the built-in speakers, connected devices and, with an external
  // display attached, its audio. HDMI sinks with no display are left out.
  readonly property var otherOutputs: {
    var nodes = Pipewire.nodes ? Pipewire.nodes.values : []
    var external = Quickshell.screens.length > 1
    var out = []
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i]
      if (!n || !n.isSink || n.isStream || !n.audio || isAirPodsNode(n)) continue
      var name = String(n.name || "")
      if (name.indexOf("omarchy_speaker_tuning") === 0) continue
      var isDefault = root.sink && root.sink.id === n.id
      if (!external && !isDefault && /hdmi|displayport/i.test(name + " " + String(n.description || ""))) continue
      out.push(n)
    }
    return out
  }

  function isBuiltIn(n) {
    return /Speaker__sink$/.test(String(n.name || "")) || String(n.nickname || "") === "Speaker"
  }

  function outputName(n) {
    if (isBuiltIn(n)) return strings.t("builtInSpeakers")
    var name = String(n.name || "")
    var nick = String(n.nickname || "").trim()
    var desc = String(n.description || "").trim()
    var raw = nick || desc || name
    raw = raw.replace(/^.*High Definition Audio Controller\s*/i, "").replace(/^Built-in Audio\s*/i, "")
    return clip(raw.trim() || desc || name, 64)
  }

  // SF Symbols: laptopcomputer, display, headphones, hifispeaker.fill
  function outputGlyph(n) {
    var name = String(n.name || "")
    if (isBuiltIn(n)) return 0x1007DB
    if (/hdmi|displayport/i.test(name)) return 0x1008B9
    if (/^bluez_output/.test(name)) return 0x100448
    return 0x10074F
  }

  function outputFallback(n) {
    var name = String(n.name || "")
    if (isBuiltIn(n)) return root.sfDir + "device-laptop.svg"
    if (/hdmi|displayport/i.test(name)) return root.sfDir + "tv.svg"
    return root.sfDir + "speaker-fill.svg"
  }

  function setOutput(n) {
    if (!n) return
    Util.execArgv(["wpctl", "set-default", String(Number(n.id))])
  }

  function setVolume(v) {
    var c = Math.max(0, Math.min(1, v))
    if (sink && sink.audio) {
      if (sink.audio.muted && c > 0) sink.audio.muted = false
      sink.audio.volume = c
    }
  }

  // ---------------------------------------------------------------- shell
  readonly property var barWindow: root.QsWindow.window
  readonly property var barScreen: barWindow ? barWindow.screen : null
  readonly property bool onFocusedScreen: !Hyprland.focusedMonitor || !barScreen
    || Hyprland.focusedMonitor.name === barScreen.name

  function updateAnchor() {
    var w = root.QsWindow.window
    if (!w || !w.contentItem) return
    anchorX = root.mapToItem(w.contentItem, root.width / 2, 0).x
  }

  function showAlert(kind) {
    if (!root.connected || root.popupOpen || !root.onFocusedScreen) return
    alertKind = kind
    updateAnchor()
    alertShown = true
    alertTimer.interval = 4000
    alertTimer.restart()
    Qt.callLater(updateAnchor)
  }

  function openMenu() {
    alertShown = false
    updateAnchor()
    popupOpen = true
  }

  function close() { popupOpen = false }

  Timer {
    id: alertTimer
    interval: 4000
    onTriggered: if (!alertMa.containsMouse) root.alertShown = false
  }

  ShellIpc {
    target: "nomanbinbasheer.macos-airpods"
    function toggle(): void {
      if (root.popupOpen) root.close()
      else if (root.connected) root.openMenu()
    }
    function close(): void { root.close() }
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // ---------------------------------------------------------------- fonts
  readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
  readonly property string fontDir: "file://" + dataHome + "/macos-airpods/fonts/"
  readonly property string fontPath: dataHome + "/macos-airpods/fonts/"
  property bool fontsPresent: false
  // Look before loading, so a machine without the font logs nothing.
  Process {
    command: ["test", "-r", root.fontPath + "SF-Pro-Text-Regular.otf", "-a", "-r", root.fontPath + "SF-Pro-Text-Semibold.otf"]
    running: true
    onExited: function(code) { root.fontsPresent = code === 0 }
  }
  FontLoader { id: sfText; source: root.fontsPresent ? root.fontDir + "SF-Pro-Text-Regular.otf" : "" }
  FontLoader { id: sfTextSemibold; source: root.fontsPresent ? root.fontDir + "SF-Pro-Text-Semibold.otf" : "" }
  readonly property bool sfReady: sfText.status === FontLoader.Ready && sfTextSemibold.status === FontLoader.Ready
  readonly property string uiFont: sfReady ? sfText.name : "Adwaita Sans"

  // Ink bounds of the SF Symbols used, in font units (2048 per em), so each
  // one can be centred exactly: [xMin, yMin, xMax, yMax], regular / semibold.
  readonly property var glyphBounds: ({
    "1051319": [[255, -172, 2689, 1614], [255, -194, 2792, 1637]],   // airpods.pro
    "1050597": [[255, -251, 2243, 1697], [255, -295, 2330, 1741]],   // airpods
    "1052345": [[258, -391, 2317, 1803], [257, -410, 2371, 1834]],   // airpods.max
    "1048965": [[255, -161, 1978, 1548], [255, -176, 2056, 1578]],   // checkmark
    "1048968": [[255, 189, 1992, 1167], [255, 162, 2053, 1210]],     // chevron.down
    "1049249": [[305, -161, 1496, 1603], [317, -183, 1564, 1625]],   // speaker.fill
    "1049257": [[305, -244, 2989, 1688], [317, -299, 3196, 1741]],   // speaker.wave.3.fill
    "1050587": [[255, -93, 3139, 1534], [255, -132, 3245, 1575]],    // laptopcomputer
    "1050809": [[255, -321, 2639, 1694], [255, -356, 2715, 1748]],   // display
    "1050447": [[255, -313, 1788, 1757], [255, -348, 1883, 1791]],   // hifispeaker.fill
    "1049672": [[255, -324, 2291, 1782], [255, -342, 2350, 1805]]    // headphones
  })

  function boundsOf(code, semibold) {
    var b = glyphBounds[String(code)]
    return b ? b[semibold ? 1 : 0] : [0, 0, 2048, 1443]
  }

  readonly property int deviceGlyph: modelName === "AirPods Max" ? 0x100EB9
    : (modelName === "AirPods" ? 0x1007E5 : 0x100AB7)

  // ---------------------------------------------------------------- style
  function pt(v) { return Style.spaceReal(v) }
  readonly property real tracking13: sfReady ? pt(13) * -12 / 2048 : 0   // SF Pro Text trak at 13 pt
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"
  readonly property string assetDir: Qt.resolvedUrl("assets/")

  // macOS dark menu colours, measured from real dark Sound menus (macOS 26
  // Tahoe; Sonoma for the expanded AirPods band). Vibrant menu text renders
  // brighter than the plain labelColor 0.85 / secondaryLabelColor 0.55.
  readonly property color labelColor: Qt.rgba(1, 1, 1, 0.91)
  readonly property color secondaryLabel: Qt.rgba(1, 1, 1, 0.68)
  readonly property color tertiaryLabel: Qt.rgba(1, 1, 1, 0.25)
  readonly property color separatorColor: Qt.rgba(1, 1, 1, 0.14)
  readonly property color glassFill: Qt.rgba(0.118, 0.118, 0.125, 0.72)
  readonly property color hoverFill: Qt.rgba(1, 1, 1, 0.10)
  readonly property color circleFill: Qt.rgba(1, 1, 1, 0.085)
  // Dark mode lifts the expanded band (light mode darkens it), edged by hairlines.
  readonly property color bandFill: Qt.rgba(1, 1, 1, 0.09)
  readonly property color bandEdge: Qt.rgba(1, 1, 1, 0.22)
  readonly property color trackFill: Qt.rgba(1, 1, 1, 0.08)
  readonly property color sliderBlue: "#1070FE"
  readonly property color knobColor: "#DCDDDF"
  // One device pixel, like Apple's hairlines.
  readonly property real hair: popup.devicePixelRatio > 0 ? 1 / popup.devicePixelRatio : 1
  readonly property color appleBlue: "#0A84FF"
  readonly property color appleGreen: "#30D158"
  readonly property color appleRed: "#FF453A"

  function levelColor(level, charging) {
    if (charging) return appleGreen
    return level >= 0 && level <= 20 ? appleRed : appleGreen
  }

  // Dark Liquid Glass: neutral tint, faint sheen, bright rim.
  component GlassSurface: Rectangle {
    id: glass
    color: root.glassFill
    Rectangle {
      anchors.fill: parent
      radius: parent.radius
      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.07) }
        GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.015) }
        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.03) }
      }
    }
    Canvas {
      id: rim
      anchors.fill: parent
      antialiasing: true
      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()
      Connections { target: glass; function onRadiusChanged() { rim.requestPaint() } }
      onPaint: {
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        var w = width, h = height
        if (w <= 4 || h <= 4) return
        var r = Math.min(glass.radius, w / 2 - 1, h / 2 - 1)
        ctx.beginPath()
        ctx.roundedRect(0.5, 0.5, w - 1, h - 1, r, r)
        ctx.strokeStyle = "rgba(0, 0, 0, 0.45)"
        ctx.lineWidth = 1.0
        ctx.stroke()
        var grad = ctx.createLinearGradient(0, 0, w * 0.6, h)
        grad.addColorStop(0.00, "rgba(255, 255, 255, 0.34)")
        grad.addColorStop(0.25, "rgba(255, 255, 255, 0.12)")
        grad.addColorStop(0.60, "rgba(255, 255, 255, 0.06)")
        grad.addColorStop(1.00, "rgba(255, 255, 255, 0.18)")
        ctx.beginPath()
        ctx.roundedRect(1.0, 1.0, w - 2.0, h - 2.0, Math.max(1, r - 0.5), Math.max(1, r - 0.5))
        ctx.strokeStyle = grad
        ctx.lineWidth = 1.0
        ctx.stroke()
      }
    }
  }

  component Icon: Image {
    property string file: ""
    source: file
    fillMode: Image.PreserveAspectFit
    sourceSize: Qt.size(96, 96)
    smooth: true
    mipmap: true
  }

  // An SF Symbol from SF Pro, ink-centred in its box; an SVG without the font.
  component Glyph: Item {
    id: g
    property int code: 0
    property real size: 13            // pt
    property bool semibold: false
    property color color: root.labelColor
    property string fallback: ""
    readonly property var box: root.boundsOf(code, semibold)
    readonly property int px: Math.max(1, Math.round(root.pt(size)))
    implicitWidth: (box[2] - box[0]) / 2048 * px
    implicitHeight: (box[3] - box[1]) / 2048 * px
    Text {
      visible: root.sfReady
      textFormat: Text.PlainText
      text: String.fromCodePoint(g.code)
      color: g.color
      font.family: root.uiFont
      font.pixelSize: g.px
      font.weight: g.semibold ? Font.DemiBold : Font.Normal
      renderType: Text.QtRendering
      x: g.width / 2 - (g.box[0] + g.box[2]) / 4096 * g.px
      y: g.height / 2 + (g.box[1] + g.box[3]) / 4096 * g.px - baselineOffset
    }
    Icon {
      visible: !root.sfReady && g.fallback !== ""
      anchors.fill: parent
      file: visible ? g.fallback : ""
    }
  }

  component MenuText: Text {
    textFormat: Text.PlainText
    color: root.labelColor
    font.family: root.uiFont
    font.pixelSize: Math.round(root.pt(13))
    font.letterSpacing: root.tracking13
    elide: Text.ElideRight
    renderType: Text.NativeRendering
  }

  // Section title ("Sound") or header ("Output", "Listening Mode"), placed by baseline.
  component Header: Item {
    id: hdr
    property alias text: hdrText.text
    property real h: 28
    property real base: 20
    property bool title: false
    width: parent ? parent.width : 0
    height: root.pt(h)
    Text {
      id: hdrText
      x: root.pt(14)
      width: parent.width - root.pt(28)
      anchors.baseline: parent.top
      anchors.baselineOffset: root.pt(hdr.base)
      textFormat: Text.PlainText
      color: hdr.title ? root.labelColor : root.secondaryLabel
      font.family: root.uiFont
      font.pixelSize: Math.round(root.pt(hdr.title ? 13 : 12))
      font.weight: Font.DemiBold
      font.letterSpacing: hdr.title ? root.tracking13 : 0
      elide: Text.ElideRight
      renderType: Text.NativeRendering
    }
  }

  component Gap: Item {
    property real h: 0
    width: 1
    height: root.pt(h)
  }

  component Separator: Item {
    id: sep
    property real inset: 14
    width: parent ? parent.width : 0
    height: 1
    Rectangle {
      x: root.pt(sep.inset)
      width: parent.width - 2 * x
      height: root.hair
      color: root.separatorColor
    }
  }

  // A row that highlights under the pointer, inset like macOS 27 menus.
  component HoverRow: Item {
    id: hrow
    property bool interactive: true
    readonly property bool hovered: hrowMa.containsMouse
    signal activated()
    width: parent ? parent.width : 0
    Rectangle {
      anchors.fill: parent
      anchors.leftMargin: root.pt(5)
      anchors.rightMargin: root.pt(5)
      radius: root.pt(7)
      color: hrow.interactive && hrowMa.containsMouse ? root.hoverFill : "transparent"
    }
    MouseArea {
      id: hrowMa
      anchors.fill: parent
      hoverEnabled: true
      enabled: hrow.interactive
      onClicked: hrow.activated()
    }
  }

  // Battery beside the device percentage: grey shell, level fill, nub.
  component BatteryGlyph: Item {
    id: bat
    property int level: 0
    property bool charging: false
    implicitWidth: root.pt(19.2)
    implicitHeight: root.pt(10)
    Rectangle {
      id: shell
      width: parent.width - root.pt(1.9)
      height: parent.height
      radius: root.pt(3)
      color: "transparent"
      border.width: Math.max(1, root.pt(1))
      border.color: root.tertiaryLabel
      Rectangle {
        x: root.pt(2)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(root.pt(1.5), (parent.width - root.pt(4)) * bat.level / 100)
        height: parent.height - root.pt(4)
        radius: root.pt(1.4)
        color: bat.charging ? root.appleGreen : (bat.level <= 20 ? root.appleRed : root.secondaryLabel)
      }
    }
    Rectangle {
      anchors.left: shell.right
      anchors.leftMargin: root.pt(0.6)
      anchors.verticalCenter: shell.verticalCenter
      width: root.pt(1.3)
      height: root.pt(3.6)
      radius: width / 2
      color: root.tertiaryLabel
    }
  }

  // Volume slider: blue fill, white pill knob travelling inside the track.
  component MenuSlider: Item {
    id: ms
    property real value: 0
    signal moved(real v)
    implicitHeight: root.pt(17)
    readonly property real knobW: root.pt(20.5)
    readonly property real travel: Math.max(1, width - knobW)
    Rectangle {
      id: track
      width: parent.width
      anchors.verticalCenter: parent.verticalCenter
      height: root.pt(5.5)
      radius: height / 2
      color: root.trackFill
      Rectangle {
        width: Math.min(parent.width, ms.knobW / 2 + ms.travel * Math.max(0, Math.min(1, ms.value)))
        height: parent.height
        radius: height / 2
        color: root.sliderBlue
      }
    }
    Rectangle {
      x: ms.travel * Math.max(0, Math.min(1, ms.value)) + 0.5
      y: Math.round((parent.height - height) / 2) + root.pt(0.8)
      width: ms.knobW
      height: root.pt(16)
      radius: height / 2
      color: Qt.rgba(0, 0, 0, 0.22)
    }
    Rectangle {
      x: ms.travel * Math.max(0, Math.min(1, ms.value))
      anchors.verticalCenter: parent.verticalCenter
      width: ms.knobW
      height: root.pt(16)
      radius: height / 2
      color: root.knobColor
      scale: msMa.pressed ? 1.06 : 1.0
      Behavior on scale { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
    }
    MouseArea {
      id: msMa
      anchors.fill: parent
      anchors.topMargin: -root.pt(4)
      anchors.bottomMargin: -root.pt(4)
      function emitAt(mx) { ms.moved(Math.max(0, Math.min(1, (mx - ms.knobW / 2) / ms.travel))) }
      onPressed: function(m) { emitAt(m.x) }
      onPositionChanged: function(m) { if (pressed) emitAt(m.x) }
    }
    WheelHandler {
      onWheel: function(e) { ms.moved(Math.max(0, Math.min(1, ms.value + (e.angleDelta.y > 0 ? 0.05 : -0.05)))) }
    }
  }

  // Device row: a 26 pt circle with the device symbol, then its name.
  component OutputRow: HoverRow {
    id: orow
    property bool active: false
    property int glyph: 0
    property string fallback: ""
    property alias label: orowText.text
    property real rightReserve: 14
    height: root.pt(32.3)
    Rectangle {
      id: orowCircle
      x: root.pt(27) - width / 2
      anchors.verticalCenter: parent.verticalCenter
      width: root.pt(26.2)
      height: width
      radius: width / 2
      color: orow.active ? root.appleBlue : root.circleFill
      Glyph {
        anchors.centerIn: parent
        code: orow.glyph
        size: 12.5
        color: orow.active ? "#FFFFFF" : root.labelColor
        fallback: orow.fallback
      }
    }
    MenuText {
      id: orowText
      x: root.pt(49.1)
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width - x - root.pt(orow.rightReserve)
    }
  }

  // Checkable row: checkmark column, symbol column, label.
  component CheckRow: HoverRow {
    id: crow
    property bool checked: false
    property alias label: crowText.text
    height: root.pt(24.5)
    Glyph {
      visible: crow.checked
      x: root.pt(26.9) - width / 2
      anchors.verticalCenter: parent.verticalCenter
      code: 0x100185
      size: 15
      semibold: true
      fallback: root.sfDir + "checkmark.svg"
    }
    MenuText {
      id: crowText
      x: root.pt(74.5)
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width - x - root.pt(14)
    }
  }

  // Listening-mode symbol: person with ring, ticks or sparkle (assets/lm-*.svg).
  // The art is 22.6 x 23.5 units of 0.701 pt; the head centre sits 8.7 / 9.0
  // units in and the drawing's middle 3.2 units below the head.
  component ModeIcon: Icon {
    property string mode: ""
    x: root.pt(56.8 - 8.7 * 0.701)
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    anchors.verticalCenterOffset: root.pt((11.75 - 12.2) * 0.701)
    width: root.pt(22.6 * 0.701)
    height: root.pt(23.5 * 0.701)
    sourceSize: Qt.size(Math.ceil(width * 4), Math.ceil(height * 4))
    file: root.assetDir + "lm-" + mode + ".svg"
  }

  // Conversation Awareness symbol: SF person.wave.2.fill, waves dimmed when off.
  component AwarenessIcon: Item {
    id: aw
    property bool lit: false
    readonly property int px: Math.max(1, Math.round(root.pt(14.4)))
    anchors.fill: parent
    // head centre of the glyph: (1097, 1185) units; row's icon head centre
    readonly property real headX: root.pt(56.8)
    readonly property real headY: height / 2 - root.pt(2.24)
    Text {
      visible: root.sfReady
      textFormat: Text.PlainText
      text: String.fromCodePoint(0x101148)
      color: root.labelColor
      opacity: aw.lit ? 1 : 0.35
      font.family: root.uiFont
      font.pixelSize: aw.px
      renderType: Text.QtRendering
      x: aw.headX - 1097 / 2048 * aw.px
      y: aw.headY + 1185 / 2048 * aw.px - baselineOffset
    }
    Text {
      visible: root.sfReady && !aw.lit
      textFormat: Text.PlainText
      text: String.fromCodePoint(0x10026A)
      color: root.labelColor
      font.family: root.uiFont
      font.pixelSize: aw.px
      renderType: Text.QtRendering
      x: aw.headX - 1097 / 2048 * aw.px
      y: aw.headY + 1185 / 2048 * aw.px - baselineOffset
    }
    ModeIcon {
      visible: !root.sfReady
      file: root.assetDir + (aw.lit ? "ca-on.svg" : "ca-off.svg")
    }
  }

  // ------------------------------------------------------------ bar item
  visible: root.connected
  implicitWidth: visible ? Style.space(36) : 0
  implicitHeight: barSize

  Rectangle {
    id: pill
    anchors.centerIn: parent
    width: Style.space(34)
    height: Math.max(Style.space(20), parent.height - Style.space(6))
    radius: height / 2
    color: (root.popupOpen || root.alertShown) ? Qt.rgba(1, 1, 1, 0.22) : (barMa.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    Glyph {
      anchors.centerIn: parent
      code: root.deviceGlyph
      size: 15
      color: "#FFFFFF"
      fallback: root.assetDir + "airpodspro.svg"
      scale: barMa.pressed ? 0.92 : 1.0
      Behavior on scale { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
    }
  }

  MouseArea {
    id: barMa
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onEntered: if (root.bar && !root.popupOpen && !root.alertShown && root.lowest >= 0)
      root.bar.showTooltip(root, strings.t("tooltip").arg(root.deviceName).arg(Commons.I18n.formatNumber(root.lowest)))
    onExited: if (root.bar) root.bar.hideTooltip(root)
    onClicked: function(mouse) {
      if (root.bar) root.bar.hideTooltip(root)
      if (mouse.button === Qt.RightButton) {
        root.close()
        if (root.bar) root.bar.run("omarchy-shell omarchy.bluetooth toggle")
        return
      }
      if (root.popupOpen) root.close()
      else root.openMenu()
    }
  }

  // --------------------------------------------------- "Connected" alert
  // The capsule macOS drops under the AirPods icon when they connect: AirPods
  // picture, name, "Connected", and a ring with the battery level.
  PanelWindow {
    id: alertWin
    screen: root.barScreen
    visible: root.alertShown || capsule.opacity > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-macos-popup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors { top: true; left: true; right: true }
    implicitHeight: barThick + capsule.height + Style.space(24)
    mask: Region { item: capsule }

    readonly property real barThick: root.bar ? root.bar.barSize : 28

    GlassSurface {
      id: capsule
      width: Style.space(272)
      height: Style.space(58)
      radius: height / 2
      x: Math.max(Style.space(8), Math.min(alertWin.width - width - Style.space(8), Math.round(root.anchorX - width / 2)))
      y: alertWin.barThick + Style.space(7) - (1 - shown) * Style.space(6)

      property real shown: root.alertShown ? 1 : 0
      Behavior on shown {
        id: alertAnim
        NumberAnimation { duration: Style.duration(alertAnim.targetValue > 0 ? 220 : 140); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      opacity: shown
      scale: 0.96 + 0.04 * shown
      transformOrigin: Item.Top

      Icon {
        id: pairImage
        anchors.left: parent.left; anchors.leftMargin: Style.space(13)
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(44); height: Style.space(44)
        sourceSize: Qt.size(128, 128)
        file: root.assetDir + "airpodspro-pair.svg"
      }

      Column {
        anchors.centerIn: parent
        width: parent.width - Style.space(2 * 64)
        spacing: Style.space(1)
        MenuText {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: root.deviceName
          color: "#FFFFFF"
          font.pixelSize: Math.round(root.pt(13.5))
          font.weight: Font.DemiBold
        }
        MenuText {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: root.alertKind === "low-battery" ? strings.t("lowBattery") : strings.t("connected")
          color: root.alertKind === "low-battery" ? root.appleRed : Qt.rgba(1, 1, 1, 0.55)
          font.pixelSize: Math.round(root.pt(12.5))
          font.letterSpacing: 0
        }
      }

      Item {
        id: ring
        visible: root.lowest >= 0
        anchors.right: parent.right; anchors.rightMargin: Style.space(12)
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(36); height: width
        readonly property real level: Math.max(0, root.lowest) / 100
        readonly property color arcColor: root.levelColor(root.lowest, root.budsCharging)
        onLevelChanged: ringCanvas.requestPaint()
        onArcColorChanged: ringCanvas.requestPaint()

        Canvas {
          id: ringCanvas
          anchors.fill: parent
          antialiasing: true
          onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var lw = Math.max(2, width * 0.105)
            var r = width / 2 - lw / 2 - 0.5
            var cx = width / 2, cy = height / 2
            ctx.lineWidth = lw
            ctx.lineCap = "round"
            ctx.beginPath()
            ctx.arc(cx, cy, r, 0, Math.PI * 2, false)
            ctx.strokeStyle = "rgba(255, 255, 255, 0.20)"
            ctx.stroke()
            if (ring.level > 0) {
              ctx.beginPath()
              ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.min(1, ring.level), false)
              ctx.strokeStyle = String(ring.arcColor)
              ctx.stroke()
            }
          }
        }
        MenuText {
          anchors.centerIn: parent
          text: Commons.I18n.formatNumber(Math.max(0, root.lowest))
          color: "#FFFFFF"
          font.pixelSize: Math.round(root.pt(12))
          font.weight: Font.DemiBold
          font.letterSpacing: 0
          font.features: { "tnum": 1 }
        }
      }

      MouseArea {
        id: alertMa
        anchors.fill: parent
        hoverEnabled: true
        onExited: if (root.alertShown) { alertTimer.interval = 1500; alertTimer.restart() }
        onClicked: root.openMenu()
      }
    }
  }

  // ---------------------------------------------------- Sound menu popup
  PanelWindow {
    id: popup
    screen: root.barScreen
    visible: root.popupOpen || card.opacity > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-macos-popup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.popupOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    anchors { top: true; bottom: true; left: true; right: true }

    mask: Region {
      item: root.popupOpen ? dismissBackdrop : null
      Region { x: 0; y: 0; width: popup.width; height: popup.barThick; intersection: Intersection.Subtract }
    }

    readonly property real barThick: root.bar ? root.bar.barSize : 28

    Connections {
      target: root
      function onPopupOpenChanged() {
        if (!root.bar) return
        if (root.popupOpen) {
          root.bar.requestPopout(root)
          Qt.callLater(function() { keyTrap.forceActiveFocus() })
        } else if (root.bar.activePopout === root) {
          root.bar.releasePopout(root)
        }
      }
    }

    MouseArea {
      id: dismissBackdrop
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      onClicked: root.close()
    }

    // Soft shadow under the menu, kept below the compositor's blur threshold.
    Repeater {
      model: [{ g: 1, a: 0.10 }, { g: 3, a: 0.06 }, { g: 7, a: 0.035 }, { g: 12, a: 0.02 }]
      Rectangle {
        required property var modelData
        x: card.x - root.pt(modelData.g)
        y: card.y - root.pt(modelData.g) + root.pt(3)
        width: card.width + 2 * root.pt(modelData.g)
        height: card.height + 2 * root.pt(modelData.g)
        radius: card.radius + root.pt(modelData.g)
        color: Qt.rgba(0, 0, 0, modelData.a)
        opacity: card.opacity
        scale: card.scale
        transformOrigin: Item.Top
      }
    }

    GlassSurface {
      id: card
      width: Math.round(root.pt(311))
      height: Math.min(popup.height - popup.barThick - Style.space(24), Math.ceil(menuCol.implicitHeight))
      // Left edge under the icon's highlight, as macOS drops a menu-bar menu.
      x: Math.max(Style.space(8), Math.min(popup.width - width - Style.space(8), Math.round(root.anchorX - pill.width / 2)))
      y: popup.barThick + Style.space(5)
      radius: root.pt(16)
      clip: true

      Behavior on height { NumberAnimation { duration: Style.duration(170); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

      property real shown: root.popupOpen ? 1 : 0
      Behavior on shown {
        id: menuAnim
        NumberAnimation { duration: Style.duration(menuAnim.targetValue > 0 ? 180 : 120); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      opacity: shown
      scale: 0.96 + 0.04 * shown
      transformOrigin: Item.Top

      MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }
      Item { id: keyTrap; anchors.fill: parent; focus: true; Keys.onEscapePressed: root.close() }

      Column {
        id: menuCol
        width: parent.width
        spacing: 0

        // ---- Sound + volume
        Header { text: strings.t("sound"); title: true; h: 34.5; base: 26.3 }

        Item {
          width: parent.width
          height: root.pt(23.6)
          Glyph {
            x: root.pt(20.8) - width / 2
            anchors.verticalCenter: parent.verticalCenter
            code: 0x1002A1
            size: 15
            fallback: root.sfDir + "speaker-fill.svg"
          }
          MenuSlider {
            x: root.pt(34.4)
            width: root.pt(268 - 34.4)
            anchors.verticalCenter: parent.verticalCenter
            value: root.sink && root.sink.audio && !root.sink.audio.muted ? root.volume : 0
            onMoved: function(v) { root.setVolume(v) }
          }
          Glyph {
            x: root.pt(284) - width / 2
            anchors.verticalCenter: parent.verticalCenter
            code: 0x1002A9
            size: 15
            fallback: root.sfDir + "speaker-3-fill.svg"
          }
        }

        Gap { h: 1.3 }
        Separator {}

        // ---- Output
        Header { text: strings.t("output"); h: 26.75; base: 20.7 }

        Repeater {
          model: root.otherOutputs
          OutputRow {
            required property var modelData
            active: !!(root.sink && root.sink.id === modelData.id)
            glyph: root.outputGlyph(modelData)
            fallback: root.outputFallback(modelData)
            label: root.outputName(modelData)
            onActivated: root.setOutput(modelData)
          }
        }

        OutputRow {
          id: podsRow
          active: !!(root.airpodsSink && root.sink && root.sink.id === root.airpodsSink.id)
          glyph: root.deviceGlyph
          fallback: root.assetDir + "airpodspro.svg"
          label: root.deviceName
          rightReserve: root.lowest >= 0 ? 311 - 242.5 + 8 : 14
          onActivated: root.setOutput(root.airpodsSink)

          MenuText {
            visible: root.lowest >= 0
            anchors.right: podsBattery.left
            anchors.rightMargin: root.pt(4.4)
            anchors.verticalCenter: parent.verticalCenter
            text: Commons.I18n.formatNumber(Math.max(0, root.lowest)) + "%"
            color: root.secondaryLabel
          }
          BatteryGlyph {
            id: podsBattery
            visible: root.lowest >= 0
            x: root.pt(246.9)
            anchors.verticalCenter: parent.verticalCenter
            level: Math.max(0, root.lowest)
            charging: root.budsCharging
          }
          Rectangle {
            visible: root.reportedMode !== ""
            x: root.pt(289.5) - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: root.pt(22); height: width; radius: width / 2
            color: chevMa.containsMouse ? root.hoverFill : "transparent"
            Glyph {
              anchors.centerIn: parent
              code: 0x100188
              size: 11.8
              semibold: true
              color: Qt.rgba(1, 1, 1, 0.70)
              fallback: root.sfDir + "chevron-right.svg"
              rotation: root.expanded ? 0 : -90
              Behavior on rotation { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
            }
            MouseArea { id: chevMa; anchors.fill: parent; hoverEnabled: true; onClicked: root.expanded = !root.expanded }
          }
        }

        // ---- Listening Mode and Conversation Awareness, under the AirPods
        Item {
          id: band
          readonly property bool shownBand: root.expanded && root.reportedMode !== ""
          width: parent.width
          height: shownBand ? root.pt(4.85) + bandCol.implicitHeight : root.pt(4.85)
          clip: true

          Rectangle {
            visible: band.shownBand
            y: root.pt(4.85)
            width: parent.width
            height: parent.height - y
            color: root.bandFill
            Rectangle { width: parent.width; height: root.hair; color: root.bandEdge }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: root.hair; color: root.bandEdge }
          }

          Column {
            id: bandCol
            visible: band.shownBand
            y: root.pt(4.85)
            width: parent.width
            spacing: 0

            Header { text: strings.t("listeningMode"); h: 33.65; base: 27 }

            Repeater {
              model: {
                var m = []
                if (root.allowOff || root.listeningMode === "off") m.push({ id: "off", key: "off" })
                m.push({ id: "transparency", key: "transparency" })
                m.push({ id: "adaptive", key: "adaptive" })
                m.push({ id: "noise-cancellation", key: "noiseCancellation" })
                return m
              }
              Column {
                id: modeItem
                required property var modelData
                width: bandCol.width
                readonly property bool selected: root.listeningMode === modelData.id

                CheckRow {
                  checked: modeItem.selected
                  interactive: root.aapReady
                  label: strings.t(modeItem.modelData.key)
                  onActivated: root.setMode(modeItem.modelData.id)
                  ModeIcon { mode: modeItem.modelData.id }
                }

                // Adaptive Audio strength: less noise control on the left,
                // more on the right; the thumb carries the Adaptive symbol.
                Item {
                  visible: modeItem.modelData.id === "adaptive" && modeItem.selected
                  width: parent.width
                  height: visible ? root.pt(32.3) : 0

                  Rectangle {
                    id: adTrack
                    x: root.pt(48.1)
                    y: root.pt(15.75) - height / 2
                    width: parent.width - x - root.pt(13.3)
                    height: root.pt(23.4)
                    radius: height / 2
                    color: root.trackFill

                    property real dragValue: -1
                    readonly property real shownValue: dragValue >= 0 ? dragValue : root.adaptiveStrength / 100
                    readonly property real thumbW: root.pt(40.7)
                    readonly property real inset: root.pt(1)

                    Rectangle {
                      x: root.pt(22) - width / 2
                      anchors.verticalCenter: parent.verticalCenter
                      width: root.pt(11.5); height: width; radius: width / 2
                      color: "transparent"
                      border.width: Math.max(1, root.pt(1))
                      border.color: root.secondaryLabel
                    }
                    Rectangle {
                      x: parent.width - root.pt(22) - width / 2
                      anchors.verticalCenter: parent.verticalCenter
                      width: root.pt(11.5); height: width; radius: width / 2
                      color: "transparent"
                      border.width: root.pt(1.6)
                      border.color: root.labelColor
                    }
                    Rectangle {
                      x: adTrack.inset + (parent.width - adTrack.thumbW - 2 * adTrack.inset) * adTrack.shownValue
                      anchors.verticalCenter: parent.verticalCenter
                      width: adTrack.thumbW
                      height: parent.height - 2 * adTrack.inset
                      radius: height / 2
                      color: root.knobColor
                      Icon {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: root.pt(1.6)
                        width: root.pt(22.6 * 0.6)
                        height: root.pt(23.5 * 0.6)
                        sourceSize: Qt.size(Math.ceil(width * 4), Math.ceil(height * 4))
                        file: root.assetDir + "lm-adaptive-dark.svg"
                      }
                    }
                    MouseArea {
                      anchors.fill: parent
                      enabled: root.aapReady
                      function valueAt(mx) {
                        return Math.max(0, Math.min(1, (mx - adTrack.thumbW / 2) / Math.max(1, adTrack.width - adTrack.thumbW)))
                      }
                      onPressed: function(m) { adTrack.dragValue = valueAt(m.x) }
                      onPositionChanged: function(m) { if (pressed) adTrack.dragValue = valueAt(m.x) }
                      onReleased: { root.setStrength(adTrack.dragValue * 100); adTrack.dragValue = -1 }
                      onCanceled: adTrack.dragValue = -1
                    }
                  }
                }
              }
            }

            Gap { h: root.awareness === null ? 3.75 : 5.25 }

            Separator { visible: root.awareness !== null; inset: 5 }

            Header {
              visible: root.awareness !== null
              height: visible ? root.pt(28.15) : 0
              text: strings.t("conversationAwareness")
              h: 28.15
              base: 20.3
            }

            Repeater {
              model: root.awareness === null ? [] : [false, true]
              CheckRow {
                id: awRow
                required property var modelData
                checked: root.awareness === modelData
                interactive: root.aapReady
                label: strings.t(modelData ? "on" : "off")
                onActivated: root.setAwareness(modelData)
                AwarenessIcon { lit: awRow.modelData }
              }
            }

            Gap { visible: root.awareness !== null; h: 3.75 }
          }
        }

        // ---- Settings
        Separator { visible: !band.shownBand }
        Gap { h: 4.8 }

        HoverRow {
          height: root.pt(22.2)
          onActivated: { root.close(); if (root.bar) root.bar.run("omarchy-shell omarchy.bluetooth toggle") }
          MenuText {
            x: root.pt(14)
            width: parent.width - root.pt(28)
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("deviceSettings").arg(root.deviceName)
          }
        }
        HoverRow {
          height: root.pt(22.2)
          onActivated: { root.close(); if (root.bar) root.bar.run("omarchy-shell omarchy.audio toggle") }
          MenuText {
            x: root.pt(14)
            width: parent.width - root.pt(28)
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("soundSettings")
          }
        }
        Gap { h: 4.9 }
      }
    }
  }
}
