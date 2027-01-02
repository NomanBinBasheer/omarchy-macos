import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "nomanbinbasheer.macos-control-center"

  property bool popupOpen: false
  property string currentView: "main" // "main" | "wifi" | "bluetooth" | "sound" | "display"

  // Live system states
  property bool wifiOn: true
  property string wifiSsid: ""
  property var wifiNetworks: []
  property var savedConnections: ({})
  property bool wifiScanning: false
  property string connectingSsid: ""
  property string passwordSsid: ""
  property bool showPassword: false
  property string wifiError: ""

  property bool btOn: false
  property string btConnectedName: ""
  property var btDevices: []
  property string btBusyMac: ""

  // AirPods detail (L / R / Case) from macos-airpodsd, shown under the AirPods
  // row the way the macOS Bluetooth menu shows it. Untrusted file: numbers only.
  property var airpodsState: null
  property bool airpodsFileOk: false

  property bool nightLightOn: false
  property bool dndOn: false
  property int brightnessPct: 75
  property int pendingBrightness: -1

  readonly property var sink: Pipewire.defaultAudioSink
  readonly property var source: Pipewire.defaultAudioSource
  readonly property bool audioMuted: sink && sink.audio ? sink.audio.muted : false
  readonly property real audioVol: sink && sink.audio ? Math.max(0, Math.min(1, sink.audio.volume)) : 0
  readonly property int volumePct: Math.round(audioVol * 100)
  readonly property bool inputMuted: source && source.audio ? source.audio.muted : false
  readonly property real inputVol: source && source.audio ? Math.max(0, Math.min(1, source.audio.volume)) : 0
  readonly property int inputPct: Math.round(inputVol * 100)

  readonly property string audioSwitchBin: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/bin/macos-audio-switch"
  property var audioOutputs: []
  property var audioInputs: []
  property string activeOutputLabel: ""
  property string activeOutputKind: "speaker"
  property string activeInputLabel: ""

  readonly property string soundSubtitle: {
    if (activeOutputLabel !== "") return activeOutputLabel
    return prettyAudioName(sink)
  }

  readonly property var mprisList: Mpris.players ? Mpris.players.values : []
  readonly property var activePlayer: {
    if (!mprisList || mprisList.length === 0) return null
    for (var i = 0; i < mprisList.length; i++) {
      if (mprisList[i] && mprisList[i].playbackState === MprisPlaybackState.Playing) return mprisList[i]
    }
    return mprisList[0]
  }
  readonly property bool hasMedia: activePlayer !== null && String(activePlayer.trackTitle || "").length > 0
  readonly property bool isPlaying: activePlayer !== null && activePlayer.playbackState === MprisPlaybackState.Playing
  readonly property string mediaArt: activePlayer && activePlayer.trackArtUrl ? String(activePlayer.trackArtUrl) : ""

  // macOS 26 Tahoe Liquid Glass Palette
  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color fg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color primaryText: "#FFFFFF"
  readonly property color secondaryText: Qt.rgba(1, 1, 1, 0.80)
  readonly property color tertiaryText: Qt.rgba(1, 1, 1, 0.56)

  // Translucent tinted glass fill (Hyprland blurs behind every tile with alpha >= 0.15;
  // gaps between tiles have alpha = 0 so wallpaper/windows stay crystal sharp between capsules!)
  readonly property color glassFill: Qt.rgba(0.11, 0.16, 0.24, 0.56)
  readonly property color glassFillHover: Qt.rgba(0.16, 0.22, 0.32, 0.64)
  readonly property color glassSubFill: Qt.rgba(0.10, 0.14, 0.21, 0.72)
  readonly property color glassRowFill: Qt.rgba(1, 1, 1, 0.08)
  readonly property color glassRowHover: Qt.rgba(1, 1, 1, 0.15)
  readonly property color inactiveCircle: Qt.rgba(1, 1, 1, 0.22)
  readonly property color barPillActive: Qt.rgba(1, 1, 1, 0.26)
  readonly property color barPillHover: Qt.rgba(1, 1, 1, 0.16)

  readonly property color appleBlue: "#007AFF"
  readonly property color appleAmber: "#FF9F0A"
  readonly property color appleIndigo: "#5E5CE6"
  readonly property color appleRed: "#FF453A"

  function close() {
    popupOpen = false
    passwordSsid = ""
    wifiError = ""
    currentView = "main"
  }

  function openView(viewName) {
    currentView = viewName
    passwordSsid = ""
    wifiError = ""
    if (viewName === "wifi") refreshWifiList(false)
    else if (viewName === "bluetooth") refreshBtDevices()
    else if (viewName === "sound") refreshAudioDevices()
  }

  function refreshAll() {
    if (!wifiStateProc.running) wifiStateProc.running = true
    if (!btStateProc.running) btStateProc.running = true
    if (!nlProc.running) nlProc.running = true
    if (!dndProc.running) dndProc.running = true
    if (!brightProc.running) brightProc.running = true
    refreshAudioDevices()
  }

  function refreshAudioDevices() {
    if (!audioListProc.running) audioListProc.running = true
  }

  function refreshWifiList(rescan) {
    wifiScanning = true
    if (!savedConnProc.running) savedConnProc.running = true
    wifiListProc.command = [
      "nmcli", "-t", "-f", "ACTIVE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list",
      "--rescan", rescan ? "yes" : "auto"
    ]
    if (wifiListProc.running) wifiListProc.running = false
    wifiListProc.running = true
  }

  function connectWifi(net) {
    if (!net || !net.ssid || net.active) return
    wifiError = ""
    var ssid = net.ssid
    var isSaved = root.savedConnections[ssid] === true
    if (isSaved || !net.secured) {
      connectingSsid = ssid
      passwordSsid = ""
      wifiConnectProc.command = isSaved
        ? ["nmcli", "connection", "up", "id", ssid]
        : ["nmcli", "dev", "wifi", "connect", ssid]
      wifiConnectProc.running = true
    } else {
      passwordSsid = ssid
      showPassword = false
      wifiPassInput.text = ""
      Qt.callLater(function() { wifiPassInput.forceActiveFocus() })
    }
  }

  function submitWifiPassword() {
    var ssid = passwordSsid
    var pass = wifiPassInput.text
    if (!ssid || !pass) return
    wifiError = ""
    connectingSsid = ssid
    wifiConnectProc.command = ["nmcli", "dev", "wifi", "connect", ssid, "password", pass]
    wifiConnectProc.running = true
  }

  function disconnectWifi(ssid) {
    if (!ssid) return
    connectingSsid = ssid
    wifiConnectProc.command = ["nmcli", "connection", "down", "id", ssid]
    wifiConnectProc.running = true
  }

  function refreshBtDevices() {
    if (!btListProc.running) btListProc.running = true
  }

  function toggleBtDevice(dev) {
    if (!dev || !dev.mac) return
    btBusyMac = dev.mac
    btToggleDevProc.command = ["bluetoothctl", dev.connected ? "disconnect" : "connect", dev.mac]
    btToggleDevProc.running = true
  }

  function signalGlyph(sig) {
    if (sig >= 75) return "󰤨"
    if (sig >= 50) return "󰤥"
    if (sig >= 25) return "󰤢"
    return "󰤟"
  }

  function btDeviceGlyph(iconHint) {
    var h = String(iconHint || "").toLowerCase()
    if (h.indexOf("head") !== -1 || h.indexOf("ear") !== -1) return "󰋋"
    if (h.indexOf("audio") !== -1 || h.indexOf("speaker") !== -1) return "󰓃"
    if (h.indexOf("keyboard") !== -1) return "󰌌"
    if (h.indexOf("mouse") !== -1) return "󰍽"
    if (h.indexOf("phone") !== -1) return "󰏲"
    if (h.indexOf("game") !== -1 || h.indexOf("joy") !== -1) return "󰊗"
    return "󰂯"
  }

  function prettyAudioName(node) {
    if (!node) return ""
    var name = String(node.name || "")
    if (name.indexOf("HiFi__Speaker__sink") !== -1) return strings.t("builtInSpeakers")
    if (name.indexOf("HiFi__Headphones__sink") !== -1) return strings.t("wiredHeadphones")
    if (name.indexOf("HiFi__Mic1__source") !== -1) return strings.t("builtInMic")
    var nick = String(node.nickname || "").trim()
    var desc = String(node.description || "").trim()
    var raw = nick || desc || name
    raw = raw.replace(/^.*High Definition Audio Controller\s*/i, "")
    raw = raw.replace(/^Built-in Audio\s*/i, "")
    return raw.trim() || desc || name
  }

  function audioKindSfIcon(kind, active) {
    var k = String(kind || "")
    if (k === "speaker") return active ? "device-laptop-blue" : "device-laptop"
    if (k === "airpods") return active ? "airpodspro-blue" : "airpodspro"
    if (k === "hdmi") return active ? "tv-blue" : "tv"
    return ""
  }

  function audioKindGlyph(kind) {
    var k = String(kind || "")
    if (k === "headphones" || k === "bluetooth") return "󰋋"
    if (k === "usb") return "󰓃"
    if (k === "headset-mic") return "󰋎"
    if (k === "mic" || k === "usb-mic") return "󰍬"
    return "󰕾"
  }

  function applyBrightness(pct) {
    var clamped = Math.max(2, Math.min(100, Math.round(pct)))
    brightnessPct = clamped
    pendingBrightness = clamped
    if (!brightThrottle.running) brightThrottle.start()
  }

  function setVolume(fraction) {
    var clamped = Math.max(0, Math.min(1, fraction))
    if (sink && sink.audio) {
      if (sink.audio.muted && clamped > 0) sink.audio.muted = false
      sink.audio.volume = clamped
    } else if (root.bar) {
      root.bar.run("wpctl set-volume @DEFAULT_AUDIO_SINK@ " + Math.round(clamped * 100) + "%")
    }
  }

  function toggleMute() {
    if (sink && sink.audio) sink.audio.muted = !sink.audio.muted
    else if (root.bar) root.bar.run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
  }

  function setInputVolume(fraction) {
    var clamped = Math.max(0, Math.min(1, fraction))
    if (source && source.audio) {
      if (source.audio.muted && clamped > 0) source.audio.muted = false
      source.audio.volume = clamped
    } else if (root.bar) {
      root.bar.run("wpctl set-volume @DEFAULT_AUDIO_SOURCE@ " + Math.round(clamped * 100) + "%")
    }
  }

  function toggleInputMute() {
    if (source && source.audio) source.audio.muted = !source.audio.muted
    else if (root.bar) root.bar.run("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle")
  }

  function selectAudioOutput(dev) {
    if (!dev || !dev.nodeName) return
    var cmd = [root.audioSwitchBin, "set-output", String(dev.nodeName)]
    if (dev.cardName && dev.profileName) {
      cmd.push(String(dev.cardName))
      cmd.push(String(dev.profileName))
    }
    audioSwitchProc.command = cmd
    if (audioSwitchProc.running) audioSwitchProc.running = false
    audioSwitchProc.running = true
  }

  function selectAudioInput(dev) {
    if (!dev || !dev.nodeName) return
    audioSwitchProc.command = [root.audioSwitchBin, "set-input", String(dev.nodeName)]
    if (audioSwitchProc.running) audioSwitchProc.running = false
    audioSwitchProc.running = true
  }

  PwObjectTracker {
    objects: {
      var list = []
      if (root.sink) list.push(root.sink)
      if (root.source) list.push(root.source)
      return list
    }
  }

  Connections {
    target: Pipewire
    function onDefaultAudioSinkChanged() { audioRefreshDebounce.restart() }
    function onDefaultAudioSourceChanged() { audioRefreshDebounce.restart() }
  }

  Timer {
    id: audioRefreshDebounce
    interval: 200
    onTriggered: root.refreshAudioDevices()
  }

  Process {
    id: audioListProc
    command: [root.audioSwitchBin, "list"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var data = JSON.parse(text.trim())
          if (!data || typeof data !== "object" || Array.isArray(data)) return
          var outs = Array.isArray(data.outputs) ? data.outputs.slice(0, 24) : []
          var ins = Array.isArray(data.inputs) ? data.inputs.slice(0, 24) : []
          var cleanOut = []
          for (var i = 0; i < outs.length; i++) {
            var o = outs[i]
            if (!o || typeof o !== "object" || !o.nodeName) continue
            cleanOut.push({
              nodeName: String(o.nodeName).slice(0, 200),
              label: String(o.label || o.nodeName).slice(0, 64),
              sublabel: String(o.sublabel || "").slice(0, 32),
              kind: String(o.kind || "speaker").slice(0, 24),
              active: o.active === true,
              cardName: String(o.cardName || "").slice(0, 200),
              profileName: String(o.profileName || "").slice(0, 200)
            })
          }
          var cleanIn = []
          for (var j = 0; j < ins.length; j++) {
            var inp = ins[j]
            if (!inp || typeof inp !== "object" || !inp.nodeName) continue
            cleanIn.push({
              nodeName: String(inp.nodeName).slice(0, 200),
              label: String(inp.label || inp.nodeName).slice(0, 64),
              sublabel: String(inp.sublabel || "").slice(0, 32),
              kind: String(inp.kind || "mic").slice(0, 24),
              active: inp.active === true
            })
          }
          root.audioOutputs = cleanOut
          root.audioInputs = cleanIn
          root.activeOutputLabel = String(data.activeOutputLabel || "").slice(0, 64)
          root.activeOutputKind = String(data.activeOutputKind || "speaker").slice(0, 24)
          root.activeInputLabel = String(data.activeInputLabel || "").slice(0, 64)
        } catch (e) {}
      }
    }
  }

  Process {
    id: audioSwitchProc
    onExited: audioRefreshDebounce.restart()
  }

  Timer {
    id: brightThrottle
    interval: 40
    onTriggered: {
      if (root.pendingBrightness >= 0 && root.bar) {
        var val = root.pendingBrightness
        root.pendingBrightness = -1
        root.bar.run("brightnessctl -q set " + val + "%")
      }
    }
  }

  Process {
    id: wifiStateProc
    command: ["sh", "-c", "r=$(nmcli radio wifi 2>/dev/null); s=$(nmcli -t -f active,ssid dev wifi 2>/dev/null | awk -F: '$1==\"yes\"{print $2; exit}'); printf '%s\\n%s\\n' \"$r\" \"$s\""]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = text.split("\n")
        root.wifiOn = (lines[0] || "").trim() === "enabled"
        root.wifiSsid = (lines[1] || "").trim()
      }
    }
  }

  Process {
    id: savedConnProc
    command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
    stdout: StdioCollector {
      onStreamFinished: {
        var map = ({})
        var lines = text.split("\n")
        for (var i = 0; i < lines.length; i++) {
          var line = lines[i].trim()
          if (!line) continue
          var idx = line.lastIndexOf(":")
          if (idx > 0 && line.slice(idx + 1).indexOf("wireless") !== -1) map[line.slice(0, idx)] = true
        }
        root.savedConnections = map
      }
    }
  }

  Process {
    id: wifiListProc
    stdout: StdioCollector {
      onStreamFinished: {
        root.wifiScanning = false
        var lines = text.split("\n")
        var bySsid = ({})
        for (var i = 0; i < lines.length; i++) {
          var raw = lines[i]
          if (!raw) continue
          var safe = raw.replace(/\\:/g, "\u0001")
          var parts = safe.split(":")
          if (parts.length < 4) continue
          var active = parts[0] === "yes"
          var ssid = parts[1].replace(/\u0001/g, ":").trim()
          if (!ssid) continue
          var signal = parseInt(parts[2], 10) || 0
          var sec = parts.slice(3).join(":").trim()
          var secured = sec.length > 0 && sec !== "--"
          var existing = bySsid[ssid]
          if (!existing || active || (!existing.active && signal > existing.signal)) {
            bySsid[ssid] = { ssid: ssid, active: active, signal: signal, secured: secured }
          }
          if (active) root.wifiSsid = ssid
        }
        var list = []
        for (var k in bySsid) list.push(bySsid[k])
        list.sort(function(a, b) {
          if (a.active !== b.active) return a.active ? -1 : 1
          return b.signal - a.signal
        })
        root.wifiNetworks = list
      }
    }
  }

  Process {
    id: wifiConnectProc
    stderr: StdioCollector {
      onStreamFinished: {
        var err = text.trim()
        if (err && root.connectingSsid !== "") root.wifiError = err.split("\n")[0]
      }
    }
    onExited: function(code) {
      if (code === 0) { root.passwordSsid = ""; root.wifiError = "" }
      root.connectingSsid = ""
      wifiStateProc.running = true
      root.refreshWifiList(false)
    }
  }

  Process {
    id: btStateProc
    command: ["sh", "-c", "p=$(bluetoothctl show 2>/dev/null | grep -q 'Powered: yes' && echo on || echo off); c=$(bluetoothctl devices Connected 2>/dev/null | head -1 | cut -d' ' -f3-); printf '%s\\n%s\\n' \"$p\" \"$c\""]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = text.split("\n")
        root.btOn = (lines[0] || "").trim() === "on"
        root.btConnectedName = (lines[1] || "").trim()
      }
    }
  }

  FileView {
    id: airpodsStateFile
    path: Quickshell.env("XDG_RUNTIME_DIR") ? Quickshell.env("XDG_RUNTIME_DIR") + "/macos-airpods/state.json" : ""
    watchChanges: true
    printErrors: false
    onLoaded: {
      root.airpodsFileOk = true
      try {
        var s = JSON.parse(text())
        if (s && typeof s === "object" && !Array.isArray(s)) root.airpodsState = s
      } catch (e) {}
    }
    onLoadFailed: { root.airpodsFileOk = false; root.airpodsState = null }
    onFileChanged: reload()
  }

  Timer {
    interval: 3000
    repeat: true
    running: !root.airpodsFileOk && airpodsStateFile.path !== ""
    onTriggered: airpodsStateFile.reload()
  }

  function airpodsBattery(mac) {
    var s = root.airpodsState
    if (!s || s.connected !== true || String(s.address || "").toUpperCase() !== String(mac || "").toUpperCase()) return null
    var b = (s.battery && typeof s.battery === "object") ? s.battery : {}
    function lv(c) { return (c && typeof c.level === "number") ? Math.max(0, Math.min(100, Math.round(c.level))) : -1 }
    var r = { left: lv(b.left), right: lv(b.right), kase: lv(b["case"]) }
    return (r.left < 0 && r.right < 0) ? null : r
  }

  component PodBadge: Rectangle {
    property string letter: ""
    width: Style.space(11); height: width; radius: width / 2
    color: Qt.rgba(1, 1, 1, 0.72)
    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: parent.letter
      color: Qt.rgba(0.08, 0.10, 0.14, 0.92)
      font.family: root.uiFont
      font.pixelSize: Style.space(7.5)
      font.weight: Font.Bold
    }
  }

  Process {
    id: btListProc
    command: ["bash", "-c", "bluetoothctl devices Paired 2>/dev/null | while read -r _ mac name; do [ -z \"$mac\" ] && continue; info=$(bluetoothctl info \"$mac\" 2>/dev/null); conn=$(echo \"$info\" | awk '/Connected:/{print $2; exit}'); icon=$(echo \"$info\" | awk '/Icon:/{print $2; exit}'); bat=$(echo \"$info\" | sed -n 's/.*Battery Percentage:.*(\\([0-9]*\\)).*/\\1/p' | head -1); printf '%s\\t%s\\t%s\\t%s\\t%s\\n' \"$mac\" \"$name\" \"$conn\" \"$icon\" \"$bat\"; done"]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = text.split("\n")
        var list = []
        var connected = ""
        for (var i = 0; i < lines.length; i++) {
          var line = lines[i].trim()
          if (!line) continue
          var f = line.split("\t")
          if (f.length < 2) continue
          var isConn = f[2] === "yes"
          if (isConn && !connected) connected = f[1]
          list.push({ mac: f[0], name: f[1], connected: isConn, icon: f[3] || "", battery: f[4] || "" })
        }
        list.sort(function(a, b) {
          if (a.connected !== b.connected) return a.connected ? -1 : 1
          return a.name.localeCompare(b.name)
        })
        root.btConnectedName = connected
        root.btDevices = list
      }
    }
  }

  Process {
    id: btToggleDevProc
    onExited: {
      root.btBusyMac = ""
      root.refreshBtDevices()
    }
  }

  Process {
    id: nlProc
    command: ["omarchy-toggle-nightlight", "--status"]
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.nightLightOn = JSON.parse(text.trim()).enabled === true } catch (e) { root.nightLightOn = false }
      }
    }
  }

  Process {
    id: dndProc
    command: ["omarchy-shell", "notifications", "isDnd"]
    stdout: StdioCollector {
      onStreamFinished: root.dndOn = text.trim() === "on"
    }
  }

  Process {
    id: brightProc
    command: ["brightnessctl", "-m"]
    stdout: StdioCollector {
      onStreamFinished: {
        var m = text.match(/,(\d+)%,/)
        if (m) root.brightnessPct = Math.max(0, Math.min(100, parseInt(m[1], 10)))
      }
    }
  }

  Timer {
    id: postToggleRefresh
    interval: 450
    onTriggered: {
      root.refreshAll()
      if (root.currentView === "wifi") root.refreshWifiList(false)
      else if (root.currentView === "bluetooth") root.refreshBtDevices()
    }
  }

  Component.onCompleted: refreshAll()

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  ShellIpc {
    target: "nomanbinbasheer.macos-control-center"
    function toggle(): void {
      if (root.popupOpen) root.close()
      else { root.currentView = "main"; root.refreshAll(); root.popupOpen = true }
    }
    function showView(name: string): void {
      root.refreshAll()
      root.popupOpen = true
      root.openView(name || "main")
    }
    function close(): void { root.close() }
  }

  // ==================== REUSABLE APPLE LIQUID GLASS SURFACE ====================
  // Renders translucent frosted glass with diagonal Fresnel specular rim + top sheen!
  component LiquidGlassTile: Rectangle {
    id: tile
    property bool hovered: false
    property bool solidWhite: false
    property bool subpanel: false

    color: solidWhite ? "#FFFFFF" : (hovered ? root.glassFillHover : (subpanel ? root.glassSubFill : root.glassFill))
    border.width: 0

    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    // Soft optical internal caustic sheen (skipped on solid white circle)
    Rectangle {
      visible: !tile.solidWhite
      anchors.fill: parent
      radius: tile.radius
      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.11) }
        GradientStop { position: 0.28; color: Qt.rgba(1, 1, 1, 0.02) }
        GradientStop { position: 0.78; color: Qt.rgba(0, 0, 0, 0.03) }
        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.07) }
      }
    }

    // Authentic diagonal Apple Liquid Glass Fresnel specular highlight rim
    Canvas {
      id: rimCanvas
      visible: !tile.solidWhite
      anchors.fill: parent
      antialiasing: true
      renderStrategy: Canvas.Cooperative

      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()
      Connections {
        target: tile
        function onRadiusChanged() { rimCanvas.requestPaint() }
      }

      onPaint: {
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        var w = width
        var h = height
        if (w <= 4 || h <= 4) return
        var r = Math.min(tile.radius, w / 2 - 1, h / 2 - 1)

        // Subtle outer depth hair-stroke
        ctx.beginPath()
        ctx.roundedRect(0.5, 0.5, w - 1, h - 1, r, r)
        ctx.strokeStyle = "rgba(0, 0, 0, 0.22)"
        ctx.lineWidth = 1.0
        ctx.stroke()

        // Diagonal Fresnel specular glass catchlight (bright top-left & bottom-right curves!)
        var grad = ctx.createLinearGradient(0, 0, w, h)
        grad.addColorStop(0.00, "rgba(255, 255, 255, 0.68)")
        grad.addColorStop(0.26, "rgba(255, 255, 255, 0.22)")
        grad.addColorStop(0.50, "rgba(255, 255, 255, 0.11)")
        grad.addColorStop(0.76, "rgba(255, 255, 255, 0.24)")
        grad.addColorStop(1.00, "rgba(255, 255, 255, 0.56)")

        ctx.beginPath()
        ctx.roundedRect(1.0, 1.0, w - 2.0, h - 2.0, Math.max(1, r - 0.5), Math.max(1, r - 0.5))
        ctx.strokeStyle = grad
        ctx.lineWidth = 1.25
        ctx.stroke()
      }
    }
  }

  // Exact Apple SF Symbols SVG directory & reusable icons (fixed 64x64 rasterization — zero layout feedback loop!)
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"

  component SfIcon: Item {
    id: sfWrap
    property string icon: ""
    property real iconSize: Style.space(18)
    implicitWidth: iconSize
    implicitHeight: iconSize
    width: implicitWidth
    height: implicitHeight
    Image {
      anchors.fill: parent
      source: sfWrap.icon !== "" ? (root.sfDir + sfWrap.icon + ".svg") : ""
      fillMode: Image.PreserveAspectFit
      sourceSize: Qt.size(64, 64)
      smooth: true
      mipmap: true
    }
  }

  component MacWifiIcon: Image {
    id: wifiIcon
    property bool blue: false
    property int signal: 100
    property bool enabled: true
    property bool connected: true

    readonly property int level: !enabled ? -1 : (!connected ? 0 : (signal >= 67 ? 3 : (signal >= 34 ? 2 : 1)))
    source: {
      var suf = blue ? "-blue.svg" : ".svg"
      if (level < 0) return root.sfDir + "wifi-slash" + suf
      return root.sfDir + "wifi-" + level + suf
    }
    fillMode: Image.PreserveAspectFit
    sourceSize: Qt.size(64, 64)
    smooth: true
    mipmap: true
  }

  // Reusable macOS Pill Toggle Switch
  component MacSwitch: Rectangle {
    id: sw
    property bool checked: false
    signal toggled()

    width: Style.space(42)
    height: Style.space(24)
    radius: height / 2
    color: checked ? root.appleBlue : Qt.rgba(1, 1, 1, 0.22)
    Behavior on color { ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

    Rectangle {
      x: sw.checked ? parent.width - width - 2.5 : 2.5
      anchors.verticalCenter: parent.verticalCenter
      width: parent.height - 5
      height: parent.height - 5
      radius: width / 2
      color: "#FFFFFF"
      Behavior on x { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: sw.toggled()
    }
  }

  // Reusable macOS 26 Tahoe Ultra-Sleek Thin Glass Slider
  component TahoeSlider: Item {
    id: slider
    property real value: 0.5 // 0.0 to 1.0
    property bool dimmed: false
    signal moved(real v)

    implicitHeight: Style.space(22)

    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      height: Style.space(5)
      radius: height / 2
      color: Qt.rgba(1, 1, 1, 0.24)

      Rectangle {
        width: slider.dimmed ? 0 : Math.max(height, Math.round(parent.width * Math.max(0, Math.min(1, slider.value))))
        height: parent.height
        radius: height / 2
        color: "#FFFFFF"
      }
    }

    // Subtle glass lens thumb on hover/drag (exact Tahoe behavior!)
    Rectangle {
      readonly property real pos: Math.max(0, Math.min(1, slider.value))
      x: Math.round((parent.width - width) * pos)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(15)
      height: Style.space(15)
      radius: width / 2
      color: "#FFFFFF"
      border.width: 1
      border.color: Qt.rgba(0, 0, 0, 0.14)
      opacity: sliderMa.containsMouse || sliderMa.pressed ? 1.0 : 0.0
      scale: sliderMa.pressed ? 1.12 : (sliderMa.containsMouse ? 1.0 : 0.65)

      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    }

    MouseArea {
      id: sliderMa
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      function emitForX(mx) { slider.moved(Math.max(0, Math.min(1, mx / Math.max(1, width)))) }
      onPressed: function(m) { emitForX(m.x) }
      onPositionChanged: function(m) { if (pressed) emitForX(m.x) }
    }
  }

  // ==================== TOP BAR CONTROL CENTER BUTTON ====================
  implicitWidth: Style.space(34)
  implicitHeight: barSize

  // Leaves the icon's center where macos-osd looks for it, so the volume and
  // brightness overlay can hang under it. Another plugin can't see this widget.
  TransformWatcher {
    a: root.QsWindow.window ? root.QsWindow.window.contentItem : null
    b: root
    onTransformChanged: osdIconSave.restart()
  }
  Timer {
    id: osdIconSave
    interval: 150
    running: true
    onTriggered: {
      var win = root.QsWindow.window
      if (!win || !win.screen || !win.screen.name || root.width <= 0) return
      osdIcon.path = (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/omarchy-macos-icon-control-center-" + win.screen.name
      osdIcon.setText(String(Math.round(root.mapToItem(win.contentItem, root.width / 2, 0).x)))
    }
  }
  FileView { id: osdIcon; preload: false; printErrors: false }

  Rectangle {
    anchors.centerIn: parent
    width: Style.space(30)
    height: Math.max(Style.space(20), parent.height - Style.space(6))
    radius: height / 2
    color: root.popupOpen ? root.barPillActive : "transparent"
    border.width: root.popupOpen ? 1 : 0
    border.color: Qt.rgba(1, 1, 1, 0.34)
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    // Exact macOS 26 Tahoe Control Center switch.2 SF Symbol
    SfIcon {
      anchors.centerIn: parent
      width: Style.space(16)
      height: Style.space(16)
      icon: "switch-2"
      opacity: 1.0
      scale: barMouse.pressed ? 0.90 : 1.0
      Behavior on scale { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
    }
  }

  MouseArea {
    id: barMouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onEntered: if (root.bar && !root.popupOpen) root.bar.showTooltip(root, strings.t("tooltip"))
    onExited: if (root.bar) root.bar.hideTooltip(root)
    onClicked: {
      if (root.bar) root.bar.hideTooltip(root)
      if (!root.popupOpen) {
        root.currentView = "main"
        root.refreshAll()
        root.popupOpen = true
      } else {
        root.close()
      }
    }
  }

  // ==================== FLOATING MACOS 26 TAHOE LIQUID GLASS CONTROL CENTER ====================
  // ZERO outer box — every capsule, circle, and squircle floats independently over desktop!
  PanelWindow {
    id: popup
    readonly property var anchorWin: root.QsWindow.window
    screen: anchorWin ? anchorWin.screen : null

    visible: root.popupOpen || container.opacity > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-macos-popup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.popupOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    anchors { top: true; bottom: true; left: true; right: true }

    mask: Region {
      item: root.popupOpen ? dismissBackdrop : null
      Region {
        x: 0; y: 0; width: popup.width; height: root.bar ? root.bar.barSize : 28
        intersection: Intersection.Subtract
      }
    }

    Connections {
      target: root
      function onPopupOpenChanged() {
        if (!root.bar) return
        if (root.popupOpen) {
          root.bar.requestPopout(root)
          Qt.callLater(function() { keyCatcher.forceActiveFocus() })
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

    readonly property real barThick: root.bar ? root.bar.barSize : 28
    readonly property int gridW: Style.space(348)
    readonly property int halfW: Style.space(168)
    readonly property int gap: Style.space(12)
    readonly property int pillH: Style.space(72)
    readonly property int circleD: Style.space(76)

    // Floating container (completely transparent — only individual Liquid Glass tiles paint!)
    Item {
      id: container
      x: popup.width - width - Style.space(16)
      y: popup.barThick + Style.space(10)
      width: popup.gridW
      height: root.currentView === "main" ? mainGrid.implicitHeight : subPanelCard.height

      property real shown: root.popupOpen ? 1 : 0
      Behavior on shown {
        id: showAnim
        NumberAnimation {
          duration: Style.duration(showAnim.targetValue > 0 ? 185 : 120)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }
      opacity: shown
      scale: 0.95 + 0.05 * shown
      transformOrigin: Item.TopRight

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
          if (root.passwordSsid !== "") root.passwordSsid = ""
          else if (root.currentView !== "main") root.currentView = "main"
          else root.close()
        }
      }

      // ==================== MAIN FLOATING TAHOE CONTROL CENTER ====================
      Column {
        id: mainGrid
        visible: root.currentView === "main"
        width: parent.width
        spacing: popup.gap

        // ROWS 1 & 2: Left (Wi-Fi + Bluetooth Stadium Capsules) | Right (2x2 Now Playing Squircle)
        Row {
          width: parent.width
          spacing: popup.gap

          Column {
            width: popup.halfW
            spacing: popup.gap

            // 1. Wi-Fi Floating Stadium Capsule
            LiquidGlassTile {
              width: popup.halfW
              height: popup.pillH
              radius: height / 2
              hovered: wifiPillMa.containsMouse

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Style.space(13)
                anchors.rightMargin: Style.space(14)
                spacing: Style.space(11)

                // Active = Solid White Circle + Apple Blue macOS Arc Wi-Fi Icon!
                Rectangle {
                  width: Style.space(46)
                  height: Style.space(46)
                  radius: width / 2
                  color: root.wifiOn ? "#FFFFFF" : root.inactiveCircle
                  Behavior on color { ColorAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

                  MacWifiIcon {
                    anchors.centerIn: parent
                    width: Style.space(24)
                    height: Style.space(22)
                    blue: root.wifiOn
                    enabled: root.wifiOn
                    connected: true
                    signal: 100
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (!root.bar) return
                      var next = root.wifiOn ? "off" : "on"
                      root.wifiOn = !root.wifiOn
                      root.bar.run("nmcli radio wifi " + next)
                      postToggleRefresh.restart()
                    }
                  }
                }

                Column {
                  Layout.fillWidth: true
                  spacing: Style.space(1)
                  Text {
                    textFormat: Text.PlainText
                    text: strings.t("wifi")
                    color: root.primaryText
                    font.family: root.uiFont
                    font.pixelSize: Style.space(14)
                    font.weight: Font.DemiBold
                  }
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: root.wifiOn ? (root.wifiSsid || strings.t("on")) : strings.t("off")
                    elide: Text.ElideRight
                    color: root.secondaryText
                    font.family: root.uiFont
                    font.pixelSize: Style.space(12.5)
                  }
                }
              }

              MouseArea {
                id: wifiPillMa
                anchors.fill: parent
                anchors.leftMargin: Style.space(62)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openView("wifi")
              }
            }

            // 2. Bluetooth Floating Stadium Capsule
            LiquidGlassTile {
              width: popup.halfW
              height: popup.pillH
              radius: height / 2
              hovered: btPillMa.containsMouse

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Style.space(13)
                anchors.rightMargin: Style.space(14)
                spacing: Style.space(11)

                Rectangle {
                  width: Style.space(46)
                  height: Style.space(46)
                  radius: width / 2
                  color: root.btOn ? "#FFFFFF" : root.inactiveCircle
                  Behavior on color { ColorAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

                  SfIcon {
                    anchors.centerIn: parent
                    width: Style.space(22)
                    height: Style.space(22)
                    icon: root.btOn ? "bluetooth-blue" : "bluetooth"
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (!root.bar) return
                      var next = root.btOn ? "off" : "on"
                      root.btOn = !root.btOn
                      root.bar.run("bluetoothctl power " + next)
                      postToggleRefresh.restart()
                    }
                  }
                }

                Column {
                  Layout.fillWidth: true
                  spacing: Style.space(1)
                  Text {
                    textFormat: Text.PlainText
                    text: strings.t("bluetooth")
                    color: root.primaryText
                    font.family: root.uiFont
                    font.pixelSize: Style.space(14)
                    font.weight: Font.DemiBold
                  }
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: root.btOn ? (root.btConnectedName || strings.t("on")) : strings.t("off")
                    elide: Text.ElideRight
                    color: root.secondaryText
                    font.family: root.uiFont
                    font.pixelSize: Style.space(12.5)
                  }
                }
              }

              MouseArea {
                id: btPillMa
                anchors.fill: parent
                anchors.leftMargin: Style.space(62)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openView("bluetooth")
              }
            }
          }

          // 3. Large 2x2 Floating Liquid Glass Now Playing Squircle
          LiquidGlassTile {
            width: popup.halfW
            height: popup.pillH * 2 + popup.gap
            radius: Style.space(30)

            ColumnLayout {
              anchors.fill: parent
              anchors.margins: Style.space(15)
              spacing: Style.space(6)

              // Rounded Album Art Squircle
              Rectangle {
                width: Style.space(44)
                height: Style.space(44)
                radius: Style.space(10)
                color: Qt.rgba(0, 0, 0, 0.32)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.16)
                clip: true

                Image {
                  anchors.fill: parent
                  visible: root.mediaArt !== ""
                  source: root.mediaArt
                  fillMode: Image.PreserveAspectCrop
                  smooth: true
                }

                Text {
                  visible: root.mediaArt === ""
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "󰎈"
                  color: Qt.rgba(1, 1, 1, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.space(22)
                }
              }

              Item { Layout.fillHeight: true }

              // Track Title & Artist
              Column {
                Layout.fillWidth: true
                spacing: 1
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: root.hasMedia ? String(root.activePlayer.trackTitle || "") : strings.t("notPlaying")
                  elide: Text.ElideRight
                  color: root.primaryText
                  font.family: root.uiFont
                  font.pixelSize: Style.space(13.5)
                  font.weight: Font.Bold
                }
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: root.hasMedia ? String(root.activePlayer.trackArtist || strings.t("music")) : strings.t("music")
                  elide: Text.ElideRight
                  color: root.secondaryText
                  font.family: root.uiFont
                  font.pixelSize: Style.space(12)
                }
              }

              // Transport Controls (Exact Apple SF Symbols backward.fill · play.fill/pause.fill · forward.fill!)
              RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Style.space(4)

                Item {
                  Layout.fillWidth: true; implicitHeight: Style.space(26)
                  SfIcon {
                    anchors.centerIn: parent
                    width: Style.space(22); height: Style.space(16)
                    icon: "backward-fill"
                    opacity: prevMa.containsMouse ? 0.95 : 0.56
                    scale: prevMa.pressed ? 0.90 : 1.0
                    Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }
                  }
                  MouseArea {
                    id: prevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.activePlayer && root.activePlayer.canGoPrevious) root.activePlayer.previous()
                  }
                }

                Item {
                  Layout.fillWidth: true; implicitHeight: Style.space(28)
                  SfIcon {
                    anchors.centerIn: parent
                    width: Style.space(22); height: Style.space(22)
                    icon: root.isPlaying ? "pause-fill" : "play-fill"
                    opacity: playMa.containsMouse ? 1.0 : 0.94
                    scale: playMa.pressed ? 0.90 : 1.0
                    Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }
                  }
                  MouseArea {
                    id: playMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.activePlayer && root.activePlayer.canTogglePlaying) root.activePlayer.togglePlaying()
                  }
                }

                Item {
                  Layout.fillWidth: true; implicitHeight: Style.space(26)
                  SfIcon {
                    anchors.centerIn: parent
                    width: Style.space(22); height: Style.space(16)
                    icon: "forward-fill"
                    opacity: nextMa.containsMouse ? 0.95 : 0.56
                    scale: nextMa.pressed ? 0.90 : 1.0
                    Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }
                  }
                  MouseArea {
                    id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.activePlayer && root.activePlayer.canGoNext) root.activePlayer.next()
                  }
                }
              }
            }
          }
        }

        // ROW 3: Left (Night Shift Stadium Capsule) | Right (2 Perfect 76x76 Circles: Layout & Mirror)
        Row {
          width: parent.width
          spacing: popup.gap

          LiquidGlassTile {
            anchors.verticalCenter: parent.verticalCenter
            width: popup.halfW
            height: popup.pillH
            radius: height / 2
            hovered: nlPillMa.containsMouse

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: Style.space(13)
              anchors.rightMargin: Style.space(14)
              spacing: Style.space(11)

              Rectangle {
                width: Style.space(46)
                height: Style.space(46)
                radius: width / 2
                color: root.nightLightOn ? "#FFFFFF" : root.inactiveCircle
                Behavior on color { ColorAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "󰖔"
                  color: root.nightLightOn ? root.appleAmber : "#FFFFFF"
                  font.family: Style.font.family
                  font.pixelSize: Style.space(20)
                }
              }

              Column {
                Layout.fillWidth: true
                spacing: Style.space(1)
                Text {
                  textFormat: Text.PlainText
                  text: strings.t("nightShift")
                  color: root.primaryText
                  font.family: root.uiFont
                  font.pixelSize: Style.space(14)
                  font.weight: Font.DemiBold
                }
                Text {
                  textFormat: Text.PlainText
                  text: root.nightLightOn ? strings.t("on") : strings.t("off")
                  color: root.secondaryText
                  font.family: root.uiFont
                  font.pixelSize: Style.space(12.5)
                }
              }
            }

            MouseArea {
              id: nlPillMa
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (!root.bar) return
                root.nightLightOn = !root.nightLightOn
                root.bar.run("omarchy-toggle-nightlight")
                postToggleRefresh.restart()
              }
            }
          }

          Row {
            width: popup.halfW
            spacing: popup.halfW - popup.circleD * 2

            // Circle 1: Stage Manager / Workspace Layout Cycle (exact macOS SF symbol vector!)
            LiquidGlassTile {
              width: popup.circleD
              height: popup.circleD
              radius: width / 2
              hovered: stageMa.containsMouse

              Item {
                anchors.centerIn: parent
                width: Style.space(28)
                height: Style.space(22)

                // 3 sidebar mini-pills on left
                Column {
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2.5)
                  Repeater {
                    model: 3
                    Rectangle { width: Style.space(4); height: Style.space(4.5); radius: Style.space(1.2); color: "#FFFFFF" }
                  }
                }
                // Main window outline on right
                Rectangle {
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(20)
                  height: Style.space(17)
                  radius: Style.space(3.5)
                  color: "transparent"
                  border.width: Math.max(1.6, Style.spaceReal(1.8))
                  border.color: "#FFFFFF"
                }
              }

              MouseArea {
                id: stageMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (root.bar) root.bar.run("omarchy-hyprland-workspace-layout-toggle")
                }
              }
            }

            // Circle 2: Screen Mirroring / Displays (exact macOS overlapping screens vector!)
            LiquidGlassTile {
              width: popup.circleD
              height: popup.circleD
              radius: width / 2
              hovered: mirrorMa.containsMouse

              Item {
                anchors.centerIn: parent
                width: Style.space(28)
                height: Style.space(22)

                // Back screen
                Rectangle {
                  x: 0; y: 0
                  width: Style.space(20); height: Style.space(15)
                  radius: Style.space(3)
                  color: "transparent"
                  border.width: Math.max(1.6, Style.spaceReal(1.8))
                  border.color: "#FFFFFF"
                }
                // Front overlapping screen
                Rectangle {
                  x: Style.space(7); y: Style.space(6)
                  width: Style.space(20); height: Style.space(15)
                  radius: Style.space(3)
                  color: Qt.rgba(0.11, 0.16, 0.24, 0.72)
                  border.width: Math.max(1.6, Style.spaceReal(1.8))
                  border.color: "#FFFFFF"
                }
              }

              MouseArea {
                id: mirrorMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openView("display")
              }
            }
          }
        }

        // ROW 4: Left (White Appearance Circle + Glass Capture Circle) | Right (Focus Stadium Capsule)
        Row {
          width: parent.width
          spacing: popup.gap

          Row {
            width: popup.halfW
            spacing: popup.halfW - popup.circleD * 2

            // Circle 1: SOLID PURE WHITE Appearance / Themes Circle (exact half-filled contrast glyph!)
            LiquidGlassTile {
              width: popup.circleD
              height: popup.circleD
              radius: width / 2
              solidWhite: true
              scale: themeCircMa.pressed ? 0.94 : (themeCircMa.containsMouse ? 1.03 : 1.0)
              Behavior on scale { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }

              Canvas {
                anchors.centerIn: parent
                width: Style.space(26)
                height: Style.space(26)
                antialiasing: true
                onPaint: {
                  var ctx = getContext("2d")
                  ctx.clearRect(0, 0, width, height)
                  var cx = width / 2
                  var cy = height / 2
                  var r = width / 2 - 2
                  // Outer ring
                  ctx.beginPath()
                  ctx.arc(cx, cy, r, 0, Math.PI * 2)
                  ctx.lineWidth = 2.4
                  ctx.strokeStyle = "#111318"
                  ctx.stroke()
                  // Left filled half
                  ctx.beginPath()
                  ctx.arc(cx, cy, r - 1.5, Math.PI / 2, Math.PI * 1.5)
                  ctx.closePath()
                  ctx.fillStyle = "#111318"
                  ctx.fill()
                  // Inner contrasting half-dot (exact macOS contrast icon!)
                  ctx.beginPath()
                  ctx.arc(cx, cy, r * 0.42, -Math.PI / 2, Math.PI / 2)
                  ctx.closePath()
                  ctx.fillStyle = "#111318"
                  ctx.fill()
                  ctx.beginPath()
                  ctx.arc(cx, cy, r * 0.42, Math.PI / 2, Math.PI * 1.5)
                  ctx.closePath()
                  ctx.fillStyle = "#FFFFFF"
                  ctx.fill()
                }
              }

              MouseArea {
                id: themeCircMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.close()
                  if (root.bar) root.bar.run("omarchy-shell shell toggle omarchy.menu '{\"menu\":\"appearance\"}'")
                }
              }
            }

            // Circle 2: Liquid Glass Screen Capture Circle (exact macOS viewfinder + camera vector!)
            LiquidGlassTile {
              width: popup.circleD
              height: popup.circleD
              radius: width / 2
              hovered: capCircMa.containsMouse

              Canvas {
                anchors.centerIn: parent
                width: Style.space(28)
                height: Style.space(28)
                antialiasing: true
                onPaint: {
                  var ctx = getContext("2d")
                  ctx.clearRect(0, 0, width, height)
                  var w = width, h = height
                  ctx.strokeStyle = "#FFFFFF"
                  ctx.fillStyle = "#FFFFFF"
                  ctx.lineCap = "round"
                  ctx.lineJoin = "round"

                  // 4 viewfinder corner brackets
                  ctx.lineWidth = 1.8
                  var m = 3, arm = 5.5, r = 3.2
                  // Top-left
                  ctx.beginPath(); ctx.moveTo(m, m + arm); ctx.lineTo(m, m + r); ctx.quadraticCurveTo(m, m, m + r, m); ctx.lineTo(m + arm, m); ctx.stroke()
                  // Top-right
                  ctx.beginPath(); ctx.moveTo(w - m - arm, m); ctx.lineTo(w - m - r, m); ctx.quadraticCurveTo(w - m, m, w - m, m + r); ctx.lineTo(w - m, m + arm); ctx.stroke()
                  // Bottom-left
                  ctx.beginPath(); ctx.moveTo(m, h - m - arm); ctx.lineTo(m, h - m - r); ctx.quadraticCurveTo(m, h - m, m + r, h - m); ctx.lineTo(m + arm, h - m); ctx.stroke()
                  // Bottom-right
                  ctx.beginPath(); ctx.moveTo(w - m - arm, h - m); ctx.lineTo(w - m - r, h - m); ctx.quadraticCurveTo(w - m, h - m, w - m, h - m - r); ctx.lineTo(w - m, h - m - arm); ctx.stroke()

                  // Inner camera body + lens
                  ctx.lineWidth = 1.6
                  var bx = w * 0.25, by = h * 0.34, bw = w * 0.50, bh = h * 0.34
                  ctx.beginPath(); ctx.roundedRect(bx, by, bw, bh, 2.5, 2.5); ctx.stroke()
                  // Top prism bump
                  ctx.beginPath(); ctx.roundedRect(w * 0.39, by - 2.6, w * 0.22, 2.8, 1.2, 1.2); ctx.fill()
                  // Lens circle
                  ctx.beginPath(); ctx.arc(w / 2, by + bh / 2, bh * 0.28, 0, Math.PI * 2); ctx.stroke()
                }
              }

              MouseArea {
                id: capCircMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.close()
                  if (root.bar) root.bar.run("omarchy-shell shell toggle omarchy.menu '{\"menu\":\"capture\"}'")
                }
              }
            }
          }

          // Focus Floating Stadium Capsule
          LiquidGlassTile {
            anchors.verticalCenter: parent.verticalCenter
            width: popup.halfW
            height: popup.pillH
            radius: height / 2
            hovered: focusPillMa.containsMouse

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: Style.space(13)
              anchors.rightMargin: Style.space(14)
              spacing: Style.space(11)

              Rectangle {
                width: Style.space(46)
                height: Style.space(46)
                radius: width / 2
                color: root.dndOn ? "#FFFFFF" : root.inactiveCircle
                Behavior on color { ColorAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

                SfIcon {
                  anchors.centerIn: parent
                  width: Style.space(20)
                  height: Style.space(20)
                  icon: root.dndOn ? "moon-fill-indigo" : "moon-fill"
                }
              }

              Column {
                Layout.fillWidth: true
                spacing: Style.space(1)
                Text {
                  textFormat: Text.PlainText
                  text: strings.t("focus")
                  color: root.primaryText
                  font.family: root.uiFont
                  font.pixelSize: Style.space(14)
                  font.weight: Font.DemiBold
                }
                Text {
                  visible: root.dndOn
                  width: parent.width
                  textFormat: Text.PlainText
                  text: strings.t("dndOn")
                  elide: Text.ElideRight
                  color: root.secondaryText
                  font.family: root.uiFont
                  font.pixelSize: Style.space(12)
                }
              }
            }

            MouseArea {
              id: focusPillMa
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (!root.bar) return
                root.dndOn = !root.dndOn
                root.bar.run("omarchy-toggle-notification-silencing")
                postToggleRefresh.restart()
              }
            }
          }
        }

        // ROW 5: Full-Width Display Floating Liquid Glass Bar (Exact macOS 26 Tahoe corner radius + SF Symbols!)
        LiquidGlassTile {
          width: parent.width
          height: Style.space(72)
          radius: Style.space(22)

          Column {
            anchors.fill: parent
            anchors.leftMargin: Style.space(16)
            anchors.rightMargin: Style.space(16)
            anchors.topMargin: Style.space(11)
            anchors.bottomMargin: Style.space(11)
            spacing: Style.space(7)

            Item {
              width: parent.width
              height: Style.space(18)
              Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: strings.t("display")
                color: root.primaryText
                font.family: root.uiFont
                font.pixelSize: Style.space(13.5)
                font.weight: Font.DemiBold
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openView("display")
              }
            }

            RowLayout {
              width: parent.width
              spacing: Style.space(10)

              SfIcon {
                iconSize: Style.space(15)
                icon: "sun-min-fill"
                opacity: 0.90
              }

              TahoeSlider {
                Layout.fillWidth: true
                value: root.brightnessPct / 100.0
                onMoved: function(v) { root.applyBrightness(Math.max(2, v * 100)) }
              }

              SfIcon {
                iconSize: Style.space(19)
                icon: "sun-max-fill"
              }
            }
          }
        }

        // ROW 6: Full-Width Sound Floating Liquid Glass Bar (Exact macOS 26 Tahoe corner radius + SF Symbols!)
        LiquidGlassTile {
          width: parent.width
          height: Style.space(76)
          radius: Style.space(22)
          hovered: soundHeaderMa.containsMouse

          Column {
            anchors.fill: parent
            anchors.leftMargin: Style.space(16)
            anchors.rightMargin: Style.space(12)
            anchors.topMargin: Style.space(10)
            anchors.bottomMargin: Style.space(10)
            spacing: Style.space(6)

            // Clickable header showing "Sound" + current active output device & chevron
            Item {
              width: parent.width
              height: Style.space(20)

              RowLayout {
                anchors.fill: parent
                spacing: Style.space(8)

                Text {
                  textFormat: Text.PlainText
                  text: strings.t("sound")
                  color: root.primaryText
                  font.family: root.uiFont
                  font.pixelSize: Style.space(13.5)
                  font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                Text {
                  visible: root.soundSubtitle !== ""
                  Layout.maximumWidth: Style.space(190)
                  textFormat: Text.PlainText
                  text: root.soundSubtitle
                  elide: Text.ElideRight
                  color: soundHeaderMa.containsMouse ? root.primaryText : root.secondaryText
                  font.family: root.uiFont
                  font.pixelSize: Style.space(12)
                  font.weight: Font.Medium
                }

                Text {
                  textFormat: Text.PlainText
                  text: "›"
                  color: soundHeaderMa.containsMouse ? root.primaryText : root.tertiaryText
                  font.family: root.uiFont
                  font.pixelSize: Style.space(15)
                  font.weight: Font.DemiBold
                }
              }

              MouseArea {
                id: soundHeaderMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openView("sound")
              }
            }

            RowLayout {
              width: parent.width
              spacing: Style.space(10)

              Item {
                implicitWidth: Style.space(16); implicitHeight: Style.space(16)
                SfIcon {
                  anchors.centerIn: parent
                  width: Style.space(15); height: Style.space(15)
                  icon: root.audioMuted ? "speaker-slash-fill" : "speaker-fill"
                  opacity: 0.92
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.toggleMute()
                }
              }

              TahoeSlider {
                Layout.fillWidth: true
                value: root.audioVol
                dimmed: root.audioMuted
                onMoved: function(v) { root.setVolume(v) }
              }

              SfIcon {
                Layout.preferredWidth: Style.space(20); Layout.preferredHeight: Style.space(18)
                icon: "speaker-3-fill"
              }

              // Frosted Glass Circular Audio Output / AirPlay Button (opens Sound Output & Input picker!)
              Rectangle {
                width: Style.space(34)
                height: Style.space(34)
                radius: width / 2
                color: airplayMa.containsMouse ? Qt.rgba(1, 1, 1, 0.30) : Qt.rgba(1, 1, 1, 0.18)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.30)
                Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

                Canvas {
                  anchors.centerIn: parent
                  width: Style.space(20)
                  height: Style.space(20)
                  antialiasing: true
                  onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    var cx = width / 2, cy = height * 0.50
                    ctx.strokeStyle = "#FFFFFF"
                    ctx.fillStyle = "#FFFFFF"
                    ctx.lineWidth = 1.45
                    ctx.lineCap = "round"
                    // 3 concentric open arcs (exact Apple AirPlay Audio icon!)
                    var radii = [2.6, 5.2, 7.8]
                    for (var i = 0; i < radii.length; i++) {
                      ctx.beginPath()
                      ctx.arc(cx, cy, radii[i], Math.PI * 0.72, Math.PI * 2.28)
                      ctx.stroke()
                    }
                    // Bottom solid triangle
                    ctx.beginPath()
                    ctx.moveTo(cx, cy + 2.4)
                    ctx.lineTo(cx - 4.0, cy + 7.2)
                    ctx.lineTo(cx + 4.0, cy + 7.2)
                    ctx.closePath()
                    ctx.fill()
                  }
                }

                MouseArea {
                  id: airplayMa
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.openView("sound")
                }
              }
            }
          }
        }

        // ROW 7: Centered Floating "Edit Controls" Mini Liquid Glass Pill
        Item {
          width: parent.width
          height: Style.space(32)

          LiquidGlassTile {
            anchors.centerIn: parent
            width: Math.ceil(editTxt.implicitWidth) + Style.space(30)
            height: Style.space(30)
            radius: height / 2
            hovered: editMa.containsMouse

            Text {
              id: editTxt
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: strings.t("editControls")
              color: root.primaryText
              font.family: root.uiFont
              font.pixelSize: Style.space(12.5)
              font.weight: Font.Medium
            }

            MouseArea {
              id: editMa
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                root.close()
                if (root.bar) root.bar.run("omarchy-shell shell toggle omarchy.menu '{\"menu\":\"setup\"}'")
              }
            }
          }
        }
      }

      // ==================== DRILL-DOWN LIQUID GLASS SUBPANEL CARD ====================
      LiquidGlassTile {
        id: subPanelCard
        visible: root.currentView !== "main"
        subpanel: true
        width: parent.width
        height: Math.min(popup.height - popup.barThick - Style.space(30), Math.ceil(subColHeight) + Style.space(32))
        radius: Style.space(26)
        clip: true

        readonly property real subColHeight: root.currentView === "wifi" ? wifiView.implicitHeight
          : root.currentView === "bluetooth" ? btView.implicitHeight
          : root.currentView === "sound" ? soundView.implicitHeight
          : displayView.implicitHeight

        Behavior on height { NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

        // ---------- WI-FI PICKER SUBVIEW ----------
        Column {
          id: wifiView
          visible: root.currentView === "wifi"
          anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(16)
          spacing: Style.space(10)

          RowLayout {
            width: parent.width
            spacing: Style.space(8)

            Rectangle {
              width: Style.space(28); height: Style.space(28); radius: width / 2
              color: wifiBackMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.14)
              Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -0.5; textFormat: Text.PlainText; text: "‹"; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(17); font.bold: true }
              MouseArea { id: wifiBackMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.passwordSsid = ""; root.currentView = "main" } }
            }

            Text { textFormat: Text.PlainText; text: strings.t("wifi"); color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(15); font.weight: Font.DemiBold; Layout.fillWidth: true }

            Rectangle {
              visible: root.wifiOn
              width: Style.space(28); height: Style.space(28); radius: width / 2
              color: wifiScanMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.14)
              Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "󰑐"; color: "#FFFFFF"; opacity: root.wifiScanning ? 0.45 : 0.9; font.family: Style.font.family; font.pixelSize: Style.space(14) }
              MouseArea { id: wifiScanMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refreshWifiList(true) }
            }

            MacSwitch {
              checked: root.wifiOn
              onToggled: {
                if (!root.bar) return
                var next = root.wifiOn ? "off" : "on"
                root.wifiOn = !root.wifiOn
                root.bar.run("nmcli radio wifi " + next)
                postToggleRefresh.restart()
              }
            }
          }

          // Inline Password Prompt
          Rectangle {
            visible: root.passwordSsid !== ""
            width: parent.width
            implicitHeight: visible ? passCol.implicitHeight + Style.space(20) : 0
            radius: Style.space(14)
            color: Qt.rgba(1, 1, 1, 0.10)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.34)

            Column {
              id: passCol
              anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(10)
              spacing: Style.space(8)

              Text { textFormat: Text.PlainText; text: root.passwordSsid; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(13); font.weight: Font.DemiBold }

              Rectangle {
                width: parent.width; height: Style.space(34); radius: Style.space(10)
                color: Qt.rgba(0, 0, 0, 0.32)
                border.width: 1; border.color: wifiPassInput.activeFocus ? root.appleBlue : Qt.rgba(1, 1, 1, 0.20)

                TextInput {
                  id: wifiPassInput
                  anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(30)
                  verticalAlignment: TextInput.AlignVCenter
                  echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                  color: "#FFFFFF"
                  selectionColor: Qt.rgba(0, 0.48, 1, 0.45)
                  font.family: root.uiFont; font.pixelSize: Style.space(13); clip: true
                  onAccepted: root.submitWifiPassword()
                  Keys.onEscapePressed: root.passwordSsid = ""

                  Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: wifiPassInput.text.length === 0; textFormat: Text.PlainText; text: strings.t("passwordPlaceholder"); color: root.tertiaryText; font.family: root.uiFont; font.pixelSize: Style.space(12.5) }
                }

                Text {
                  anchors.right: parent.right; anchors.rightMargin: Style.space(8); anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText; text: root.showPassword ? "󰈉" : "󰈈"; color: root.secondaryText; font.family: Style.font.family; font.pixelSize: Style.space(14)
                  MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.showPassword = !root.showPassword }
                }
              }

              Text { visible: root.wifiError !== ""; width: parent.width; textFormat: Text.PlainText; text: root.wifiError; color: root.appleRed; wrapMode: Text.Wrap; font.family: root.uiFont; font.pixelSize: Style.space(11) }

              RowLayout {
                width: parent.width
                Item { Layout.fillWidth: true }
                Rectangle {
                  implicitWidth: cancelTxt.implicitWidth + Style.space(20); implicitHeight: Style.space(28); radius: height / 2
                  color: cancelPassMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.14)
                  Text { id: cancelTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: strings.t("cancel"); color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(12) }
                  MouseArea { id: cancelPassMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.passwordSsid = "" }
                }
                Rectangle {
                  implicitWidth: joinTxt.implicitWidth + Style.space(24); implicitHeight: Style.space(28); radius: height / 2; color: "#FFFFFF"
                  Text { id: joinTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: strings.t("join"); color: root.appleBlue; font.family: root.uiFont; font.pixelSize: Style.space(12); font.weight: Font.Bold }
                  MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.submitWifiPassword() }
                }
              }
            }
          }

          Flickable {
            visible: root.wifiOn
            width: parent.width
            height: Math.min(Style.space(250), Math.max(Style.space(44), wifiListCol.implicitHeight))
            contentWidth: width; contentHeight: wifiListCol.implicitHeight; clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
              id: wifiListCol
              width: parent.width
              spacing: Style.space(5)

              Repeater {
                model: root.wifiNetworks

                Rectangle {
                  required property var modelData
                  readonly property bool isConnecting: root.connectingSsid === modelData.ssid
                  width: parent.width; height: Style.space(44); radius: Style.space(14)
                  color: modelData.active ? Qt.rgba(1, 1, 1, 0.18) : (netMa.containsMouse ? root.glassRowHover : root.glassRowFill)
                  border.width: modelData.active ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.30)

                  RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10); spacing: Style.space(10)

                    Rectangle {
                      width: Style.space(28); height: Style.space(28); radius: width / 2
                      color: modelData.active ? "#FFFFFF" : root.inactiveCircle
                      MacWifiIcon {
                        anchors.centerIn: parent
                        width: Style.space(16)
                        height: Style.space(14)
                        blue: modelData.active
                        enabled: true
                        connected: true
                        signal: modelData.signal
                      }
                    }

                    Column {
                      Layout.fillWidth: true; spacing: 1
                      Text { width: parent.width; textFormat: Text.PlainText; text: modelData.ssid; elide: Text.ElideRight; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(13); font.weight: modelData.active ? Font.DemiBold : Font.Medium }
                      Text { visible: modelData.active || isConnecting; textFormat: Text.PlainText; text: isConnecting ? strings.t("connecting") : strings.t("connected"); color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(10.5) }
                    }

                    SfIcon {
                      visible: modelData.secured && !modelData.active
                      iconSize: Style.space(12)
                      icon: "lock-fill"
                      opacity: 0.72
                    }

                    Rectangle {
                      visible: modelData.active
                      implicitWidth: discTxt.implicitWidth + Style.space(14); implicitHeight: Style.space(24); radius: height / 2
                      color: discMa.containsMouse ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.16)
                      Text { id: discTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: strings.t("disconnect"); color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(11); font.weight: Font.Medium }
                      MouseArea { id: discMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.disconnectWifi(modelData.ssid) }
                    }
                  }

                  MouseArea { id: netMa; anchors.fill: parent; enabled: !modelData.active; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.connectWifi(modelData) }
                }
              }

              Text { visible: root.wifiNetworks.length === 0; width: parent.width; horizontalAlignment: Text.AlignHCenter; topPadding: Style.space(12); textFormat: Text.PlainText; text: root.wifiScanning ? strings.t("connecting") : strings.t("noNetworks"); color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(12.5) }
            }
          }

          Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.16) }

          // Omarchy's network tools, kept from its network panel.
          Rectangle {
            width: parent.width; height: Style.space(32); radius: Style.space(10)
            color: wifiQrMa.containsMouse ? root.glassRowHover : "transparent"
            Text { anchors.left: parent.left; anchors.leftMargin: Style.space(8); anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: "Share Network with QR Code…"; color: "#FFFFFF"; opacity: 0.9; font.family: root.uiFont; font.pixelSize: Style.space(12.5) }
            MouseArea { id: wifiQrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); if (root.bar) root.bar.run("omarchy-shell shell summon omarchy.wifiqr '{}'") } }
          }
          Rectangle {
            width: parent.width; height: Style.space(32); radius: Style.space(10)
            color: wifiSpeedMa.containsMouse ? root.glassRowHover : "transparent"
            Text { anchors.left: parent.left; anchors.leftMargin: Style.space(8); anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: "Run Speed Test…"; color: "#FFFFFF"; opacity: 0.9; font.family: root.uiFont; font.pixelSize: Style.space(12.5) }
            MouseArea { id: wifiSpeedMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); if (root.bar) root.bar.run("omarchy-shell shell summon omarchy.speedtest '{}'") } }
          }
          Rectangle {
            width: parent.width; height: Style.space(32); radius: Style.space(10)
            color: wifiSetMa.containsMouse ? root.glassRowHover : "transparent"
            Text { anchors.left: parent.left; anchors.leftMargin: Style.space(8); anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: strings.t("wifiSettings"); color: "#FFFFFF"; opacity: 0.92; font.family: root.uiFont; font.pixelSize: Style.space(12.5) }
            MouseArea { id: wifiSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); if (root.bar) root.bar.run("omarchy-shell omarchy.network toggle 2>/dev/null || omarchy-launch-floating-terminal-with-presentation nmtui") } }
          }
        }

        // ---------- BLUETOOTH SUBVIEW ----------
        Column {
          id: btView
          visible: root.currentView === "bluetooth"
          anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(16)
          spacing: Style.space(10)

          RowLayout {
            width: parent.width; spacing: Style.space(8)
            Rectangle {
              width: Style.space(28); height: Style.space(28); radius: width / 2
              color: btBackMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.14)
              Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -0.5; textFormat: Text.PlainText; text: "‹"; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(17); font.bold: true }
              MouseArea { id: btBackMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.currentView = "main" }
            }
            Text { textFormat: Text.PlainText; text: strings.t("bluetooth"); color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(15); font.weight: Font.DemiBold; Layout.fillWidth: true }
            Rectangle {
              visible: root.btOn
              width: Style.space(28); height: Style.space(28); radius: width / 2
              color: btScanMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.14)
              Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "󰑐"; color: "#FFFFFF"; font.family: Style.font.family; font.pixelSize: Style.space(14) }
              MouseArea { id: btScanMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refreshBtDevices() }
            }
            MacSwitch {
              checked: root.btOn
              onToggled: {
                if (!root.bar) return
                var next = root.btOn ? "off" : "on"
                root.btOn = !root.btOn
                root.bar.run("bluetoothctl power " + next)
                postToggleRefresh.restart()
              }
            }
          }

          Flickable {
            visible: root.btOn
            width: parent.width
            height: Math.min(Style.space(240), Math.max(Style.space(44), btListCol.implicitHeight))
            contentWidth: width; contentHeight: btListCol.implicitHeight; clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
              id: btListCol
              width: parent.width
              spacing: Style.space(5)

              Repeater {
                model: root.btDevices
                Rectangle {
                  required property var modelData
                  readonly property bool busy: root.btBusyMac === modelData.mac
                  width: parent.width; height: Style.space(44); radius: Style.space(14)
                  color: modelData.connected ? Qt.rgba(1, 1, 1, 0.18) : (btDevMa.containsMouse ? root.glassRowHover : root.glassRowFill)
                  border.width: modelData.connected ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.30)

                  RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10); spacing: Style.space(10)
                    Rectangle {
                      width: Style.space(28); height: Style.space(28); radius: width / 2
                      color: modelData.connected ? "#FFFFFF" : root.inactiveCircle
                      readonly property bool isAirPods: root.airpodsBattery(modelData.mac) !== null
                      Text { visible: !parent.isAirPods; anchors.centerIn: parent; textFormat: Text.PlainText; text: root.btDeviceGlyph(modelData.icon); color: modelData.connected ? root.appleBlue : "#FFFFFF"; font.family: Style.font.family; font.pixelSize: Style.space(14) }
                      Image { visible: parent.isAirPods; anchors.centerIn: parent; width: Style.space(17); height: Style.space(17); source: parent.isAirPods ? root.sfDir + "airpodspro-blue.svg" : ""; sourceSize: Qt.size(64, 64); fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true }
                    }
                    Column {
                      Layout.fillWidth: true; spacing: 1
                      Text { width: parent.width; textFormat: Text.PlainText; text: modelData.name; elide: Text.ElideRight; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(13); font.weight: modelData.connected ? Font.DemiBold : Font.Medium }
                      Text { visible: (modelData.connected || busy) && !podsDetail.visible; textFormat: Text.PlainText; text: busy ? strings.t("connecting") : (strings.t("connected") + (modelData.battery ? (" · " + modelData.battery + "%") : "")); color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(10.5) }
                      Row {
                        id: podsDetail
                        readonly property var pods: (modelData.connected && !busy) ? root.airpodsBattery(modelData.mac) : null
                        visible: pods !== null
                        spacing: Style.space(3)
                        PodBadge { visible: !!podsDetail.pods && podsDetail.pods.left >= 0; letter: strings.t("airpodsLeft"); anchors.verticalCenter: parent.verticalCenter }
                        Text { visible: !!podsDetail.pods && podsDetail.pods.left >= 0; rightPadding: Style.space(5); textFormat: Text.PlainText; text: podsDetail.pods ? Commons.I18n.formatNumber(podsDetail.pods.left) + "%" : ""; color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(10.5) }
                        PodBadge { visible: !!podsDetail.pods && podsDetail.pods.right >= 0; letter: strings.t("airpodsRight"); anchors.verticalCenter: parent.verticalCenter }
                        Text { visible: !!podsDetail.pods && podsDetail.pods.right >= 0; textFormat: Text.PlainText; text: podsDetail.pods ? Commons.I18n.formatNumber(podsDetail.pods.right) + "%" : ""; color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(10.5) }
                        Text { visible: !!podsDetail.pods && podsDetail.pods.kase >= 0; leftPadding: Style.space(4); textFormat: Text.PlainText; text: podsDetail.pods ? "|  " + strings.t("airpodsCase").arg(Commons.I18n.formatNumber(podsDetail.pods.kase)) : ""; color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(10.5) }
                      }
                    }
                  }
                  MouseArea { id: btDevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleBtDevice(modelData) }
                }
              }

              Text { visible: root.btDevices.length === 0; width: parent.width; horizontalAlignment: Text.AlignHCenter; topPadding: Style.space(12); textFormat: Text.PlainText; text: strings.t("noDevices"); color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(12.5) }
            }
          }

          Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.16) }

          Rectangle {
            width: parent.width; height: Style.space(32); radius: Style.space(10)
            color: btSetMa.containsMouse ? root.glassRowHover : "transparent"
            Text { anchors.left: parent.left; anchors.leftMargin: Style.space(8); anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: strings.t("bluetoothSettings"); color: "#FFFFFF"; opacity: 0.92; font.family: root.uiFont; font.pixelSize: Style.space(12.5) }
            MouseArea { id: btSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); if (root.bar) root.bar.run("omarchy-shell omarchy.bluetooth toggle") } }
          }
        }

        // ---------- SOUND OUTPUT / INPUT SUBVIEW ----------
        Column {
          id: soundView
          visible: root.currentView === "sound"
          anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(16)
          spacing: Style.space(10)

          RowLayout {
            width: parent.width; spacing: Style.space(8)
            Rectangle {
              width: Style.space(28); height: Style.space(28); radius: width / 2
              color: sndBackMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.14)
              Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -0.5; textFormat: Text.PlainText; text: "‹"; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(17); font.bold: true }
              MouseArea { id: sndBackMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.currentView = "main" }
            }
            Text { textFormat: Text.PlainText; text: strings.t("sound"); color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(15); font.weight: Font.DemiBold; Layout.fillWidth: true }
            Text { textFormat: Text.PlainText; text: root.audioMuted ? strings.t("muted") : (Commons.I18n.formatNumber(root.volumePct) + "%"); color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(12) }
          }

          RowLayout {
            width: parent.width; spacing: Style.space(10)
            Item {
              implicitWidth: Style.space(16); implicitHeight: Style.space(16)
              SfIcon { anchors.centerIn: parent; width: Style.space(15); height: Style.space(15); icon: root.audioMuted ? "speaker-slash-fill" : "speaker-fill" }
              MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleMute() }
            }
            TahoeSlider { Layout.fillWidth: true; value: root.audioVol; dimmed: root.audioMuted; onMoved: function(v) { root.setVolume(v) } }
            SfIcon { Layout.preferredWidth: Style.space(20); Layout.preferredHeight: Style.space(18); icon: "speaker-3-fill" }
          }

          Flickable {
            width: parent.width
            height: Math.min(Style.space(310), soundDevicesCol.implicitHeight)
            contentWidth: width
            contentHeight: soundDevicesCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
              id: soundDevicesCol
              width: parent.width
              spacing: Style.space(8)

              Text { textFormat: Text.PlainText; text: strings.t("output"); color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(11.5); font.weight: Font.DemiBold }

              Column {
                width: parent.width; spacing: Style.space(5)
                Repeater {
                  model: root.audioOutputs
                  Rectangle {
                    required property var modelData
                    readonly property bool active: modelData.active === true
                    readonly property string sfIconName: root.audioKindSfIcon(modelData.kind, active)
                    width: parent.width; height: Style.space(44); radius: Style.space(14)
                    color: active ? Qt.rgba(1, 1, 1, 0.18) : (outMa.containsMouse ? root.glassRowHover : root.glassRowFill)
                    border.width: active ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.30)
                    RowLayout {
                      anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(11); spacing: Style.space(10)
                      Rectangle {
                        width: Style.space(28); height: Style.space(28); radius: width / 2
                        color: active ? "#FFFFFF" : root.inactiveCircle
                        SfIcon {
                          visible: sfIconName !== ""
                          anchors.centerIn: parent
                          iconSize: Style.space(15)
                          icon: sfIconName
                        }
                        Text {
                          visible: sfIconName === ""
                          anchors.centerIn: parent
                          textFormat: Text.PlainText
                          text: root.audioKindGlyph(modelData.kind)
                          color: active ? root.appleBlue : "#FFFFFF"
                          font.family: Style.font.family
                          font.pixelSize: Style.space(14)
                        }
                      }
                      Column {
                        Layout.fillWidth: true; spacing: 1
                        Text { width: parent.width; textFormat: Text.PlainText; text: modelData.label; elide: Text.ElideRight; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(13); font.weight: active ? Font.DemiBold : Font.Medium }
                        Text { visible: modelData.sublabel !== ""; width: parent.width; textFormat: Text.PlainText; text: modelData.sublabel; elide: Text.ElideRight; color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(10.5) }
                      }
                      Text { visible: active; textFormat: Text.PlainText; text: "✓"; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(13.5); font.bold: true }
                    }
                    MouseArea { id: outMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selectAudioOutput(modelData) }
                  }
                }
                Text { visible: root.audioOutputs.length === 0; width: parent.width; horizontalAlignment: Text.AlignHCenter; topPadding: Style.space(6); textFormat: Text.PlainText; text: strings.t("noOutputs"); color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(12) }
              }

              Rectangle { visible: root.audioInputs.length > 0; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.12) }

              RowLayout {
                visible: root.audioInputs.length > 0
                width: parent.width
                spacing: Style.space(8)
                Text { textFormat: Text.PlainText; text: strings.t("input"); color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(11.5); font.weight: Font.DemiBold; Layout.fillWidth: true }
                Text { textFormat: Text.PlainText; text: root.inputMuted ? strings.t("muted") : (Commons.I18n.formatNumber(root.inputPct) + "%"); color: root.inputMuted ? root.appleRed : root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(11) }
              }

              RowLayout {
                visible: root.audioInputs.length > 0
                width: parent.width; spacing: Style.space(10)
                Item {
                  implicitWidth: Style.space(18); implicitHeight: Style.space(18)
                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: root.inputMuted ? "󰍭" : "󰍬"
                    color: root.inputMuted ? root.appleRed : "#FFFFFF"
                    font.family: Style.font.family
                    font.pixelSize: Style.space(14)
                  }
                  MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleInputMute() }
                }
                TahoeSlider { Layout.fillWidth: true; value: root.inputVol; dimmed: root.inputMuted; onMoved: function(v) { root.setInputVolume(v) } }
              }

              Column {
                visible: root.audioInputs.length > 0
                width: parent.width; spacing: Style.space(5)
                Repeater {
                  model: root.audioInputs
                  Rectangle {
                    required property var modelData
                    readonly property bool active: modelData.active === true
                    readonly property string sfIconName: root.audioKindSfIcon(modelData.kind, active)
                    width: parent.width; height: Style.space(42); radius: Style.space(14)
                    color: active ? Qt.rgba(1, 1, 1, 0.18) : (inMa.containsMouse ? root.glassRowHover : root.glassRowFill)
                    border.width: active ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.30)
                    RowLayout {
                      anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(11); spacing: Style.space(10)
                      Rectangle {
                        width: Style.space(26); height: Style.space(26); radius: width / 2
                        color: active ? "#FFFFFF" : root.inactiveCircle
                        SfIcon {
                          visible: sfIconName !== ""
                          anchors.centerIn: parent
                          iconSize: Style.space(14)
                          icon: sfIconName
                        }
                        Text {
                          visible: sfIconName === ""
                          anchors.centerIn: parent
                          textFormat: Text.PlainText
                          text: root.audioKindGlyph(modelData.kind)
                          color: active ? root.appleBlue : "#FFFFFF"
                          font.family: Style.font.family
                          font.pixelSize: Style.space(13)
                        }
                      }
                      Column {
                        Layout.fillWidth: true; spacing: 1
                        Text { width: parent.width; textFormat: Text.PlainText; text: modelData.label; elide: Text.ElideRight; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(12.5); font.weight: active ? Font.DemiBold : Font.Medium }
                        Text { visible: modelData.sublabel !== ""; width: parent.width; textFormat: Text.PlainText; text: modelData.sublabel; elide: Text.ElideRight; color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(10.5) }
                      }
                      Text { visible: active; textFormat: Text.PlainText; text: "✓"; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(13.5); font.bold: true }
                    }
                    MouseArea { id: inMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selectAudioInput(modelData) }
                  }
                }
              }
            }
          }

          Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.16) }

          Rectangle {
            width: parent.width; height: Style.space(32); radius: Style.space(10)
            color: sndSetMa.containsMouse ? root.glassRowHover : "transparent"
            Text { anchors.left: parent.left; anchors.leftMargin: Style.space(8); anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: strings.t("soundSettings"); color: "#FFFFFF"; opacity: 0.92; font.family: root.uiFont; font.pixelSize: Style.space(12.5) }
            MouseArea { id: sndSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); if (root.bar) root.bar.run("omarchy-shell omarchy.audio toggle") } }
          }
        }

        // ---------- DISPLAY SUBVIEW ----------
        Column {
          id: displayView
          visible: root.currentView === "display"
          anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(16)
          spacing: Style.space(12)

          RowLayout {
            width: parent.width; spacing: Style.space(8)
            Rectangle {
              width: Style.space(28); height: Style.space(28); radius: width / 2
              color: dispBackMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.14)
              Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -0.5; textFormat: Text.PlainText; text: "‹"; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(17); font.bold: true }
              MouseArea { id: dispBackMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.currentView = "main" }
            }
            Text { textFormat: Text.PlainText; text: strings.t("display"); color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(15); font.weight: Font.DemiBold; Layout.fillWidth: true }
            Text { textFormat: Text.PlainText; text: Commons.I18n.formatNumber(root.brightnessPct) + "%"; color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(12) }
          }

          RowLayout {
            width: parent.width; spacing: Style.space(10)
            SfIcon { iconSize: Style.space(15); icon: "sun-min-fill"; opacity: 0.85 }
            TahoeSlider { Layout.fillWidth: true; value: root.brightnessPct / 100.0; onMoved: function(v) { root.applyBrightness(Math.max(2, v * 100)) } }
            SfIcon { iconSize: Style.space(19); icon: "sun-max-fill" }
          }

          Rectangle {
            width: parent.width; height: Style.space(48); radius: Style.space(14)
            color: root.glassRowFill; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
            RowLayout {
              anchors.fill: parent; anchors.leftMargin: Style.space(12); anchors.rightMargin: Style.space(12); spacing: Style.space(10)
              Rectangle {
                width: Style.space(30); height: Style.space(30); radius: width / 2
                color: root.nightLightOn ? "#FFFFFF" : root.inactiveCircle
                Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "󰖔"; color: root.nightLightOn ? root.appleAmber : "#FFFFFF"; font.family: Style.font.family; font.pixelSize: Style.space(15) }
              }
              Text { textFormat: Text.PlainText; text: strings.t("nightShift"); color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(13); font.weight: Font.Medium; Layout.fillWidth: true }
              MacSwitch {
                checked: root.nightLightOn
                onToggled: {
                  if (!root.bar) return
                  root.nightLightOn = !root.nightLightOn
                  root.bar.run("omarchy-toggle-nightlight")
                  postToggleRefresh.restart()
                }
              }
            }
          }

          Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.16) }

          Rectangle {
            width: parent.width; height: Style.space(32); radius: Style.space(10)
            color: dispSetMa.containsMouse ? root.glassRowHover : "transparent"
            Text { anchors.left: parent.left; anchors.leftMargin: Style.space(8); anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: strings.t("displaySettings"); color: "#FFFFFF"; opacity: 0.92; font.family: root.uiFont; font.pixelSize: Style.space(12.5) }
            MouseArea { id: dispSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); if (root.bar) root.bar.run("omarchy-shell omarchy.monitor toggle") } }
          }
        }
      }
    }
  }
}
