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

  readonly property var device: UPower.displayDevice
  readonly property bool batteryPresent: !!(device && device.isPresent)
  readonly property int percent: {
    if (!device || !device.isPresent) return 100
    var p = device.percentage
    if (p <= 1.0) p = p * 100
    return Math.max(0, Math.min(100, Math.round(p)))
  }
  readonly property bool isCharging: !!(device && device.isPresent && device.state === UPowerDeviceState.Charging)
  readonly property bool isFull: !!(device && device.isPresent && device.state === UPowerDeviceState.FullyCharged)
  readonly property bool onBattery: !!(device && device.isPresent && UPower.onBattery)
  readonly property bool isPlugged: batteryPresent && !onBattery
  readonly property bool isLow: onBattery && percent <= 20

  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color fg: bar ? bar.barForeground : Commons.Color.foreground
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
  readonly property color appleRed: "#FF453A"
  readonly property color appleBlue: "#0A84FF"
  readonly property color fillColor: isCharging ? appleGreen : (isLow ? appleRed : fg)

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

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  visible: batteryPresent
  implicitWidth: visible ? (Math.ceil(barRow.implicitWidth) + Style.space(14)) : 0
  implicitHeight: barSize

  Rectangle {
    anchors.centerIn: parent
    width: parent.width - Style.space(2)
    height: Math.max(Style.space(20), parent.height - Style.space(6))
    radius: Style.space(6)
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
        color: root.fg
        font.family: root.uiFont
        font.pixelSize: Style.space(12)
        font.weight: Font.Medium
        renderType: Text.NativeRendering
      }

      Item {
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(25); height: Style.space(12)

        Rectangle {
          id: shellRect
          x: 0; y: 0; width: Style.space(22); height: parent.height
          radius: Style.space(3.5); color: "transparent"
          border.width: Math.max(1, Style.spaceReal(1.2))
          border.color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.72)

          Rectangle {
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: Style.space(2)
            width: Math.max(Style.space(2), Math.round((parent.width - Style.space(4)) * (root.percent / 100.0)))
            height: Math.max(Style.space(4), parent.height - Style.space(4))
            radius: Style.space(1.8); color: root.fillColor
            Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
          }

          Text {
            visible: root.isPlugged
            anchors.centerIn: parent
            textFormat: Text.PlainText; text: "\uf0e7"
            color: root.isCharging ? "#FFFFFF" : root.fg
            font.family: Style.font.family; font.pixelSize: Style.space(8.5)
          }
        }

        Rectangle {
          anchors.left: shellRect.right; anchors.leftMargin: Style.space(1); anchors.verticalCenter: shellRect.verticalCenter
          width: Style.space(2); height: Style.space(4.5); radius: Style.space(1)
          color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.55)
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
