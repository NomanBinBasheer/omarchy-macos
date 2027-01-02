import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "nomanbinbasheer.macos-battery"

  property bool popupOpen: false
  property bool showPercentage: setting("showPercentage", true) !== false
  property string activeProfile: "balanced"
  // Optional overrides for `omarchy agent look plugin --set ...` verification (-1 / "" uses live UPower).
  property int previewPercent: -1
  property string previewState: ""

  readonly property var device: UPower.displayDevice
  readonly property bool batteryPresent: previewState !== "" || !!(device && device.isPresent)
  readonly property int percent: {
    if (previewPercent >= 0) return Math.max(0, Math.min(100, Math.round(previewPercent)))
    if (!device || !device.isPresent) return 100
    var p = device.percentage
    if (p <= 1.0) p = p * 100
    return Math.max(0, Math.min(100, Math.round(p)))
  }
  readonly property bool isCharging: previewState !== ""
    ? previewState === "charging"
    : !!(device && device.isPresent && device.state === UPowerDeviceState.Charging)
  readonly property bool isFull: previewState !== ""
    ? previewState === "plugged"
    : !!(device && device.isPresent && device.state === UPowerDeviceState.FullyCharged)
  readonly property bool onBattery: previewState !== ""
    ? (previewState === "discharging" || previewState === "low-power")
    : !!(device && device.isPresent && UPower.onBattery)
  readonly property bool isPlugged: batteryPresent && !onBattery
  readonly property bool isLowPowerMode: previewState === "low-power" || (previewState === "" && activeProfile === "power-saver")
  readonly property bool isLow: onBattery && percent <= 20

  // Load Apple's SF Pro Text when installed beside the AirPods plugin (same pattern, zero log noise if absent).
  readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
  readonly property string fontDir: "file://" + dataHome + "/macos-airpods/fonts/"
  readonly property string fontPath: dataHome + "/macos-airpods/fonts/"
  property bool fontsPresent: false
  Process {
    command: ["test", "-r", root.fontPath + "SF-Pro-Text-Regular.otf", "-a", "-r", root.fontPath + "SF-Pro-Text-Semibold.otf"]
    running: true
    onExited: function(code) { root.fontsPresent = code === 0 }
  }
  FontLoader { id: sfText; source: root.fontsPresent ? root.fontDir + "SF-Pro-Text-Regular.otf" : "" }
  FontLoader { id: sfTextSemibold; source: root.fontsPresent ? root.fontDir + "SF-Pro-Text-Semibold.otf" : "" }
  readonly property bool sfReady: sfText.status === FontLoader.Ready && sfTextSemibold.status === FontLoader.Ready
  readonly property string uiFont: sfReady ? sfText.name : (Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans")

  readonly property color fg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property bool fgIsLight: (fg.r * 0.299 + fg.g * 0.587 + fg.b * 0.114) >= 0.5
  readonly property color barInk: fgIsLight ? "#FFFFFF" : "#000000"
  readonly property color barOutline: fgIsLight ? Qt.rgba(1, 1, 1, 0.60) : Qt.rgba(0, 0, 0, 0.48)
  readonly property color popupBg: Commons.Color.popups.background
  readonly property bool isDark: (popupBg.r * 0.299 + popupBg.g * 0.587 + popupBg.b * 0.114) < 0.5
  readonly property color primaryText: isDark ? "#F5F7FC" : "#181A20"
  readonly property color secondaryText: isDark ? Qt.rgba(0.92, 0.94, 0.98, 0.68) : Qt.rgba(0.10, 0.12, 0.16, 0.62)
  readonly property color glassSurface: isDark ? Qt.rgba(0.11, 0.12, 0.16, 0.86) : Qt.rgba(0.96, 0.97, 0.99, 0.90)
  readonly property color glassOuterBorder: isDark ? Qt.rgba(0, 0, 0, 0.48) : Qt.rgba(0, 0, 0, 0.14)
  readonly property color glassInnerRim: isDark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.82)
  readonly property color glassTileHover: isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.085)
  readonly property color glassBorder: isDark ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(0, 0, 0, 0.10)
  readonly property color pillHover: isDark ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(0, 0, 0, 0.10)
  readonly property color appleGreen: "#30D158"
  readonly property color appleYellow: fgIsLight ? "#FFD60A" : "#E6AD00"
  readonly property color appleRed: fgIsLight ? "#FF453A" : "#FF3B30"
  readonly property color appleBlue: "#0A84FF"
  // Real macOS menu bar battery colors: monochrome white (dark bar) / black (light bar)
  // for normal & charging states, yellow for Low Power Mode, red for low battery.
  readonly property color fillColor: (onBattery && isLowPowerMode)
    ? appleYellow
    : ((onBattery && isLow) ? appleRed : barInk)

  function formatDuration(sec) {
    var s = Math.round(Number(sec) || 0)
    if (s <= 60) return ""
    var h = Math.floor(s / 3600)
    var m = Math.floor((s % 3600) / 60)
    if (h > 0) return h + "h " + m + "m"
    return m + "m"
  }

  readonly property string statusSubtitle: {
    if (!batteryPresent) return strings.t("sourceAdapter")
    if (isFull) return strings.t("fullyCharged")
    if (isCharging) {
      var tf = formatDuration(device ? device.timeToFull : 0)
      return tf ? (strings.t("charging") + " · " + strings.t("untilFull").arg(tf)) : strings.t("charging")
    }
    var te = formatDuration(device ? device.timeToEmpty : 0)
    return te ? strings.t("remaining").arg(te) : strings.t("sourceBattery")
  }

  function close() { popupOpen = false }
  function refreshProfile() { if (!profileGetProc.running) profileGetProc.running = true }
  function selectProfile(name) {
    activeProfile = name
    if (root.bar) root.bar.run("powerprofilesctl set " + Util.shellQuote(name))
  }

  Process {
    id: profileGetProc
    command: ["powerprofilesctl", "get"]
    stdout: StdioCollector {
      onStreamFinished: {
        var out = text.trim()
        if (out === "power-saver" || out === "balanced" || out === "performance") root.activeProfile = out
      }
    }
  }

  Component.onCompleted: refreshProfile()

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  visible: batteryPresent
  implicitWidth: visible ? (Math.ceil(barRow.implicitWidth) + Style.space(14)) : 0
  implicitHeight: barSize

  Rectangle {
    anchors.centerIn: parent
    width: parent.width - Style.space(2)
    height: Math.max(Style.space(20), parent.height - Style.space(6))
    radius: height / 2
    color: (root.popupOpen) ? root.pillHover : "transparent"
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    Row {
      id: barRow
      anchors.centerIn: parent
      spacing: Style.space(5)

      Text {
        visible: root.showPercentage && !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: Commons.I18n.formatNumber(root.percent) + "%"
        color: root.barInk
        font.family: root.uiFont
        font.pixelSize: Style.spaceReal(11.5)
        font.weight: root.sfReady ? Font.DemiBold : Font.Medium
        font.features: ({ "tnum": 1 })
        renderType: Text.NativeRendering
      }

      Canvas {
        id: batteryCanvas
        anchors.verticalCenter: parent.verticalCenter
        width: Style.spaceReal(26.0)
        height: Style.spaceReal(16.0)
        antialiasing: true
        renderStrategy: Canvas.Cooperative

        property real displayPercent: root.percent
        Behavior on displayPercent {
          enabled: root.previewPercent < 0
          NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic }
        }

        property color cInk: root.barInk
        property color cOutline: root.barOutline
        property color cFill: root.fillColor
        property bool cCharging: root.isCharging
        property bool cPlugged: root.isPlugged

        onDisplayPercentChanged: requestPaint()
        onCInkChanged: requestPaint()
        onCOutlineChanged: requestPaint()
        onCFillChanged: requestPaint()
        onCChargingChanged: requestPaint()
        onCPluggedChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        function traceRoundedRect(ctx, x, y, w, h, r) {
          var rad = Math.max(0, Math.min(r, w / 2, h / 2))
          ctx.beginPath()
          ctx.moveTo(x + rad, y)
          ctx.lineTo(x + w - rad, y)
          ctx.arcTo(x + w, y, x + w, y + rad, rad)
          ctx.lineTo(x + w, y + h - rad)
          ctx.arcTo(x + w, y + h, x + w - rad, y + h, rad)
          ctx.lineTo(x + rad, y + h)
          ctx.arcTo(x, y + h, x, y + h - rad, rad)
          ctx.lineTo(x, y + rad)
          ctx.arcTo(x, y, x + rad, y, rad)
          ctx.closePath()
        }

        function traceBolt(ctx, cx, cy, bh) {
          ctx.beginPath()
          ctx.moveTo(cx + 0.145 * bh, cy - 0.50 * bh)
          ctx.lineTo(cx - 0.305 * bh, cy + 0.055 * bh)
          ctx.lineTo(cx - 0.025 * bh, cy + 0.055 * bh)
          ctx.lineTo(cx - 0.145 * bh, cy + 0.50 * bh)
          ctx.lineTo(cx + 0.305 * bh, cy - 0.055 * bh)
          ctx.lineTo(cx + 0.025 * bh, cy - 0.055 * bh)
          ctx.closePath()
        }

        function drawPlug(ctx, cx, cy, u, knockout) {
          var py = 1.45 * u
          var bodyLeft = cx - 2.1 * u
          var bodyRight = cx + 2.0 * u
          var bodyHalfH = 2.65 * u
          var prongLeft = cx - 4.7 * u
          var prongThick = 1.05 * u
          var cordRight = cx + 4.6 * u
          var cordThick = 1.2 * u

          if (knockout) {
            ctx.save()
            ctx.globalCompositeOperation = "destination-out"
            ctx.strokeStyle = "#000000"
            ctx.fillStyle = "#000000"
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            var pad = 2.2 * u
            // Prongs knockout
            ctx.lineWidth = prongThick + pad
            ctx.beginPath()
            ctx.moveTo(prongLeft, cy - py); ctx.lineTo(bodyLeft + 0.4 * u, cy - py)
            ctx.moveTo(prongLeft, cy + py); ctx.lineTo(bodyLeft + 0.4 * u, cy + py)
            ctx.stroke()
            // Cord knockout
            ctx.lineWidth = cordThick + pad
            ctx.beginPath()
            ctx.moveTo(bodyRight - 0.5 * u, cy); ctx.lineTo(cordRight, cy)
            ctx.stroke()
            // Plug body knockout
            ctx.beginPath()
            ctx.moveTo(bodyLeft, cy - bodyHalfH)
            ctx.lineTo(cx - 0.2 * u, cy - bodyHalfH)
            ctx.arc(cx - 0.2 * u, cy, bodyHalfH, -Math.PI / 2, Math.PI / 2, false)
            ctx.lineTo(bodyLeft, cy + bodyHalfH)
            ctx.closePath()
            ctx.lineWidth = pad
            ctx.stroke()
            ctx.fill()
            ctx.restore()
          } else {
            ctx.save()
            ctx.strokeStyle = cInk
            ctx.fillStyle = cInk
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            // Prongs
            ctx.lineWidth = prongThick
            ctx.beginPath()
            ctx.moveTo(prongLeft, cy - py); ctx.lineTo(bodyLeft + 0.3 * u, cy - py)
            ctx.moveTo(prongLeft, cy + py); ctx.lineTo(bodyLeft + 0.3 * u, cy + py)
            ctx.stroke()
            // Cord stem
            ctx.lineWidth = cordThick
            ctx.beginPath()
            ctx.moveTo(bodyRight - 0.4 * u, cy); ctx.lineTo(cordRight, cy)
            ctx.stroke()
            // D-shaped plug head
            ctx.beginPath()
            ctx.moveTo(bodyLeft, cy - bodyHalfH)
            ctx.lineTo(cx - 0.2 * u, cy - bodyHalfH)
            ctx.arc(cx - 0.2 * u, cy, bodyHalfH, -Math.PI / 2, Math.PI / 2, false)
            ctx.lineTo(bodyLeft, cy + bodyHalfH)
            ctx.closePath()
            ctx.fill()
            ctx.restore()
          }
        }

        onPaint: {
          var ctx = getContext("2d")
          ctx.clearRect(0, 0, width, height)
          if (width <= 2 || height <= 2) return

          var u = width / 26.0
          var bodyW = 23.0 * u
          var bodyH = 11.5 * u
          var bodyX = 0.0
          var bodyY = (height - bodyH) / 2.0
          var outerR = 3.2 * u
          var sw = 1.05 * u

          // 1. Outer battery shell outline (crisp 1pt stroke)
          traceRoundedRect(ctx, bodyX + sw / 2.0, bodyY + sw / 2.0, bodyW - sw, bodyH - sw, outerR - sw / 2.0)
          ctx.strokeStyle = cOutline
          ctx.lineWidth = sw
          ctx.stroke()

          // 2. Positive terminal nub (authentic Apple D-shaped half-pill)
          var nx = bodyW + 0.95 * u
          var nw = 1.55 * u
          var nh = 4.2 * u
          var ny = bodyY + (bodyH - nh) / 2.0
          ctx.beginPath()
          ctx.moveTo(nx, ny)
          ctx.lineTo(nx + nw * 0.22, ny)
          ctx.bezierCurveTo(nx + nw * 1.06, ny, nx + nw * 1.06, ny + nh, nx + nw * 0.22, ny + nh)
          ctx.lineTo(nx, ny + nh)
          ctx.closePath()
          ctx.fillStyle = cOutline
          ctx.fill()

          // 3. Inner charge level fill (concentric 1pt air gap inside stroke)
          var inset = 2.0 * u
          var fx = bodyX + inset
          var fy = bodyY + inset
          var maxFW = bodyW - 2.0 * inset
          var fh = bodyH - 2.0 * inset
          var innerR = 1.45 * u
          var frac = Math.max(0, Math.min(1, displayPercent / 100.0))

          if (frac > 0) {
            ctx.save()
            traceRoundedRect(ctx, fx, fy, maxFW, fh, innerR)
            ctx.clip()
            var fw = Math.max(Math.min(maxFW, 2.0 * u), maxFW * frac)
            traceRoundedRect(ctx, fx, fy, fw, fh, Math.min(innerR, fw / 2.0))
            ctx.fillStyle = cFill
            ctx.fill()
            ctx.restore()
          }

          // 4. Charging bolt or AC plug with authentic macOS destination-out cutout
          var cx = bodyX + bodyW / 2.0
          var cy = height / 2.0
          if (cCharging) {
            var bh = 13.6 * u
            ctx.save()
            ctx.globalCompositeOperation = "destination-out"
            traceBolt(ctx, cx, cy, bh)
            ctx.lineWidth = 2.5 * u
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            ctx.strokeStyle = "#000000"
            ctx.fillStyle = "#000000"
            ctx.stroke()
            ctx.fill()
            ctx.restore()

            ctx.save()
            traceBolt(ctx, cx, cy, bh)
            ctx.fillStyle = cInk
            ctx.fill()
            ctx.restore()
          } else if (cPlugged) {
            drawPlug(ctx, cx, cy, u, true)
            drawPlug(ctx, cx, cy, u, false)
          }
        }
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent; hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onEntered: if (root.bar && !root.popupOpen) root.bar.showTooltip(root, strings.t("tooltip"))
    onExited: if (root.bar) root.bar.hideTooltip(root)
    onClicked: function(mouse) {
      if (root.bar) root.bar.hideTooltip(root)
      if (mouse.button === Qt.RightButton) {
        root.showPercentage = !root.showPercentage
      } else {
        if (!root.popupOpen) root.refreshProfile()
        root.popupOpen = !root.popupOpen
      }
    }
  }

  PanelWindow {
    id: popup
    readonly property var anchorWin: root.QsWindow.window
    screen: anchorWin ? anchorWin.screen : null

    visible: root.popupOpen || card.opacity > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-macos-popup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.popupOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    anchors { top: true; bottom: true; left: true; right: true }

    mask: Region {
      item: root.popupOpen ? dismissBackdrop : null
      Region { x: 0; y: 0; width: popup.width; height: root.bar ? root.bar.barSize : 28; intersection: Intersection.Subtract }
    }

    Connections {
      target: root
      function onPopupOpenChanged() {
        if (root.popupOpen) popup.updateAnchor()
        if (!root.bar) return
        if (root.popupOpen) {
          root.bar.requestPopout(root)
          Qt.callLater(function() { keyTrap.forceActiveFocus() })
        } else if (root.bar.activePopout === root) {
          root.bar.releasePopout(root)
        }
      }
    }

    MouseArea { id: dismissBackdrop; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton; onClicked: root.close() }

    readonly property real barThick: root.bar ? root.bar.barSize : 28
    property point anchorPos: Qt.point(popup.width - Style.space(280), 0)
    function updateAnchor() {
      if (anchorWin && anchorWin.contentItem) {
        anchorPos = root.mapToItem(anchorWin.contentItem, 0, 0)
      }
    }

    Rectangle {
      id: card
      width: Style.space(272)
      height: Math.ceil(col.implicitHeight) + Style.space(28)
      x: Math.max(Style.space(10), Math.min(popup.width - width - Style.space(10), Math.round(popup.anchorPos.x + root.width / 2 - width / 2)))
      y: popup.barThick + Style.space(8)
      radius: Style.space(18)
      color: root.glassSurface
      border.width: 1; border.color: root.glassOuterBorder

      property real shown: root.popupOpen ? 1 : 0
      Behavior on shown {
        id: showAnim
        NumberAnimation { duration: Style.duration(showAnim.targetValue > 0 ? 180 : 120); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      opacity: shown
      scale: 0.96 + 0.04 * shown
      transformOrigin: Item.Top

      Rectangle {
        anchors.fill: parent; anchors.margins: 1; radius: Math.max(4, parent.radius - 1)
        border.width: 1; border.color: root.glassInnerRim
        gradient: Gradient {
          GradientStop { position: 0.0; color: root.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.44) }
          GradientStop { position: 0.25; color: Qt.rgba(1, 1, 1, 0.02) }
          GradientStop { position: 1.0; color: root.isDark ? Qt.rgba(1, 1, 1, 0.03) : Qt.rgba(1, 1, 1, 0.12) }
        }
      }

      MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }
      Item { id: keyTrap; anchors.fill: parent; focus: true; Keys.onEscapePressed: root.close() }

      Column {
        id: col
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(14)
        spacing: Style.space(10)

        RowLayout {
          width: parent.width
          Text { textFormat: Text.PlainText; text: strings.t("title"); color: root.primaryText; font.family: root.uiFont; font.pixelSize: Style.space(14); font.weight: Font.DemiBold; Layout.fillWidth: true }
          Text { textFormat: Text.PlainText; text: Commons.I18n.formatNumber(root.percent) + "%"; color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(13); font.weight: Font.Medium }
        }

        Column {
          width: parent.width; spacing: Style.space(2)
          Text { textFormat: Text.PlainText; text: root.onBattery ? strings.t("sourceBattery") : strings.t("sourceAdapter"); color: root.primaryText; opacity: 0.85; font.family: root.uiFont; font.pixelSize: Style.space(12) }
          Text { textFormat: Text.PlainText; text: root.statusSubtitle; color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(11) }
        }

        Rectangle { width: parent.width; height: 1; color: root.glassBorder; opacity: 0.7 }

        Text { textFormat: Text.PlainText; text: strings.t("energyMode"); color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(11); font.weight: Font.DemiBold }

        Column {
          width: parent.width; spacing: Style.space(3)
          Repeater {
            model: [
              { id: "power-saver", label: strings.t("lowPower"), icon: "󰾆" },
              { id: "balanced", label: strings.t("balanced"), icon: "󰾅" },
              { id: "performance", label: strings.t("highPower"), icon: "󰓅" }
            ]

            Rectangle {
              required property var modelData
              readonly property bool selected: root.activeProfile === modelData.id
              width: parent.width; height: Style.space(34); radius: Style.space(9)
              color: selected ? Qt.rgba(root.appleBlue.r, root.appleBlue.g, root.appleBlue.b, 0.22) : (rowMa.containsMouse ? root.glassTileHover : "transparent")
              border.width: selected ? 1 : 0; border.color: Qt.rgba(root.appleBlue.r, root.appleBlue.g, root.appleBlue.b, 0.45)

              RowLayout {
                anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10); spacing: Style.space(8)
                Text { textFormat: Text.PlainText; text: modelData.icon; color: selected ? root.appleBlue : root.primaryText; opacity: selected ? 1.0 : 0.80; font.family: Style.font.family; font.pixelSize: Style.space(13.5) }
                Text { textFormat: Text.PlainText; text: modelData.label; color: root.primaryText; font.family: root.uiFont; font.pixelSize: Style.space(12.5); font.weight: selected ? Font.DemiBold : Font.Normal; Layout.fillWidth: true }
                Text { visible: selected; textFormat: Text.PlainText; text: "✓"; color: root.appleBlue; font.family: root.uiFont; font.pixelSize: Style.space(13); font.bold: true }
              }

              MouseArea { id: rowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selectProfile(modelData.id) }
            }
          }
        }
      }
    }
  }
}
