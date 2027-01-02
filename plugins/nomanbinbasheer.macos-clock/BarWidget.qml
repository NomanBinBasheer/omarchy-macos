import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "nomanbinbasheer.macos-clock"

  property bool popupOpen: false
  property bool use24Hour: setting("use24Hour", false) === true
  property date now: new Date()
  property int viewYear: now.getFullYear()
  property int viewMonth: now.getMonth()

  // Load Apple's SF Pro Text when installed beside the AirPods plugin (zero log noise if absent).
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
  readonly property color popupBg: Commons.Color.popups.background
  readonly property bool isDark: (popupBg.r * 0.299 + popupBg.g * 0.587 + popupBg.b * 0.114) < 0.5
  readonly property color primaryText: isDark ? "#F5F7FC" : "#181A20"
  readonly property color secondaryText: isDark ? Qt.rgba(0.92, 0.94, 0.98, 0.65) : Qt.rgba(0.10, 0.12, 0.16, 0.60)
  readonly property color glassSurface: isDark ? Qt.rgba(0.11, 0.12, 0.16, 0.86) : Qt.rgba(0.96, 0.97, 0.99, 0.90)
  readonly property color glassOuterBorder: isDark ? Qt.rgba(0, 0, 0, 0.48) : Qt.rgba(0, 0, 0, 0.14)
  readonly property color glassInnerRim: isDark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.82)
  readonly property color glassTile: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)
  readonly property color glassTileHover: isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.09)
  readonly property color glassBorder: isDark ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(0, 0, 0, 0.10)
  readonly property color pillHover: isDark ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(0, 0, 0, 0.10)
  readonly property color appleBlue: "#0A84FF"

  readonly property var formatLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property string clockText: {
    var datePart = root.now.toLocaleString(root.formatLocale, "ddd MMM d")
    var timePart = root.now.toLocaleString(root.formatLocale, root.use24Hour ? "HH:mm" : "h:mm AP")
    return datePart + "  " + timePart
  }

  readonly property string monthTitle: {
    var d = new Date(root.viewYear, root.viewMonth, 1)
    return d.toLocaleString(root.formatLocale, "MMMM yyyy")
  }

  readonly property var calendarCells: {
    var first = new Date(root.viewYear, root.viewMonth, 1)
    var startDay = first.getDay()
    var daysInMonth = new Date(root.viewYear, root.viewMonth + 1, 0).getDate()
    var prevDays = new Date(root.viewYear, root.viewMonth, 0).getDate()
    var todayY = root.now.getFullYear()
    var todayM = root.now.getMonth()
    var todayD = root.now.getDate()

    var cells = []
    for (var i = 0; i < 42; i++) {
      var dayNum = 0
      var inMonth = false
      var isToday = false
      if (i < startDay) {
        dayNum = prevDays - startDay + i + 1
      } else if (i < startDay + daysInMonth) {
        dayNum = i - startDay + 1
        inMonth = true
        isToday = (root.viewYear === todayY && root.viewMonth === todayM && dayNum === todayD)
      } else {
        dayNum = i - startDay - daysInMonth + 1
      }
      cells.push({ day: dayNum, inMonth: inMonth, isToday: isToday })
    }
    return cells
  }

  function close() { popupOpen = false }

  function resetToToday() {
    var d = new Date()
    now = d
    viewYear = d.getFullYear()
    viewMonth = d.getMonth()
  }

  function stepMonth(delta) {
    var m = viewMonth + delta
    var y = viewYear
    while (m < 0) { m += 12; y-- }
    while (m > 11) { m -= 12; y++ }
    viewYear = y
    viewMonth = m
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  ShellIpc {
    target: "nomanbinbasheer.macos-clock"
    function toggle(): void {
      if (root.popupOpen) root.close()
      else { root.resetToToday(); root.popupOpen = true }
    }
    function close(): void { root.close() }
  }

  Timer {
    running: true; repeat: true
    interval: Math.max(1000, 60000 - (new Date().getSeconds() * 1000))
    onTriggered: {
      root.now = new Date()
      interval = Math.max(1000, 60000 - (root.now.getSeconds() * 1000))
    }
  }

  implicitWidth: vertical ? barSize : Math.ceil(label.implicitWidth) + Style.space(18)
  implicitHeight: barSize

  Rectangle {
    anchors.centerIn: parent
    width: parent.width - Style.space(2)
    height: Math.max(Style.space(20), parent.height - Style.space(6))
    radius: Style.space(6)
    color: (root.popupOpen) ? root.pillHover : "transparent"
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    Text {
      id: label
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: root.vertical ? root.now.toLocaleString(root.formatLocale, "HH\nmm") : root.clockText
      color: root.barInk
      font.family: root.uiFont
      font.pixelSize: Style.space(12.5)
      font.weight: root.sfReady ? Font.DemiBold : Font.Medium
      font.features: ({ "tnum": 1 })
      renderType: Text.NativeRendering
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent; hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    cursorShape: Qt.PointingHandCursor
    onEntered: if (root.bar && !root.popupOpen) root.bar.showTooltip(root, strings.t("tooltip"))
    onExited: if (root.bar) root.bar.hideTooltip(root)
    onClicked: function(mouse) {
      if (root.bar) root.bar.hideTooltip(root)
      if (mouse.button === Qt.RightButton) {
        root.use24Hour = !root.use24Hour
      } else if (mouse.button === Qt.MiddleButton) {
        if (root.bar) root.bar.run("omarchy-menu-timezone")
      } else {
        if (!root.popupOpen) root.resetToToday()
        root.popupOpen = !root.popupOpen
      }
    }
  }

  // Real Hyprland-blurred Layer-Shell Liquid Glass Calendar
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
      Region {
        x: 0; y: 0; width: popup.width; height: root.bar ? root.bar.barSize : 28
        intersection: Intersection.Subtract
      }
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

    MouseArea {
      id: dismissBackdrop
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      onClicked: root.close()
    }

    readonly property real barThick: root.bar ? root.bar.barSize : 28
    property point anchorPos: Qt.point(popup.width - Style.space(296), 0)
    function updateAnchor() {
      if (anchorWin && anchorWin.contentItem) {
        anchorPos = root.mapToItem(anchorWin.contentItem, 0, 0)
      }
    }

    Rectangle {
      id: card
      width: Style.space(284)
      height: Math.ceil(contentCol.implicitHeight) + Style.space(32)
      x: Math.max(Style.space(10), Math.min(popup.width - width - Style.space(10), Math.round(popup.anchorPos.x + root.width - width)))
      y: popup.barThick + Style.space(8)
      radius: Style.space(18)
      color: root.glassSurface
      border.width: 1
      border.color: root.glassOuterBorder

      property real shown: root.popupOpen ? 1 : 0
      Behavior on shown {
        id: showAnim
        NumberAnimation { duration: Style.duration(showAnim.targetValue > 0 ? 180 : 120); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      opacity: shown
      scale: 0.96 + 0.04 * shown
      transformOrigin: Item.TopRight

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

      Item {
        id: keyTrap
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.close()
      }

      Column {
        id: contentCol
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(16)
        spacing: Style.space(12)

        RowLayout {
          width: parent.width

          Text {
            textFormat: Text.PlainText
            text: root.monthTitle
            color: root.primaryText
            font.family: root.uiFont
            font.pixelSize: Style.space(14.5)
            font.weight: Font.DemiBold
            Layout.fillWidth: true
          }

          Rectangle {
            width: Style.space(26); height: Style.space(26); radius: width / 2
            color: prevMa.containsMouse ? root.glassTileHover : root.glassTile
            Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "‹"; color: root.primaryText; font.family: root.uiFont; font.pixelSize: Style.space(15); font.bold: true }
            MouseArea { id: prevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.stepMonth(-1) }
          }

          Rectangle {
            width: Style.space(26); height: Style.space(26); radius: width / 2
            color: nextMa.containsMouse ? root.glassTileHover : root.glassTile
            Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "›"; color: root.primaryText; font.family: root.uiFont; font.pixelSize: Style.space(15); font.bold: true }
            MouseArea { id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.stepMonth(1) }
          }
        }

        GridLayout {
          width: parent.width
          columns: 7
          rowSpacing: Style.space(4)
          columnSpacing: Style.space(2)

          Repeater {
            model: [strings.t("sun"), strings.t("mon"), strings.t("tue"), strings.t("wed"), strings.t("thu"), strings.t("fri"), strings.t("sat")]
            Text {
              required property string modelData
              Layout.fillWidth: true
              horizontalAlignment: Text.AlignHCenter
              textFormat: Text.PlainText
              text: modelData
              color: root.secondaryText
              font.family: root.uiFont
              font.pixelSize: Style.space(11)
              font.weight: Font.DemiBold
            }
          }

          Repeater {
            model: root.calendarCells
            Item {
              required property var modelData
              Layout.fillWidth: true
              implicitHeight: Style.space(28)

              Rectangle {
                anchors.centerIn: parent
                width: Style.space(27); height: Style.space(27); radius: width / 2
                color: modelData.isToday ? root.appleBlue : (dayMa.containsMouse ? root.glassTileHover : "transparent")

                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: Commons.I18n.formatNumber(modelData.day)
                  color: modelData.isToday ? "#FFFFFF" : root.primaryText
                  opacity: modelData.isToday ? 1.0 : (modelData.inMonth ? 0.94 : 0.30)
                  font.family: root.uiFont
                  font.pixelSize: Style.space(12)
                  font.weight: modelData.isToday ? Font.Bold : Font.Medium
                }

                MouseArea { id: dayMa; anchors.fill: parent; hoverEnabled: true }
              }
            }
          }
        }

        Rectangle { width: parent.width; height: 1; color: root.glassBorder; opacity: 0.7 }

        RowLayout {
          width: parent.width

          Rectangle {
            implicitWidth: todayLabel.implicitWidth + Style.space(18)
            implicitHeight: Style.space(27)
            radius: Style.space(8)
            color: todayMa.containsMouse ? root.glassTileHover : root.glassTile
            border.width: 1; border.color: root.glassBorder

            Text { id: todayLabel; anchors.centerIn: parent; textFormat: Text.PlainText; text: strings.t("today"); color: root.primaryText; font.family: root.uiFont; font.pixelSize: Style.space(12); font.weight: Font.Medium }
            MouseArea { id: todayMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.resetToToday() }
          }

          Item { Layout.fillWidth: true }

          Rectangle {
            implicitWidth: tzLabel.implicitWidth + Style.space(18)
            implicitHeight: Style.space(27)
            radius: Style.space(8)
            color: tzMa.containsMouse ? root.glassTileHover : root.glassTile
            border.width: 1; border.color: root.glassBorder

            Text { id: tzLabel; anchors.centerIn: parent; textFormat: Text.PlainText; text: strings.t("timezone"); color: root.primaryText; opacity: 0.90; font.family: root.uiFont; font.pixelSize: Style.space(12) }
            MouseArea {
              id: tzMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
              onClicked: { root.close(); if (root.bar) root.bar.run("omarchy-menu-timezone") }
            }
          }
        }
      }
    }
  }
}
