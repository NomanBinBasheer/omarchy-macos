import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "nomanbinbasheer.macos-spotlight"

  readonly property color fg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color bg: Commons.Color.popups.background
  readonly property bool isDark: (bg.r * 0.299 + bg.g * 0.587 + bg.b * 0.114) < 0.5
  readonly property color pillHover: isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  implicitWidth: Style.space(28)
  implicitHeight: barSize

  Rectangle {
    anchors.centerIn: parent
    width: Style.space(26)
    height: Math.max(Style.space(20), parent.height - Style.space(6))
    radius: Style.space(6)
    color: mouseArea.containsMouse ? root.pillHover : "transparent"

    Behavior on color {
      ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
    }

    // Crisp vector Spotlight magnifying glass
    Item {
      anchors.centerIn: parent
      width: Style.space(14)
      height: Style.space(14)
      scale: mouseArea.pressed ? 0.90 : 1.0

      Behavior on scale {
        NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic }
      }

      Rectangle {
        x: Style.space(1)
        y: Style.space(1)
        width: Style.space(9.5)
        height: Style.space(9.5)
        radius: width / 2
        color: "transparent"
        border.width: Math.max(1.5, Style.spaceReal(1.6))
        border.color: root.fg
        antialiasing: true
      }

      Rectangle {
        x: Style.space(9.5)
        y: Style.space(8.2)
        width: Math.max(1.5, Style.spaceReal(1.7))
        height: Style.space(5.2)
        radius: width / 2
        color: root.fg
        rotation: -45
        antialiasing: true
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor

    onEntered: if (root.bar) root.bar.showTooltip(root, strings.t("tooltip"))
    onExited: if (root.bar) root.bar.hideTooltip(root)
    onClicked: function(mouse) {
      if (!root.bar) return
      root.bar.hideTooltip(root)
      var route = mouse.button === Qt.RightButton ? "root" : "apps"
      if (root.bar.shell && typeof root.bar.shell.toggle === "function"
          && root.bar.shell.toggle("omarchy.menu", JSON.stringify({ menu: route }))) {
        return
      }
      root.bar.run("omarchy-shell shell toggle omarchy.menu '{\"menu\":\"" + route + "\"}'")
    }
  }
}
