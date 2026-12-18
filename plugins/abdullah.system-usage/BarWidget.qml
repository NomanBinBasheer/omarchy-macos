import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "abdullah.system-usage"

  property var previousSamples: ({})
  property var cpu: null
  property var cpuHistory: []
  property var ramHistory: []
  function pushHistory(list, value) {
    var next = list.concat([Math.max(0, Math.min(100, Number(value) || 0))])
    return next.length > 60 ? next.slice(next.length - 60) : next
  }
  property var coreRows: []
  property var ram: null
  property var processor: ({model: "Processor", frequency: "Unavailable"})
  property string load: "Unavailable"
  property string uptimeText: "Unavailable"
  property string governor: "Unavailable"
  property string powerProfile: ""
  property string scalingDriver: ""
  property string preference: "Unavailable"
  property var throttleValues: null
  property string throttling: "Measuring..."
  property var processSnapshot: null
  property var consumers: null
  property var pressure: null
  readonly property var consumerRows: consumers ? (cpuPanel ? (consumers.ready ? consumers.cpu : []) : consumers.memory) : []
  readonly property var profileInfo: Model.powerState(powerProfile, governor, scalingDriver)
  property string temperaturePath: ""
  property string temperature: "Unavailable"
  property bool opened: false
  property string panelKind: "cpu"
  readonly property bool cpuPanel: panelKind === "cpu"

  // macOS 26 Tahoe Liquid Glass design tokens
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"
  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color barFg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color appleBlue: "#0A84FF"
  readonly property color applePurple: "#BF5AF2"
  readonly property color appleGreen: "#30D158"
  readonly property color appleAmber: "#FF9F0A"
  readonly property color appleRed: "#FF453A"
  readonly property color appleCyan: "#64D2FF"
  readonly property color glassFill: Qt.rgba(0.11, 0.16, 0.24, 0.62)
  readonly property color glassFillHover: Qt.rgba(0.17, 0.23, 0.33, 0.72)
  readonly property color textPrimary: "#FFFFFF"
  readonly property color textSecondary: Qt.rgba(1, 1, 1, 0.76)
  readonly property color textMuted: Qt.rgba(1, 1, 1, 0.54)
  readonly property color barPillHover: Qt.rgba(1, 1, 1, 0.14)
  readonly property color barPillActive: Qt.rgba(1, 1, 1, 0.22)

  readonly property real activePct: cpuPanel ? (cpu === null ? 0 : Number(cpu)) : (ram ? Number(ram.percent) : 0)
  readonly property color activeAccent: activePct >= 90 ? appleRed : (activePct >= 75 ? appleAmber : (cpuPanel ? appleBlue : applePurple))

  readonly property var highlightTiles: cpuPanel ? [
    { label: "Clock", value: processor.frequency, icon: "gauge", badge: appleBlue },
    { label: "Temp", value: temperature, icon: "thermometer", badge: (parseInt(temperature, 10) >= 80 ? appleRed : appleAmber) },
    { label: "Load", value: load, icon: "chart-bar-fill", badge: appleGreen },
    { label: "Uptime", value: uptimeText, icon: "clock-fill", badge: appleCyan }
  ] : [
    { label: "Used", value: ram ? ram.used + " GiB" : "--", icon: "layers-fill", badge: applePurple },
    { label: "Available", value: ram ? ram.available + " GiB" : "--", icon: "checkmark-shield-fill", badge: appleGreen },
    { label: "File Cache", value: ram ? ram.cache + " GiB" : "--", icon: "gauge", badge: appleBlue },
    { label: "Swap", value: ram ? ram.swap + " / " + ram.swapTotal + " GiB" : "--", icon: "bolt-fill", badge: appleAmber }
  ]

  readonly property var detailRows: cpuPanel ? [
    { label: "Logical CPUs", value: String(coreRows.length), pill: "" },
    { label: "Power Profile", value: profileInfo.profile, pill: "blue" },
    { label: "Power Preference", value: preference, pill: "" },
    { label: "Thermal Throttling", value: throttling, pill: (throttling === "No new events" ? "green" : "") }
  ] : [
    { label: "Free", value: ram ? ram.free + " GiB" : "--", pill: "" },
    { label: "Shared Memory", value: ram ? ram.shared + " GiB" : "--", pill: "" },
    { label: "Memory Stalls (10s)", value: pressure ? pressure.some : "Unavailable", pill: "" },
    { label: "Full Stalls (10s)", value: pressure ? pressure.full : "Unavailable", pill: "" }
  ]

  function refreshDetails() {
    if (!processProc.running) processProc.running = true
    if (cpuPanel) {
      processorFile.reload()
      loadFile.reload()
      uptimeFile.reload()
      governorFile.reload()
      driverFile.reload()
      preferenceFile.reload()
      if (!throttleProc.running) throttleProc.running = true
      if (!powerProfileProc.running) powerProfileProc.running = true
      if (temperaturePath) temperatureFile.reload()
    } else {
      memoryFile.reload()
      pressureFile.reload()
    }
  }

  function open(kind) {
    var wasOpened = opened
    if (!opened) { processSnapshot = null; consumers = null }
    scroll.contentY = 0
    if (!opened || panelKind !== kind) {
      throttleValues = null
      throttling = "Measuring..."
    }
    panelKind = kind === "memory" ? "memory" : "cpu"
    opened = true
    if (!wasOpened) popup.refreshAnchor()
    refreshDetails()
  }

  function close() { opened = false }

  function togglePanel(kind) {
    if (opened && (!kind || panelKind === kind)) close()
    else open(kind || panelKind)
  }

  onOpenedChanged: {
    if (!root.bar) return
    if (opened) {
      root.bar.requestPopout(popupOwner)
      Qt.callLater(function() { keys.forceActiveFocus() })
    } else if (root.bar.activePopout === popupOwner) {
      root.bar.releasePopout(popupOwner)
    }
  }

  Component.onCompleted: sensorDiscovery.running = true

  QtObject {
    id: popupOwner
    function close() { root.close() }
  }

  FileView {
    id: cpuFile
    path: "/proc/stat"
    onLoaded: {
      var samples = Model.cpuSamples(text())
      root.cpu = Model.cpuPercent(root.previousSamples.cpu, samples.cpu)
      if (root.cpu !== null) root.cpuHistory = root.pushHistory(root.cpuHistory, root.cpu)
      root.coreRows = Object.keys(samples).filter(function(name) { return name !== "cpu" }).map(function(name) {
        return {name: name, percent: Model.cpuPercent(root.previousSamples[name], samples[name])}
      })
      root.previousSamples = samples
    }
  }
  FileView {
    id: memoryFile
    path: "/proc/meminfo"
    onLoaded: {
      root.ram = Model.memory(text())
      if (root.ram) root.ramHistory = root.pushHistory(root.ramHistory, root.ram.percent)
    }
  }
  FileView {
    id: processorFile
    path: "/proc/cpuinfo"
    onLoaded: root.processor = Model.cpuInfo(text())
  }
  FileView {
    id: loadFile
    path: "/proc/loadavg"
    onLoaded: root.load = Model.loadAverage(text())
  }
  FileView {
    id: uptimeFile
    path: "/proc/uptime"
    onLoaded: root.uptimeText = Model.uptime(text())
  }
  FileView {
    id: driverFile
    path: "/sys/devices/system/cpu/cpu0/cpufreq/scaling_driver"
    printErrors: false
    onLoaded: root.scalingDriver = text().trim()
    onLoadFailed: root.scalingDriver = ""
  }
  Process {
    id: powerProfileProc
    command: ["timeout", "2s", "powerprofilesctl", "get"]
    stdout: StdioCollector { onStreamFinished: root.powerProfile = text.trim() }
    onExited: function(exitCode) { if (exitCode !== 0) root.powerProfile = "" }
  }
  FileView {
    id: governorFile
    path: "/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"
    printErrors: false
    onLoaded: root.governor = text().trim() || "Unavailable"
    onLoadFailed: root.governor = "Unavailable"
  }
  FileView {
    id: preferenceFile
    path: "/sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference"
    printErrors: false
    onLoaded: root.preference = Model.powerPreference(text())
    onLoadFailed: root.preference = "Unavailable"
  }
  Process {
    id: throttleProc
    command: ["bash", "-c", "for f in /sys/devices/system/cpu/cpu[0-9]*/thermal_throttle/*_throttle_count /sys/devices/system/cpu/cpu[0-9]*/thermal_throttle/*_throttle_total_time_ms; do if [ -r \"$f\" ]; then read -r value < \"$f\"; printf '%s %s\\n' \"$f\" \"$value\"; fi; done"]
    stdout: StdioCollector {
      onStreamFinished: {
        var sample = Model.throttleSample(text, root.throttleValues)
        root.throttleValues = sample.values
        root.throttling = sample.status
      }
    }
    onExited: function(exitCode) { if (exitCode !== 0) { root.throttleValues = null; root.throttling = "Unavailable" } }
  }
  Process {
    id: sensorDiscovery
    command: ["bash", "-c", "for d in /sys/class/hwmon/hwmon*; do case $(cat \"$d/name\" 2>/dev/null) in coretemp|k10temp|zenpower|cpu_thermal) if [ -r \"$d/temp1_input\" ]; then printf '%s' \"$d/temp1_input\"; break; fi;; esac; done"]
    stdout: StdioCollector { onStreamFinished: root.temperaturePath = text.trim() }
  }
  Process {
    id: processProc
    command: ["bash", decodeURIComponent(Qt.resolvedUrl("processes.sh").toString().replace(/^file:\/\//, ""))]
    stdout: StdioCollector {
      onStreamFinished: {
        root.consumers = Model.processUsage(text, root.processSnapshot)
        root.processSnapshot = root.consumers ? root.consumers.snapshot : null
      }
    }
    onExited: function(exitCode) { if (exitCode !== 0) { root.consumers = null; root.processSnapshot = null } }
  }
  FileView {
    id: pressureFile
    path: "/proc/pressure/memory"
    printErrors: false
    onLoaded: root.pressure = Model.memoryPressure(text())
    onLoadFailed: root.pressure = null
  }
  FileView {
    id: temperatureFile
    path: root.temperaturePath
    printErrors: false
    onLoaded: {
      var value = Number(text().trim())
      root.temperature = isFinite(value) && value > 0 ? Math.round(value / 1000) + "°C" : "Unavailable"
    }
    onLoadFailed: root.temperature = "Unavailable"
  }

  Timer {
    interval: 1000
    running: true
    repeat: true
    onTriggered: {
      cpuFile.reload()
      memoryFile.reload()
      if (root.opened) root.refreshDetails()
    }
  }

  IpcHandler {
    target: "abdullah.system-usage"
    function openCpu(): void { root.open("cpu") }
    function openMemory(): void { root.open("memory") }
    function close(): void { root.close() }
  }

  // ==================== REUSABLE APPLE LIQUID GLASS SURFACE ====================
  component LiquidGlassTile: Rectangle {
    id: tile
    property bool hovered: false
    color: hovered ? root.glassFillHover : root.glassFill
    border.width: 0
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    Rectangle {
      anchors.fill: parent
      radius: tile.radius
      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.11) }
        GradientStop { position: 0.28; color: Qt.rgba(1, 1, 1, 0.02) }
        GradientStop { position: 0.78; color: Qt.rgba(0, 0, 0, 0.03) }
        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.07) }
      }
    }

    Canvas {
      id: rimCanvas
      anchors.fill: parent
      antialiasing: true
      renderStrategy: Canvas.Cooperative
      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()
      Connections { target: tile; function onRadiusChanged() { rimCanvas.requestPaint() } }
      onPaint: {
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        var w = width, h = height
        if (w <= 4 || h <= 4) return
        var r = Math.min(tile.radius, w / 2 - 1, h / 2 - 1)
        ctx.beginPath()
        ctx.roundedRect(0.5, 0.5, w - 1, h - 1, r, r)
        ctx.strokeStyle = "rgba(0, 0, 0, 0.24)"
        ctx.lineWidth = 1.0
        ctx.stroke()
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

  component SfIcon: Item {
    id: sfWrap
    property string icon: ""
    property real iconSize: Style.space(16)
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

  // ==================== TOP BAR ACTIVITY MONITOR ICON ====================
  readonly property bool barFgIsLight: (barFg.r * 0.299 + barFg.g * 0.587 + barFg.b * 0.114) >= 0.5
  readonly property real peakUsage: Math.max(cpu === null ? 0 : Number(cpu), ram ? Number(ram.percent) : 0)
  readonly property string barTooltip: "Activity Monitor · CPU " + (cpu === null ? "--" : cpu) + "% · RAM " + (ram ? ram.percent : "--") + "%"

  implicitWidth: activityButton.width
  implicitHeight: bar ? bar.barSize : Style.space(28)

  Item {
    id: activityButton
    width: Style.space(30)
    height: Math.max(Style.space(20), root.implicitHeight - Style.space(6))
    anchors.centerIn: parent

    Rectangle {
      anchors.fill: parent
      radius: Style.space(6)
      color: root.opened ? root.barPillActive : "transparent"
      border.width: root.opened ? 1 : 0
      border.color: Qt.rgba(1, 1, 1, 0.28)
      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    }

    // Live CPU sparkline (last 30 s), like an iStat Menus graph.
    Canvas {
      id: barSpark
      anchors.centerIn: parent
      width: Style.space(22)
      height: Style.space(13)
      opacity: root.opened ? 1.0 : 0.92
      scale: activityMa.pressed ? 0.92 : 1.0
      Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }
      readonly property var points: root.cpuHistory.slice(-30)
      readonly property color ink: root.bar ? root.bar.barForeground : "white"
      onPointsChanged: requestPaint()
      onInkChanged: requestPaint()
      onPaint: {
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        var pts = points
        var n = 30
        var step = width / (n - 1)
        var x0 = width - (pts.length - 1) * step
        function y(v) { return height - 1 - (height - 2) * v / 100 }
        // Baseline so the graph never looks empty.
        ctx.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.28)
        ctx.lineWidth = 1
        ctx.beginPath(); ctx.moveTo(0, height - 0.5); ctx.lineTo(width, height - 0.5); ctx.stroke()
        if (pts.length < 2) return
        ctx.beginPath()
        ctx.moveTo(x0, height)
        for (var i = 0; i < pts.length; i++) ctx.lineTo(x0 + i * step, y(pts[i]))
        ctx.lineTo(width, height)
        ctx.closePath()
        ctx.fillStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.30)
        ctx.fill()
        ctx.beginPath()
        for (var j = 0; j < pts.length; j++) {
          if (j === 0) ctx.moveTo(x0, y(pts[0])); else ctx.lineTo(x0 + j * step, y(pts[j]))
        }
        ctx.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.95)
        ctx.lineWidth = 1.4
        ctx.lineJoin = "round"
        ctx.stroke()
      }
    }

    // Subtle Apple status dot only when CPU or RAM load is high (>= 85%)
    Rectangle {
      visible: root.peakUsage >= 85
      width: Style.space(5)
      height: Style.space(5)
      radius: width / 2
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.topMargin: Style.space(3)
      anchors.rightMargin: Style.space(3)
      color: root.peakUsage >= 92 ? root.appleRed : root.appleAmber
    }

    MouseArea {
      id: activityMa
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: if (root.bar && !root.opened) root.bar.showTooltip(root, root.barTooltip)
      onExited: if (root.bar) root.bar.hideTooltip(root)
      onClicked: {
        if (root.bar) root.bar.hideTooltip(root)
        root.togglePanel("")
      }
    }
  }

  // ==================== FLOATING MACOS 26 TAHOE SYSTEM MONITOR ====================
  PanelWindow {
    id: popup
    readonly property var anchorWin: root.QsWindow.window
    screen: anchorWin ? anchorWin.screen : null

    visible: root.opened || container.opacity > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-macos-popup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    anchors { top: true; bottom: true; left: true; right: true }

    mask: Region {
      item: root.opened ? dismissBackdrop : null
      Region {
        x: 0; y: 0; width: popup.width; height: root.bar ? root.bar.barSize : 28
        intersection: Intersection.Subtract
      }
    }

    property real anchorCenterX: popup.width - Style.space(340)
    function refreshAnchor() {
      var pt = activityButton.mapToItem(null, activityButton.width / 2, 0)
      if (pt && isFinite(pt.x) && pt.x > 0) anchorCenterX = pt.x
    }

    MouseArea {
      id: dismissBackdrop
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      onClicked: root.close()
    }

    readonly property real barThick: root.bar ? root.bar.barSize : 28
    readonly property int cardWidth: Style.space(388)
    readonly property int maxPanelHeight: Math.max(Style.space(300), popup.height - barThick - Style.space(28))

    Item {
      id: container
      width: popup.cardWidth
      height: Math.min(info.implicitHeight, popup.maxPanelHeight)
      x: Math.max(Style.space(14), Math.min(popup.width - width - Style.space(14), popup.anchorCenterX - width / 2))
      y: popup.barThick + Style.space(10)

      property real shown: root.opened ? 1 : 0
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
      transformOrigin: Item.Top

      PanelKeyCatcher {
        id: keys
        anchors.fill: parent
        onCloseRequested: root.close()
        onMoveRequested: function(dx, dy) {
          if (dx) root.open(root.cpuPanel ? "memory" : "cpu")
          scroll.contentY = Math.max(0, Math.min(Math.max(0, scroll.contentHeight - scroll.height),
            scroll.contentY + dy * Style.space(50)))
        }
        onTabRequested: root.open(root.cpuPanel ? "memory" : "cpu")

        Flickable {
          id: scroll
          anchors.fill: parent
          contentWidth: width
          contentHeight: info.implicitHeight
          clip: contentHeight > height
          boundsBehavior: Flickable.StopAtBounds
          flickableDirection: Flickable.VerticalFlick
          interactive: contentHeight > height

          WheelHandler {
            target: null
            onWheel: function(event) {
              var delta = event.pixelDelta.y || event.angleDelta.y / 120 * Style.space(60)
              scroll.contentY = Math.max(0, Math.min(Math.max(0, scroll.contentHeight - scroll.height), scroll.contentY - delta))
              event.accepted = true
            }
          }

          Column {
            id: info
            width: scroll.width
            spacing: Style.space(10)

            // ==================== CARD 1: HERO LIQUID GLASS CARD ====================
            LiquidGlassTile {
              width: parent.width
              implicitHeight: heroCol.implicitHeight + Style.space(30)
              radius: Style.space(24)

              Column {
                id: heroCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: Style.space(15)
                spacing: Style.space(13)

                // Top Row: Pure white SF circle badge + Title/Model + Segmented CPU|Memory Switch
                Item {
                  width: parent.width
                  implicitHeight: Style.space(42)

                  Rectangle {
                    id: heroBadge
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(42); height: width; radius: width / 2
                    color: "#FFFFFF"
                    SfIcon {
                      anchors.centerIn: parent
                      iconSize: Style.space(22)
                      icon: root.cpuPanel ? "cpu-blue" : "memorychip-purple"
                    }
                  }

                  Column {
                    anchors.left: heroBadge.right; anchors.leftMargin: Style.space(11)
                    anchors.right: segPill.left; anchors.rightMargin: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(1.5)

                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      text: root.cpuPanel ? "CPU" : "Memory"
                      color: root.textPrimary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(16)
                      font.weight: Font.DemiBold
                      font.letterSpacing: -0.25
                      elide: Text.ElideRight
                    }
                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      text: root.cpuPanel ? root.processor.model : (root.ram ? root.ram.total + " GiB total RAM" : "Reading memory…")
                      color: root.textSecondary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(11.5)
                      font.weight: Font.Medium
                      elide: Text.ElideRight
                    }
                  }

                  // macOS Segmented Control (CPU | Memory)
                  Rectangle {
                    id: segPill
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(114)
                    height: Style.space(28)
                    radius: height / 2
                    color: Qt.rgba(0, 0, 0, 0.28)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.16)

                    Rectangle {
                      x: root.cpuPanel ? Style.space(2.5) : parent.width / 2
                      y: Style.space(2.5)
                      width: parent.width / 2 - Style.space(2.5)
                      height: parent.height - Style.space(5)
                      radius: height / 2
                      color: Qt.rgba(1, 1, 1, 0.24)
                      border.width: 0.75
                      border.color: Qt.rgba(1, 1, 1, 0.30)
                      Behavior on x { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
                    }

                    Row {
                      anchors.fill: parent
                      Item {
                        width: parent.width / 2; height: parent.height
                        Text {
                          anchors.centerIn: parent
                          textFormat: Text.PlainText; text: "CPU"
                          color: root.cpuPanel ? "#FFFFFF" : root.textMuted
                          font.family: root.uiFont; font.pixelSize: Style.space(11.5); font.weight: Font.DemiBold
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.open("cpu") }
                      }
                      Item {
                        width: parent.width / 2; height: parent.height
                        Text {
                          anchors.centerIn: parent
                          textFormat: Text.PlainText; text: "RAM"
                          color: !root.cpuPanel ? "#FFFFFF" : root.textMuted
                          font.family: root.uiFont; font.pixelSize: Style.space(11.5); font.weight: Font.DemiBold
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.open("memory") }
                      }
                    }
                  }
                }

                // Big live readout + sleek 6px Tahoe meter
                Column {
                  width: parent.width
                  spacing: Style.space(7)

                  Item {
                    width: parent.width
                    implicitHeight: bigPct.implicitHeight

                    Row {
                      anchors.left: parent.left
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(6)

                      Text {
                        id: bigPct
                        textFormat: Text.PlainText
                        text: root.cpuPanel
                          ? (root.cpu === null ? "--%" : root.cpu + "%")
                          : (root.ram ? root.ram.percent + "%" : "--%")
                        color: "#FFFFFF"
                        font.family: root.uiFont
                        font.pixelSize: Style.space(26)
                        font.weight: Font.Bold
                        font.letterSpacing: -0.6
                      }
                      Text {
                        anchors.baseline: bigPct.baseline
                        textFormat: Text.PlainText
                        text: root.cpuPanel ? "usage" : "used"
                        color: root.textSecondary
                        font.family: root.uiFont
                        font.pixelSize: Style.space(13)
                        font.weight: Font.Medium
                      }
                    }

                    // Live green badge
                    Rectangle {
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      width: liveRow.implicitWidth + Style.space(14)
                      height: Style.space(22)
                      radius: height / 2
                      color: Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.18)
                      border.width: 1
                      border.color: Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.42)

                      Row {
                        id: liveRow
                        anchors.centerIn: parent
                        spacing: Style.space(5)
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Style.space(5.5); height: width; radius: width / 2; color: root.appleGreen }
                        Text { anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: "Live"; color: root.appleGreen; font.family: root.uiFont; font.pixelSize: Style.space(10.5); font.weight: Font.DemiBold }
                      }
                    }
                  }

                  // Live usage over the last minute, in the CPU/RAM accent colour.
                  Canvas {
                    id: usageGraph
                    width: parent.width
                    height: Style.space(42)
                    readonly property var points: root.cpuPanel ? root.cpuHistory : root.ramHistory
                    readonly property color accent: root.activeAccent
                    onPointsChanged: requestPaint()
                    onAccentChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                      var ctx = getContext("2d")
                      ctx.clearRect(0, 0, width, height)
                      var r = Math.min(8, height / 2)
                      // Track
                      ctx.fillStyle = Qt.rgba(1, 1, 1, 0.08)
                      ctx.beginPath(); ctx.roundedRect(0, 0, width, height, r, r); ctx.fill()
                      ctx.strokeStyle = Qt.rgba(1, 1, 1, 0.10)
                      ctx.lineWidth = 1
                      for (var g = 1; g < 4; g++) {
                        var gy = Math.round(height * g / 4) + 0.5
                        ctx.beginPath(); ctx.moveTo(6, gy); ctx.lineTo(width - 6, gy); ctx.stroke()
                      }
                      var pts = points
                      if (pts.length < 2) return
                      var n = 60
                      var step = (width - 2) / (n - 1)
                      var x0 = width - 1 - (pts.length - 1) * step
                      function y(v) { return height - 2 - (height - 6) * v / 100 }
                      ctx.save()
                      ctx.beginPath(); ctx.roundedRect(0, 0, width, height, r, r); ctx.clip()
                      var grad = ctx.createLinearGradient(0, 0, 0, height)
                      grad.addColorStop(0, Qt.rgba(accent.r, accent.g, accent.b, 0.55))
                      grad.addColorStop(1, Qt.rgba(accent.r, accent.g, accent.b, 0.04))
                      ctx.beginPath()
                      ctx.moveTo(x0, height)
                      for (var i = 0; i < pts.length; i++) ctx.lineTo(x0 + i * step, y(pts[i]))
                      ctx.lineTo(width - 1, height)
                      ctx.closePath()
                      ctx.fillStyle = grad
                      ctx.fill()
                      ctx.beginPath()
                      for (var j = 0; j < pts.length; j++) {
                        if (j === 0) ctx.moveTo(x0, y(pts[0])); else ctx.lineTo(x0 + j * step, y(pts[j]))
                      }
                      ctx.strokeStyle = Qt.rgba(accent.r, accent.g, accent.b, 1)
                      ctx.lineWidth = 1.8
                      ctx.lineJoin = "round"
                      ctx.stroke()
                      ctx.restore()
                    }
                  }
                }
              }
            }

            // ==================== CARD 2: METRICS GRID + DETAILS ====================
            LiquidGlassTile {
              width: parent.width
              implicitHeight: metricsCol.implicitHeight + Style.space(28)
              radius: Style.space(22)

              Column {
                id: metricsCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: Style.space(14)
                spacing: Style.space(10)

                // 2x2 Frosted Highlight Sub-Cards with Apple Colored SF Symbol Badges
                Grid {
                  id: hiGrid
                  width: parent.width
                  columns: 2
                  columnSpacing: Style.space(8)
                  rowSpacing: Style.space(8)

                  Repeater {
                    model: root.highlightTiles

                    Rectangle {
                      required property var modelData
                      width: (hiGrid.width - hiGrid.columnSpacing) / 2
                      height: Style.space(54)
                      radius: Style.space(15)
                      color: Qt.rgba(1, 1, 1, 0.08)
                      border.width: 1
                      border.color: Qt.rgba(1, 1, 1, 0.14)

                      Row {
                        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
                        spacing: Style.space(9)

                        Rectangle {
                          anchors.verticalCenter: parent.verticalCenter
                          width: Style.space(28); height: width; radius: width / 2
                          color: modelData.badge
                          SfIcon { anchors.centerIn: parent; iconSize: Style.space(14); icon: modelData.icon }
                        }

                        Column {
                          anchors.verticalCenter: parent.verticalCenter
                          width: parent.width - Style.space(37)
                          spacing: Style.space(1)

                          Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            text: modelData.label
                            color: root.textMuted
                            font.family: root.uiFont
                            font.pixelSize: Style.space(11)
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                          }
                          Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            text: modelData.value
                            color: root.textPrimary
                            font.family: root.uiFont
                            font.pixelSize: Style.space(13)
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                          }
                        }
                      }
                    }
                  }
                }

                // Hairline divider
                Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.10) }

                // Compact secondary detail rows
                Column {
                  width: parent.width
                  spacing: Style.space(6)

                  Repeater {
                    model: root.detailRows

                    Item {
                      required property var modelData
                      width: metricsCol.width
                      height: Style.space(24)

                      Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: modelData.label
                        color: root.textSecondary
                        font.family: root.uiFont
                        font.pixelSize: Style.space(12.5)
                        font.weight: Font.Medium
                      }

                      Rectangle {
                        visible: modelData.pill !== ""
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: pillVal.implicitWidth + Style.space(16)
                        height: Style.space(21)
                        radius: height / 2
                        color: modelData.pill === "green"
                          ? Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.18)
                          : Qt.rgba(10 / 255, 132 / 255, 1, 0.22)
                        border.width: 1
                        border.color: modelData.pill === "green"
                          ? Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.44)
                          : Qt.rgba(10 / 255, 132 / 255, 1, 0.48)

                        Text {
                          id: pillVal
                          anchors.centerIn: parent
                          textFormat: Text.PlainText
                          text: modelData.value
                          color: modelData.pill === "green" ? root.appleGreen : "#FFFFFF"
                          font.family: root.uiFont
                          font.pixelSize: Style.space(11)
                          font.weight: Font.DemiBold
                        }
                      }

                      Text {
                        visible: modelData.pill === ""
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: modelData.value
                        color: root.textPrimary
                        font.family: root.uiFont
                        font.pixelSize: Style.space(12.5)
                        font.weight: Font.DemiBold
                      }
                    }
                  }
                }
              }
            }

            // ==================== CARD 3: TOP CONSUMERS ====================
            LiquidGlassTile {
              width: parent.width
              implicitHeight: topCol.implicitHeight + Style.space(28)
              radius: Style.space(22)

              Column {
                id: topCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: Style.space(14)
                spacing: Style.space(9)

                Text {
                  textFormat: Text.PlainText
                  text: root.cpuPanel ? "Top CPU Consumers" : "Top Memory Consumers"
                  color: root.textSecondary
                  font.family: root.uiFont
                  font.pixelSize: Style.space(12)
                  font.weight: Font.DemiBold
                }

                Text {
                  visible: !root.consumerRows.length
                  textFormat: Text.PlainText
                  text: root.consumers && root.cpuPanel && !root.consumers.ready ? "Measuring…" : "Reading processes…"
                  color: root.textMuted
                  font.family: root.uiFont
                  font.pixelSize: Style.space(12.5)
                }

                Repeater {
                  model: root.consumerRows

                  Item {
                    required property var modelData
                    required property int index
                    width: topCol.width
                    height: Style.space(28)

                    Rectangle {
                      id: rankDot
                      anchors.left: parent.left
                      anchors.verticalCenter: parent.verticalCenter
                      width: Style.space(22); height: width; radius: width / 2
                      color: Qt.rgba(1, 1, 1, 0.12)
                      border.width: 1
                      border.color: Qt.rgba(1, 1, 1, 0.20)
                      Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: String(index + 1)
                        color: root.textSecondary
                        font.family: root.uiFont
                        font.pixelSize: Style.space(11)
                        font.weight: Font.DemiBold
                      }
                    }

                    Row {
                      anchors.left: rankDot.right; anchors.leftMargin: Style.space(9)
                      anchors.right: valPill.left; anchors.rightMargin: Style.space(8)
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(6)

                      Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.width - (procCnt.visible ? procCnt.width + Style.space(6) : 0))
                        textFormat: Text.PlainText
                        text: modelData.name
                        elide: Text.ElideRight
                        color: root.textPrimary
                        font.family: root.uiFont
                        font.pixelSize: Style.space(13)
                        font.weight: Font.Medium
                      }

                      Rectangle {
                        id: procCnt
                        visible: modelData.count > 1
                        anchors.verticalCenter: parent.verticalCenter
                        width: cntTxt.implicitWidth + Style.space(10)
                        height: Style.space(18)
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.10)
                        Text {
                          id: cntTxt
                          anchors.centerIn: parent
                          textFormat: Text.PlainText
                          text: String(modelData.count)
                          color: root.textMuted
                          font.family: root.uiFont
                          font.pixelSize: Style.space(10.5)
                          font.weight: Font.Medium
                        }
                      }
                    }

                    Rectangle {
                      id: valPill
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      width: consVal.implicitWidth + Style.space(16)
                      height: Style.space(22)
                      radius: height / 2
                      color: root.cpuPanel ? Qt.rgba(10 / 255, 132 / 255, 1, 0.20) : Qt.rgba(191 / 255, 90 / 255, 242 / 255, 0.20)
                      border.width: 1
                      border.color: root.cpuPanel ? Qt.rgba(10 / 255, 132 / 255, 1, 0.42) : Qt.rgba(191 / 255, 90 / 255, 242 / 255, 0.42)

                      Text {
                        id: consVal
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: modelData.value
                        color: "#FFFFFF"
                        font.family: root.uiFont
                        font.pixelSize: Style.space(11.5)
                        font.weight: Font.DemiBold
                      }
                    }
                  }
                }
              }
            }

            // ==================== CARD 4 (CPU ONLY): PER-CORE ACTIVITY ====================
            LiquidGlassTile {
              visible: root.cpuPanel && root.coreRows.length > 0
              width: parent.width
              implicitHeight: coresCol.implicitHeight + Style.space(28)
              radius: Style.space(22)

              Column {
                id: coresCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: Style.space(14)
                spacing: Style.space(10)

                Text {
                  textFormat: Text.PlainText
                  text: "Per-Core Usage"
                  color: root.textSecondary
                  font.family: root.uiFont
                  font.pixelSize: Style.space(12)
                  font.weight: Font.DemiBold
                }

                Grid {
                  id: coresGrid
                  width: parent.width
                  columns: 4
                  columnSpacing: Style.space(10)
                  rowSpacing: Style.space(9)

                  Repeater {
                    model: root.coreRows

                    Column {
                      required property var modelData
                      readonly property real pct: modelData.percent === null ? 0 : Number(modelData.percent)
                      width: (coresGrid.width - coresGrid.columnSpacing * 3) / 4
                      spacing: Style.space(4)

                      Item {
                        width: parent.width
                        implicitHeight: coreLbl.implicitHeight
                        Text {
                          id: coreLbl
                          anchors.left: parent.left
                          textFormat: Text.PlainText
                          text: modelData.name.replace("cpu", "C")
                          color: root.textMuted
                          font.family: root.uiFont
                          font.pixelSize: Style.space(11)
                          font.weight: Font.Medium
                        }
                        Text {
                          anchors.right: parent.right
                          textFormat: Text.PlainText
                          text: (modelData.percent === null ? "--" : modelData.percent) + "%"
                          color: pct >= 85 ? root.appleRed : (pct >= 60 ? root.appleAmber : root.textPrimary)
                          font.family: root.uiFont
                          font.pixelSize: Style.space(11)
                          font.weight: Font.DemiBold
                        }
                      }

                      Rectangle {
                        width: parent.width
                        height: Style.space(4)
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.18)
                        Rectangle {
                          width: pct > 0 ? Math.max(height, parent.width * Math.min(100, pct) / 100) : 0
                          height: parent.height
                          radius: height / 2
                          color: pct >= 85 ? root.appleRed : (pct >= 60 ? root.appleAmber : "#FFFFFF")
                          Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
