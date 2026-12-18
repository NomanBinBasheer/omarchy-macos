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
  moduleName: "abdullah.prayer-times"

  property string city: ""
  property var location: null
  property var days: []
  property string loadedDay: ""
  property string errorText: ""
  property date now: new Date()
  readonly property var utcOffset: location && location.timezone ? location.timezone.offset : undefined
  readonly property var display: Model.display(days, now, city, errorText, utcOffset)
  property bool opened: false

  // macOS 26 Tahoe Liquid Glass design tokens
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"
  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color barFg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color appleBlue: "#0A84FF"
  readonly property color appleGreen: "#30D158"
  readonly property color appleTeal: "#00C7BE"
  readonly property color appleAmber: "#FF9F0A"
  readonly property color appleGold: "#FFB800"
  readonly property color appleOrange: "#FF7A00"
  readonly property color appleCoral: "#FF5E3A"
  readonly property color appleIndigo: "#5E5CE6"
  readonly property color appleNight: "#3A66D6"
  readonly property color textPrimary: "#FFFFFF"
  readonly property color textSecondary: Qt.rgba(1, 1, 1, 0.78)
  readonly property color textMuted: Qt.rgba(1, 1, 1, 0.54)
  readonly property color glassFill: Qt.rgba(0.11, 0.16, 0.24, 0.62)
  readonly property color glassFillHover: Qt.rgba(0.17, 0.23, 0.33, 0.72)
  readonly property color barPillHover: Qt.rgba(1, 1, 1, 0.14)
  readonly property color barPillActive: Qt.rgba(1, 1, 1, 0.22)

  function prayerIcon(name) {
    switch (String(name || "")) {
      case "Fajr": return "moon-stars-fill"
      case "Sunrise": return "sunrise-fill"
      case "Dhuhr": return "sun-max-fill"
      case "Asr": return "sun-haze-fill"
      case "Maghrib": return "sunset-fill"
      case "Isha": return "moon-fill"
      default: return "clock-fill"
    }
  }

  function prayerColor(name) {
    switch (String(name || "")) {
      case "Fajr": return appleIndigo
      case "Sunrise": return appleAmber
      case "Dhuhr": return appleGold
      case "Asr": return appleOrange
      case "Maghrib": return appleCoral
      case "Isha": return appleNight
      default: return appleBlue
    }
  }

  function open() {
    popup.refreshAnchor()
    opened = true
  }
  function close() { opened = false }
  function togglePanel() { if (opened) close(); else open() }

  onOpenedChanged: {
    if (!root.bar) return
    if (opened) {
      root.bar.requestPopout(popupOwner)
      Qt.callLater(function() { keys.forceActiveFocus() })
    } else if (root.bar.activePopout === popupOwner) {
      root.bar.releasePopout(popupOwner)
    }
  }

  function refresh() {
    if (locate.running || fetch.running) return
    locate.running = true
  }

  function loadTimes() {
    var calendarDate = Model.dateParts(now, utcOffset)
    fetch.command = ["curl", "--fail", "--silent", "--show-error", "--max-time", "20",
      "https://api.aladhan.com/v1/calendar/" + calendarDate.year + "/" + calendarDate.month
      + "?latitude=" + location.latitude + "&longitude=" + location.longitude
      + "&method=1&school=1"]
    fetch.running = true
  }

  Component.onCompleted: refresh()

  QtObject {
    id: popupOwner
    function close() { root.close() }
  }

  IpcHandler {
    target: "abdullah.prayer-times"
    function open(): void { root.open() }
    function show(): void { root.open() }
    function close(): void { root.close() }
    function hide(): void { root.close() }
    function toggle(): void { root.togglePanel() }
  }

  SystemClock {
    precision: SystemClock.Minutes
    onDateChanged: {
      root.now = date
      if (root.loadedDay !== Model.dayKey(date, root.utcOffset) && !root.errorText) root.refresh()
    }
  }

  Timer {
    interval: 900000
    running: true
    repeat: true
    onTriggered: root.refresh()
  }

  Process {
    id: locate
    command: ["curl", "--fail", "--silent", "--show-error", "--max-time", "15",
      "https://ipwho.is/?fields=success,city,country,latitude,longitude,timezone"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var result = JSON.parse(text)
          if (result.success !== true || !result.city || typeof result.latitude !== "number"
              || typeof result.longitude !== "number" || !result.timezone
              || typeof result.timezone.offset !== "number") throw new Error("Invalid location")
          var label = result.city + ", " + result.country
          if (label !== root.city) root.days = []
          root.city = label
          root.location = result
          root.errorText = ""
          root.loadTimes()
        } catch (error) {
          root.errorText = "Unable to detect city by IP. Click refresh to retry."
        }
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) root.errorText = "IP location unavailable. Click refresh to retry."
    }
  }

  Process {
    id: fetch
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var response = JSON.parse(text)
          if (response.code !== 200 || !Array.isArray(response.data) || !response.data.length)
            throw new Error("Invalid prayer timetable")
          root.days = response.data
          root.loadedDay = Model.dayKey(root.now, root.utcOffset)
          root.errorText = ""
        } catch (error) {
          root.errorText = "Unable to update. Click refresh to retry."
        }
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) root.errorText = "Offline or service unavailable. Click refresh to retry."
    }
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
    property real iconSize: Style.space(14)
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

  // ==================== TOP BAR PRAYER PILL (macOS 26 TAHOE) ====================
  implicitWidth: barPillContent.implicitWidth + Style.space(18)
  implicitHeight: bar ? bar.barSize : Style.space(28)

  Item {
    id: button
    anchors.fill: parent

    Rectangle {
      anchors.centerIn: parent
      width: parent.width - Style.space(4)
      height: Math.max(Style.space(20), parent.height - Style.space(6))
      radius: height / 2
      color: root.opened ? root.barPillActive : (barMa.containsMouse ? root.barPillHover : "transparent")
      border.width: root.opened ? 1 : 0
      border.color: Qt.rgba(1, 1, 1, 0.32)
      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Row {
        id: barPillContent
        anchors.centerIn: parent
        spacing: Style.space(5)

        SfIcon {
          anchors.verticalCenter: parent.verticalCenter
          iconSize: Style.space(12)
          icon: "moon-stars-fill"
          opacity: root.opened ? 1.0 : 0.85
        }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.display.text
          color: root.opened ? "#FFFFFF" : root.barFg
          font.family: root.uiFont
          font.pixelSize: Style.space(12.5)
          font.weight: Font.Medium
        }
      }
    }

    MouseArea {
      id: barMa
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.togglePanel()
    }
  }

  // ==================== FLOATING MACOS 26 TAHOE PRAYER TIMES ====================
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

    property real anchorCenterX: popup.width - Style.space(320)
    function refreshAnchor() {
      if (!button) return
      var pt = button.mapToItem(null, button.width / 2, 0)
      if (pt && isFinite(pt.x) && pt.x > 0) anchorCenterX = pt.x
    }

    MouseArea {
      id: dismissBackdrop
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      onClicked: root.close()
    }

    readonly property real barThick: root.bar ? root.bar.barSize : 28
    readonly property int cardWidth: Style.space(368)

    Item {
      id: container
      width: popup.cardWidth
      height: content.implicitHeight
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

        Column {
          id: content
          width: parent.width
          spacing: Style.space(10)

          // ==================== CARD 1: HERO LIQUID GLASS CAPSULE ====================
          LiquidGlassTile {
            width: parent.width
            implicitHeight: heroInner.implicitHeight + Style.space(28)
            radius: Style.space(24)

            Column {
              id: heroInner
              anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
              anchors.margins: Style.space(14)
              spacing: Style.space(10)

              Item {
                width: parent.width
                implicitHeight: Style.space(44)

                // Solid white Tahoe circular badge with Emerald Crescent & Star
                Rectangle {
                  id: heroBadge
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(42); height: width; radius: width / 2
                  color: "#FFFFFF"
                  SfIcon {
                    anchors.centerIn: parent
                    iconSize: Style.space(24)
                    icon: "prayer-emerald"
                  }
                }

                Column {
                  anchors.left: heroBadge.right; anchors.leftMargin: Style.space(12)
                  anchors.right: refreshBtn.left; anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)

                  Row {
                    spacing: Style.space(7)
                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: "Prayer Times"
                      color: root.textPrimary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(16)
                      font.weight: Font.DemiBold
                      font.letterSpacing: -0.25
                    }
                    Rectangle {
                      anchors.verticalCenter: parent.verticalCenter
                      width: madhabTxt.implicitWidth + Style.space(12)
                      height: Style.space(19)
                      radius: height / 2
                      color: Qt.rgba(1, 1, 1, 0.13)
                      border.width: 1
                      border.color: Qt.rgba(1, 1, 1, 0.20)
                      Text {
                        id: madhabTxt
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "Hanafi"
                        color: Qt.rgba(1, 1, 1, 0.88)
                        font.family: root.uiFont
                        font.pixelSize: Style.space(10.5)
                        font.weight: Font.DemiBold
                      }
                    }
                  }

                  Row {
                    width: parent.width
                    spacing: Style.space(5)
                    SfIcon { anchors.verticalCenter: parent.verticalCenter; iconSize: Style.space(10.5); icon: "location-fill"; opacity: 0.78 }
                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      width: parent.width - Style.space(16)
                      textFormat: Text.PlainText
                      text: (root.city || "Detecting city…") + " · " + (root.display.date || Qt.formatDate(root.now, "d MMM yyyy"))
                      color: root.textSecondary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(11.5)
                      font.weight: Font.Medium
                      elide: Text.ElideRight
                    }
                  }
                }

                // Circular Liquid Glass Refresh Button
                Rectangle {
                  id: refreshBtn
                  readonly property bool busy: locate.running || fetch.running
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(34); height: width; radius: width / 2
                  color: refMa.pressed ? Qt.rgba(1, 1, 1, 0.30) : (refMa.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.13))
                  border.width: 1
                  border.color: Qt.rgba(1, 1, 1, 0.24)
                  scale: refMa.pressed ? 0.92 : 1.0
                  Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                  Behavior on scale { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }

                  SfIcon {
                    anchors.centerIn: parent
                    iconSize: Style.space(15)
                    icon: "arrow-clockwise"
                    RotationAnimator on rotation {
                      running: refreshBtn.busy
                      from: 0; to: 360
                      duration: Style.duration(900)
                      loops: Animation.Infinite
                    }
                  }

                  MouseArea {
                    id: refMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.refresh()
                  }
                }
              }
            }
          }

          // ==================== CARD 2: DAILY PRAYER TIMETABLE ====================
          LiquidGlassTile {
            width: parent.width
            implicitHeight: rowsCol.implicitHeight + Style.space(14)
            radius: Style.space(22)

            Column {
              id: rowsCol
              anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
              anchors.topMargin: Style.space(7); anchors.bottomMargin: Style.space(7)
              spacing: 0

              Repeater {
                model: root.display.rows

                Item {
                  id: pRow
                  required property var modelData
                  required property int index
                  readonly property bool upcoming: modelData.name === root.display.next
                  readonly property bool isSunrise: modelData.name === "Sunrise"
                  width: rowsCol.width
                  height: Style.space(46)

                  // Classic macOS HIG inset hairline
                  Rectangle {
                    visible: pRow.index > 0 && !pRow.upcoming
                    anchors.top: parent.top
                    anchors.left: parent.left; anchors.leftMargin: Style.space(54)
                    anchors.right: parent.right; anchors.rightMargin: Style.space(14)
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.09)
                  }

                  // Luminous frosted pill highlight for the upcoming prayer
                  Rectangle {
                    visible: pRow.upcoming
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(7); anchors.rightMargin: Style.space(7)
                    anchors.topMargin: Style.space(2); anchors.bottomMargin: Style.space(2)
                    radius: Style.space(15)
                    color: Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.16)
                    border.width: 1
                    border.color: Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.42)
                  }

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(15); anchors.rightMargin: Style.space(15)
                    spacing: Style.space(11)
                    opacity: pRow.isSunrise ? 0.72 : 1.0

                    // Sky-colored circular Apple SF Symbol badge for each time of day
                    Rectangle {
                      Layout.preferredWidth: Style.space(28); Layout.preferredHeight: Style.space(28)
                      radius: Style.space(14)
                      color: root.prayerColor(pRow.modelData.name)
                      SfIcon {
                        anchors.centerIn: parent
                        iconSize: Style.space(14)
                        icon: root.prayerIcon(pRow.modelData.name)
                      }
                    }

                    Text {
                      textFormat: Text.PlainText
                      text: pRow.modelData.name
                      color: root.textPrimary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(14)
                      font.weight: pRow.upcoming ? Font.DemiBold : Font.Medium
                    }

                    Rectangle {
                      visible: pRow.upcoming
                      Layout.preferredWidth: nextTxt.implicitWidth + Style.space(12)
                      Layout.preferredHeight: Style.space(19)
                      radius: Layout.preferredHeight / 2
                      color: Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.24)
                      border.width: 1
                      border.color: Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.50)
                      Text {
                        id: nextTxt
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "Next"
                        color: root.appleGreen
                        font.family: root.uiFont
                        font.pixelSize: Style.space(10.5)
                        font.weight: Font.DemiBold
                      }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                      textFormat: Text.PlainText
                      text: pRow.modelData.time
                      color: pRow.upcoming ? root.appleGreen : root.textPrimary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(14)
                      font.weight: Font.DemiBold
                    }
                  }
                }
              }

              Text {
                visible: root.errorText !== "" || !root.display.rows.length
                width: parent.width - Style.space(28)
                x: Style.space(14)
                topPadding: Style.space(10); bottomPadding: Style.space(10)
                textFormat: Text.PlainText
                text: root.errorText || "Loading prayer times…"
                wrapMode: Text.WordWrap
                color: root.textSecondary
                font.family: root.uiFont
                font.pixelSize: Style.space(12.5)
              }
            }
          }

          // ==================== CARD 3: METHOD & DISCLAIMER FOOTER PILL ====================
          LiquidGlassTile {
            width: parent.width
            implicitHeight: footTxt.implicitHeight + Style.space(20)
            radius: Style.space(18)

            Text {
              id: footTxt
              anchors.left: parent.left; anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(14); anchors.rightMargin: Style.space(14)
              textFormat: Text.PlainText
              text: "Auto location by IP · Karachi method (Hanafi)\nPrayer start times, not mosque jamaat times."
              color: root.textMuted
              font.family: root.uiFont
              font.pixelSize: Style.space(11)
              font.weight: Font.Medium
              lineHeight: 1.35
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
            }
          }
        }
      }
    }
  }
}
