import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "nomanbinbasheer.macos-weather"

  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"
  readonly property color barPillHover: Qt.rgba(1, 1, 1, 0.14)
  readonly property color barPillActive: Qt.rgba(1, 1, 1, 0.22)

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  function refresh() {
    if (panelLoader.item && panelLoader.item.refresh) panelLoader.item.refresh()
  }

  function togglePanel() {
    if (panelLoader.item && panelLoader.item.toggle) panelLoader.item.toggle()
  }

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property string barSfIcon: panelLoader.item ? panelLoader.item.currentBarSfIcon : "cloud-fill"

  function open() {
    if (panelLoader.item && panelLoader.item.openFromHotkey) panelLoader.item.openFromHotkey()
  }

  function close() {
    if (panelLoader.item && panelLoader.item.close) panelLoader.item.close()
  }

  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  visible: panelLoader.item && panelLoader.item.label !== ""
  implicitWidth: Style.space(30)
  implicitHeight: bar ? bar.barSize : Style.space(28)

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  Item {
    id: button
    anchors.fill: parent

    Rectangle {
      anchors.centerIn: parent
      width: Style.space(28)
      height: Math.max(Style.space(20), parent.height - Style.space(6))
      radius: height / 2
      color: root.opened ? root.barPillActive : (barMa.containsMouse ? root.barPillHover : "transparent")
      border.width: root.opened ? 1 : 0
      border.color: Qt.rgba(1, 1, 1, 0.32)
      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Image {
        anchors.centerIn: parent
        width: Style.space(16)
        height: Style.space(16)
        source: root.sfDir + root.barSfIcon + ".svg"
        sourceSize: Qt.size(64, 64)
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        opacity: root.opened ? 1.0 : 0.90
        scale: barMa.pressed ? 0.90 : 1.0
        Behavior on scale { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
      }
    }

    MouseArea {
      id: barMa
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      onClicked: function(mouse) {
        if (!root.bar) return
        if (mouse.button === Qt.RightButton) root.bar.run("omarchy-notification-send \"$(omarchy-weather-status)\"")
        else if (mouse.button === Qt.MiddleButton) root.refresh()
        else root.togglePanel()
      }
    }
  }
}
