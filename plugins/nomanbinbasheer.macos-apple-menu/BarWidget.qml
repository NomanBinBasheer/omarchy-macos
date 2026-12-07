import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "nomanbinbasheer.macos-apple-menu"

  property bool popupOpen: false

  readonly property string uiFont: "Adwaita Sans"
  readonly property color fg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color popupBg: Commons.Color.popups.background
  readonly property bool isDark: (popupBg.r * 0.299 + popupBg.g * 0.587 + popupBg.b * 0.114) < 0.5
  readonly property color primaryText: isDark ? "#F5F7FC" : "#181A20"
  readonly property color secondaryText: isDark ? Qt.rgba(0.92, 0.94, 0.98, 0.52) : Qt.rgba(0.10, 0.12, 0.16, 0.48)
  readonly property color glassSurface: isDark ? Qt.rgba(0.11, 0.12, 0.16, 0.88) : Qt.rgba(0.96, 0.97, 0.99, 0.92)
  readonly property color glassOuterBorder: isDark ? Qt.rgba(0, 0, 0, 0.48) : Qt.rgba(0, 0, 0, 0.14)
  readonly property color glassInnerRim: isDark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.82)
  readonly property color glassBorder: isDark ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(0, 0, 0, 0.10)
  readonly property color pillHover: isDark ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(0, 0, 0, 0.10)
  readonly property color appleBlue: "#0A84FF"

  readonly property var menuItems: [
    { kind: "item", label: strings.t("about"), shortcut: "", cmd: "omarchy-launch-about" },
    { kind: "sep" },
    { kind: "item", label: strings.t("settings"), shortcut: "", cmd: "omarchy-shell shell toggle omarchy.menu '{\"menu\":\"setup\"}'" },
    { kind: "item", label: strings.t("appearance"), shortcut: "", cmd: "omarchy-shell shell toggle omarchy.menu '{\"menu\":\"appearance\"}'" },
    { kind: "item", label: strings.t("appStore"), shortcut: "", cmd: "omarchy-shell shell toggle omarchy.menu '{\"menu\":\"install\"}'" },
    { kind: "sep" },
    { kind: "item", label: strings.t("forceQuit"), shortcut: "⌥⌘⎋", cmd: "hyprctl dispatch killactive" },
    { kind: "sep" },
    { kind: "item", label: strings.t("sleep"), shortcut: "", cmd: "systemctl suspend" },
    { kind: "item", label: strings.t("restart"), shortcut: "", cmd: "omarchy-system reboot" },
    { kind: "item", label: strings.t("shutdown"), shortcut: "", cmd: "omarchy-system shutdown" },
    { kind: "sep" },
    { kind: "item", label: strings.t("lockScreen"), shortcut: "⌃⌘Q", cmd: "omarchy-system-lock" }
  ]

  function close() { popupOpen = false }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  implicitWidth: Style.space(34)
  implicitHeight: barSize

  Rectangle {
    anchors.centerIn: parent
    width: Style.space(30)
    height: Math.max(Style.space(20), parent.height - Style.space(6))
    radius: Style.space(6)
    color: (root.popupOpen || barMouse.containsMouse) ? root.pillHover : "transparent"
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    Text {
      anchors.centerIn: parent
      anchors.verticalCenterOffset: -Style.spaceReal(0.5)
      textFormat: Text.PlainText
      text: "\uf179"
      color: root.fg
      font.family: Style.font.family
      font.pixelSize: Style.space(15)
      renderType: Text.NativeRendering
    }
  }

  MouseArea {
    id: barMouse
    anchors.fill: parent; hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onEntered: if (root.bar && !root.popupOpen) root.bar.showTooltip(root, strings.t("tooltip"))
    onExited: if (root.bar) root.bar.hideTooltip(root)
    onClicked: function(mouse) {
      if (root.bar) root.bar.hideTooltip(root)
      if (mouse.button === Qt.RightButton) {
        root.close()
        if (root.bar) root.bar.run("omarchy-shell shell toggle omarchy.menu '{\"menu\":\"root\"}'")
      } else {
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
    readonly property point anchorPos: (anchorWin && anchorWin.contentItem) ? root.mapToItem(anchorWin.contentItem, 0, 0) : Qt.point(8, 0)

    Rectangle {
      id: card
      width: Style.space(240)
      height: Math.ceil(menuCol.implicitHeight) + Style.space(12)
      x: Math.max(Style.space(8), Math.min(popup.width - width - Style.space(8), Math.round(popup.anchorPos.x)))
      y: popup.barThick + Style.space(6)
      radius: Style.space(14)
      color: root.glassSurface
      border.width: 1; border.color: root.glassOuterBorder

      property real shown: root.popupOpen ? 1 : 0
      Behavior on shown {
        id: showAnim
        NumberAnimation { duration: Style.duration(showAnim.targetValue > 0 ? 160 : 110); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      opacity: shown
      scale: 0.96 + 0.04 * shown
      transformOrigin: Item.TopLeft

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
        id: menuCol
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(6)
        spacing: Style.space(1)

        Repeater {
          model: root.menuItems

          Item {
            required property var modelData
            width: parent.width
            height: modelData.kind === "sep" ? Style.space(9) : Style.space(27)

            Rectangle {
              visible: modelData.kind === "sep"
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left; anchors.right: parent.right
              anchors.leftMargin: Style.space(8); anchors.rightMargin: Style.space(8)
              height: 1; color: root.glassBorder; opacity: 0.75
            }

            Rectangle {
              visible: modelData.kind === "item"
              anchors.fill: parent; radius: Style.space(7)
              color: itemMa.containsMouse ? root.appleBlue : "transparent"

              RowLayout {
                anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10); spacing: Style.space(8)
                Text { textFormat: Text.PlainText; text: modelData.label || ""; color: itemMa.containsMouse ? "#FFFFFF" : root.primaryText; font.family: root.uiFont; font.pixelSize: Style.space(12.5); Layout.fillWidth: true }
                Text { visible: (modelData.shortcut || "") !== ""; textFormat: Text.PlainText; text: modelData.shortcut || ""; color: itemMa.containsMouse ? Qt.rgba(1, 1, 1, 0.88) : root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(11) }
              }

              MouseArea {
                id: itemMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { root.close(); if (root.bar && modelData.cmd) root.bar.run(modelData.cmd) }
              }
            }
          }
        }
      }
    }
  }
}
