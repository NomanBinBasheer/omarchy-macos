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
  moduleName: "nomanbinbasheer.macos-apple-menu"

  property bool popupOpen: false
  property bool aboutOpen: false
  property int highlightedIndex: -1

  readonly property string sfDir: "file://" + Quickshell.env("HOME") + "/.config/omarchy/assets/macos-sf/"
  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color fg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property bool fgIsLight: (fg.r * 0.299 + fg.g * 0.587 + fg.b * 0.114) >= 0.5
  readonly property color primaryText: "#FFFFFF"
  readonly property color secondaryText: Qt.rgba(1, 1, 1, 0.56)
  readonly property color barPillActive: Qt.rgba(1, 1, 1, 0.26)
  readonly property color barPillHover: Qt.rgba(1, 1, 1, 0.16)
  readonly property color appleBlue: "#0A84FF"

  readonly property var menuItems: [
    { kind: "item", id: "about",      icon: "omarchy-apple-bar",     label: strings.t("about"),      shortcut: "",     action: "about" },
    { kind: "sep" },
    { kind: "item", id: "settings",   icon: "gear",                  label: strings.t("settings"),   shortcut: "",     cmd: "omarchy-shell shell toggle omarchy.menu '{\"menu\":\"setup\"}'" },
    { kind: "item", id: "appearance", icon: "paintbrush",            label: strings.t("appearance"), shortcut: "",     cmd: "omarchy-shell shell toggle omarchy.menu '{\"menu\":\"appearance\"}'" },
    { kind: "item", id: "appStore",   icon: "bag",                   label: strings.t("appStore"),   shortcut: "",     cmd: "omarchy-shell shell toggle omarchy.menu '{\"menu\":\"install\"}'" },
    { kind: "sep" },
    { kind: "item", id: "forceQuit",  icon: "xmark-octagon",         label: strings.t("forceQuit"),  shortcut: "⌥⌘⎋", cmd: "hyprctl dispatch 'hl.dsp.window.kill()'" },
    { kind: "sep" },
    { kind: "item", id: "sleep",      icon: "moon",                  label: strings.t("sleep"),      shortcut: "",     cmd: "omarchy-hibernation-available && systemctl suspend-then-hibernate || systemctl suspend" },
    { kind: "item", id: "restart",    icon: "arrow-counterclockwise",label: strings.t("restart"),    shortcut: "",     cmd: "omarchy-system reboot" },
    { kind: "item", id: "shutdown",   icon: "power",                 label: strings.t("shutdown"),   shortcut: "",     cmd: "omarchy-system shutdown" },
    { kind: "sep" },
    { kind: "item", id: "lockScreen", icon: "lock",                  label: strings.t("lockScreen"), shortcut: "⌃⌘Q", cmd: "omarchy-system-lock" }
  ]

  function close() {
    popupOpen = false
    highlightedIndex = -1
  }

  function closeAll() {
    popupOpen = false
    aboutOpen = false
    highlightedIndex = -1
  }

  function activateItem(item) {
    if (!item || item.kind !== "item") return
    root.close()
    if (item.action === "about") {
      root.aboutOpen = true
    } else if (root.bar && item.cmd) {
      root.bar.run(item.cmd)
    }
  }

  function stepHighlight(delta) {
    var total = menuItems.length
    if (total === 0) return
    var idx = highlightedIndex
    for (var i = 0; i < total; i++) {
      idx = (idx + delta + total) % total
      if (menuItems[idx] && menuItems[idx].kind === "item") {
        highlightedIndex = idx
        return
      }
    }
  }

  IpcHandler {
    target: "nomanbinbasheer.macos-apple-menu"
    function toggleMenu() { root.aboutOpen = false; root.popupOpen = !root.popupOpen }
    function showMenu() { root.aboutOpen = false; root.popupOpen = true }
    function showAbout() { root.popupOpen = false; root.aboutOpen = true }
    function hideAbout() { root.aboutOpen = false }
    function close() { root.closeAll() }
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  implicitWidth: Style.space(36)
  implicitHeight: barSize

  // Apple-styled Top-Left Omarchy Logo Bar Button
  Rectangle {
    anchors.centerIn: parent
    width: Style.space(32)
    height: Math.max(Style.space(20), parent.height - Style.space(6))
    radius: Style.space(6)
    color: (root.popupOpen || root.aboutOpen) ? root.barPillActive : "transparent"
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    Image {
      anchors.centerIn: parent
      width: Style.space(16)
      height: Style.space(16)
      source: root.sfDir + (root.fgIsLight ? "omarchy-apple-bar.svg" : "omarchy-apple-bar-dark.svg")
      sourceSize: Qt.size(48, 48)
      smooth: true
      mipmap: true
      scale: barMouse.pressed ? 0.92 : 1.0
      Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }
    }
  }

  MouseArea {
    id: barMouse
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onEntered: if (root.bar && !root.popupOpen) root.bar.showTooltip(root, strings.t("tooltip"))
    onExited: if (root.bar) root.bar.hideTooltip(root)
    onClicked: function(mouse) {
      if (root.bar) root.bar.hideTooltip(root)
      if (mouse.button === Qt.RightButton) {
        root.closeAll()
        if (root.bar) root.bar.run("omarchy-shell shell toggle omarchy.menu '{\"menu\":\"root\"}'")
      } else {
        root.aboutOpen = false
        root.popupOpen = !root.popupOpen
      }
    }
  }

  // macOS 26 Tahoe Liquid Glass Omarchy System Dropdown Menu
  PanelWindow {
    id: popup
    readonly property var anchorWin: root.QsWindow.window
    screen: anchorWin ? anchorWin.screen : null

    visible: root.popupOpen || card.opacity > 0.005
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
          root.highlightedIndex = -1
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
    property point anchorPos: Qt.point(8, 0)
    function updateAnchor() {
      if (anchorWin && anchorWin.contentItem) {
        anchorPos = root.mapToItem(anchorWin.contentItem, 0, 0)
      }
    }

    LiquidGlassTile {
      id: card
      width: Style.space(258)
      height: Math.ceil(menuCol.implicitHeight) + Style.space(14)
      x: Math.max(Style.space(8), Math.min(popup.width - width - Style.space(8), Math.round(popup.anchorPos.x)))
      y: popup.barThick + Style.space(6)
      radius: Style.space(16)
      fillTint: Qt.rgba(0.095, 0.135, 0.20, 0.72)

      property real shown: root.popupOpen ? 1 : 0
      Behavior on shown {
        id: showAnim
        NumberAnimation {
          duration: Style.duration(showAnim.targetValue > 0 ? 170 : 110)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }
      opacity: shown
      scale: 0.96 + 0.04 * shown
      transformOrigin: Item.TopLeft

      MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

      Item {
        id: keyTrap
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.close()
        Keys.onDownPressed: root.stepHighlight(1)
        Keys.onUpPressed: root.stepHighlight(-1)
        Keys.onReturnPressed: if (root.highlightedIndex >= 0) root.activateItem(root.menuItems[root.highlightedIndex])
        Keys.onEnterPressed: if (root.highlightedIndex >= 0) root.activateItem(root.menuItems[root.highlightedIndex])
      }

      Column {
        id: menuCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(7)
        spacing: Style.space(1)

        Repeater {
          model: root.menuItems

          Item {
            id: menuRow
            required property var modelData
            required property int index
            width: parent.width
            height: modelData.kind === "sep" ? Style.space(11) : Style.space(29)

            // Crisp macOS 26 Tahoe inset hairline divider
            Rectangle {
              visible: modelData.kind === "sep"
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(10)
              height: 1
              color: Qt.rgba(1, 1, 1, 0.13)
            }

            // Rounded Apple Blue hover capsule with exact macOS 26 Tahoe SF Symbol icon
            Rectangle {
              visible: modelData.kind === "item"
              anchors.fill: parent
              radius: Style.space(8)
              readonly property bool isHot: itemMa.containsMouse || root.highlightedIndex === menuRow.index
              color: isHot ? root.appleBlue : "transparent"

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(9)

                // Exact macOS 26 Tahoe SF Symbol menu item icon
                Item {
                  Layout.preferredWidth: Style.space(16)
                  Layout.preferredHeight: Style.space(16)

                  Image {
                    anchors.centerIn: parent
                    width: Style.space(14)
                    height: Style.space(14)
                    source: menuRow.modelData.icon ? (root.sfDir + menuRow.modelData.icon + ".svg") : ""
                    sourceSize: Qt.size(36, 36)
                    smooth: true
                    mipmap: true
                    opacity: parent.parent.parent.isHot ? 1.0 : 0.86
                  }
                }

                Text {
                  textFormat: Text.PlainText
                  text: menuRow.modelData.label || ""
                  color: "#FFFFFF"
                  opacity: parent.parent.isHot ? 1.0 : 0.94
                  font.family: root.uiFont
                  font.pixelSize: Style.space(13)
                  font.weight: menuRow.modelData.id === "about" ? Font.Medium : Font.Normal
                  Layout.fillWidth: true
                  elide: Text.ElideRight
                }

                Text {
                  visible: (menuRow.modelData.shortcut || "") !== ""
                  textFormat: Text.PlainText
                  text: menuRow.modelData.shortcut || ""
                  color: parent.parent.isHot ? Qt.rgba(1, 1, 1, 0.90) : root.secondaryText
                  font.family: root.uiFont
                  font.pixelSize: Style.space(11.5)
                  font.weight: Font.Normal
                }
              }

              MouseArea {
                id: itemMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.highlightedIndex = menuRow.index
                onExited: if (root.highlightedIndex === menuRow.index) root.highlightedIndex = -1
                onClicked: root.activateItem(menuRow.modelData)
              }
            }
          }
        }
      }
    }
  }

  // Native macOS 26 Tahoe Liquid Glass "About This Omarchy" Window
  AboutWindow {
    id: aboutWindow
    bar: root.bar
    anchorWindow: root.QsWindow.window
    strings: strings
    open: root.aboutOpen
    sfDir: root.sfDir
    onCloseRequested: root.aboutOpen = false
  }
}
