import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "nomanbinbasheer.macos-active-app"

  property string activeMenu: "" // "", "app", "file", "window"

  readonly property var toplevel: ToplevelManager.activeToplevel
  readonly property string rawAppId: toplevel ? String(toplevel.appId || "") : ""
  readonly property string rawTitle: toplevel ? String(toplevel.title || "") : ""

  function prettyAppName(appId, title) {
    var id = String(appId || "").trim()
    var low = id.toLowerCase()
    if (!id) return strings.t("finder")

    var known = {
      "com.mitchellh.ghostty": "Ghostty",
      "ghostty": "Ghostty",
      "alacritty": "Alacritty",
      "kitty": "Kitty",
      "foot": "Foot",
      "google-chrome": "Chrome",
      "chromium": "Chromium",
      "brave-browser": "Brave",
      "firefox": "Firefox",
      "zen": "Zen",
      "org.gnome.nautilus": "Finder",
      "folio": "Finder",
      "tahoe-finder": "Finder",
      "tahoe-finder-chooser": "Finder",
      "folio-chooser": "Finder",
      "code": "VS Code",
      "code-url-handler": "VS Code",
      "cursor": "Cursor",
      "spotify": "Spotify",
      "discord": "Discord",
      "slack": "Slack",
      "obsidian": "Obsidian",
      "telegram-desktop": "Telegram",
      "org.telegram.desktop": "Telegram",
      "signal": "Signal",
      "t3-code": "T3 Code",
      "t3code": "T3 Code",
      "com.t3tools.t3code": "T3 Code",
      "omaview": "Preview",
      "plain": "TextEdit",
      "omawrite": "Notes",
      "omacalc": "Calculator"
    }
    if (known[low]) return known[low]

    if (low === "electron" && title) {
      var parts = title.split(" - ")
      var last = parts[parts.length - 1].trim()
      if (last.length > 0 && last.length <= 24) return last
    }

    var segment = id
    if (segment.indexOf(".") !== -1) {
      var segs = segment.split(".")
      segment = segs[segs.length - 1]
    }
    segment = segment.replace(/[-_]+/g, " ").trim()
    if (!segment) return strings.t("finder")
    return segment.replace(/\b\w/g, function(ch) { return ch.toUpperCase() })
  }

  readonly property string appName: prettyAppName(rawAppId, rawTitle)

  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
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

  readonly property string snapBin: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/bin/macos-window-snap"

  readonly property var currentItems: {
    if (activeMenu === "app") {
      return [
        { kind: "item", label: strings.t("minimize"), shortcut: "❖M", cmd: "omarchy-hyprland-window-minimize" },
        { kind: "item", label: strings.t("zoomWindow"), shortcut: "⌃⌥↑", cmd: root.snapBin + " zoom" },
        { kind: "item", label: strings.t("fullscreen"), shortcut: "❖F", cmd: "hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = \"fullscreen\" })'" },
        { kind: "sep" },
        { kind: "item", label: strings.t("quitApp").arg(root.appName), shortcut: "❖W", cmd: "hyprctl dispatch 'hl.dsp.window.close()'" }
      ]
    }
    if (activeMenu === "file") {
      return [
        { kind: "item", label: strings.t("newTerminal"), shortcut: "❖⏎", cmd: "omarchy-launch-terminal" },
        { kind: "item", label: strings.t("newBrowser"), shortcut: "⇧❖B", cmd: "omarchy-launch-browser" },
        { kind: "item", label: strings.t("openFiles"), shortcut: "⇧❖F", cmd: "command -v tahoe-finder >/dev/null && exec tahoe-finder || exec omarchy launch files" },
        { kind: "sep" },
        { kind: "item", label: strings.t("screenshot"), shortcut: "Print", cmd: "omarchy-capture-screenshot" },
        { kind: "item", label: strings.t("clipboard"), shortcut: "⌃❖V", cmd: "omarchy-shell shell toggle omarchy.clipboard" }
      ]
    }
    if (activeMenu === "window") {
      return [
        { kind: "item", label: strings.t("minimize"), shortcut: "❖M", cmd: "omarchy-hyprland-window-minimize" },
        { kind: "item", label: strings.t("zoomWindow"), shortcut: "⌃⌥↑", cmd: root.snapBin + " zoom" },
        { kind: "item", label: strings.t("centerWindow"), shortcut: "⌃⌥C", cmd: root.snapBin + " center" },
        { kind: "sep" },
        { kind: "item", label: strings.t("tileLeft"), shortcut: "⌃⌥←", cmd: root.snapBin + " left" },
        { kind: "item", label: strings.t("tileRight"), shortcut: "⌃⌥→", cmd: root.snapBin + " right" },
        { kind: "item", label: strings.t("tilePair"), shortcut: "⌃⌥P", cmd: root.snapBin + " pair" },
        { kind: "sep" },
        { kind: "item", label: strings.t("fullscreen"), shortcut: "❖F", cmd: "hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = \"fullscreen\" })'" },
        { kind: "item", label: strings.t("toggleFloat"), shortcut: "❖T", cmd: "hyprctl dispatch 'hl.dsp.window.float({ action = \"toggle\" })'" },
        { kind: "item", label: strings.t("cycleLayout"), shortcut: "", cmd: "omarchy-hyprland-workspace-layout-toggle" },
        { kind: "sep" },
        { kind: "item", label: strings.t("closeWindow"), shortcut: "❖W", cmd: "hyprctl dispatch 'hl.dsp.window.close()'" }
      ]
    }
    return []
  }

  readonly property Item currentAnchor: activeMenu === "file" ? fileBtn : (activeMenu === "window" ? windowBtn : appBtn)

  function close() { activeMenu = "" }
  function toggleMenu(name) { activeMenu = (activeMenu === name) ? "" : name }

  // Dedicated popout coordinator handle so Omarchy's one-popup-at-a-time
  // handoff still works without triggering the bar's accent underline indicator.
  QtObject {
    id: popoutOwner
    function close() { root.close() }
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  visible: !vertical
  implicitWidth: visible ? Math.ceil(menuRow.implicitWidth) : 0
  implicitHeight: barSize

  Row {
    id: menuRow
    anchors.verticalCenter: parent.verticalCenter
    height: parent.height
    spacing: Style.space(2)

    Rectangle {
      id: appBtn
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(Style.space(180), Math.ceil(appText.implicitWidth) + Style.space(16))
      height: Math.max(Style.space(20), parent.height - Style.space(6))
      radius: Style.space(6)
      color: (root.activeMenu === "app" || appMa.containsMouse) ? root.pillHover : "transparent"
      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Text {
        id: appText
        anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.right: parent.right
        anchors.leftMargin: Style.space(8); anchors.rightMargin: Style.space(8)
        textFormat: Text.PlainText; text: root.appName; elide: Text.ElideRight
        color: root.fg; font.family: root.uiFont; font.pixelSize: Style.space(13); font.weight: Font.Bold
        renderType: Text.NativeRendering
      }

      MouseArea {
        id: appMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onEntered: if (root.activeMenu !== "" && root.activeMenu !== "app") root.activeMenu = "app"
        onClicked: root.toggleMenu("app")
      }
    }

    Rectangle {
      id: fileBtn
      anchors.verticalCenter: parent.verticalCenter
      width: Math.ceil(fileText.implicitWidth) + Style.space(16)
      height: Math.max(Style.space(20), parent.height - Style.space(6))
      radius: Style.space(6)
      color: (root.activeMenu === "file" || fileMa.containsMouse) ? root.pillHover : "transparent"
      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Text {
        id: fileText
        anchors.centerIn: parent; textFormat: Text.PlainText; text: strings.t("file")
        color: root.fg; opacity: root.activeMenu === "file" ? 1.0 : 0.90; font.family: root.uiFont; font.pixelSize: Style.space(13); font.weight: Font.Normal
        renderType: Text.NativeRendering
      }

      MouseArea {
        id: fileMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onEntered: if (root.activeMenu !== "" && root.activeMenu !== "file") root.activeMenu = "file"
        onClicked: root.toggleMenu("file")
      }
    }

    Rectangle {
      id: windowBtn
      anchors.verticalCenter: parent.verticalCenter
      width: Math.ceil(windowText.implicitWidth) + Style.space(16)
      height: Math.max(Style.space(20), parent.height - Style.space(6))
      radius: Style.space(6)
      color: (root.activeMenu === "window" || windowMa.containsMouse) ? root.pillHover : "transparent"
      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Text {
        id: windowText
        anchors.centerIn: parent; textFormat: Text.PlainText; text: strings.t("window")
        color: root.fg; opacity: root.activeMenu === "window" ? 1.0 : 0.90; font.family: root.uiFont; font.pixelSize: Style.space(13); font.weight: Font.Normal
        renderType: Text.NativeRendering
      }

      MouseArea {
        id: windowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onEntered: if (root.activeMenu !== "" && root.activeMenu !== "window") root.activeMenu = "window"
        onClicked: root.toggleMenu("window")
      }
    }
  }

  PanelWindow {
    id: popup
    readonly property var anchorWin: root.QsWindow.window
    screen: anchorWin ? anchorWin.screen : null

    visible: root.activeMenu !== "" || card.opacity > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-macos-popup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.activeMenu !== "" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    anchors { top: true; bottom: true; left: true; right: true }

    mask: Region {
      item: root.activeMenu !== "" ? dismissBackdrop : null
      Region { x: 0; y: 0; width: popup.width; height: root.bar ? root.bar.barSize : 28; intersection: Intersection.Subtract }
    }

    Connections {
      target: root
      function onActiveMenuChanged() {
        if (!root.bar) return
        if (root.activeMenu !== "") {
          root.bar.requestPopout(popoutOwner)
          Qt.callLater(function() { keyTrap.forceActiveFocus() })
        } else if (root.bar.activePopout === popoutOwner) {
          root.bar.releasePopout(popoutOwner)
        }
      }
    }

    MouseArea { id: dismissBackdrop; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton; onClicked: root.close() }

    readonly property real barThick: root.bar ? root.bar.barSize : 28
    readonly property point anchorPos: {
      var t = root.currentAnchor
      if (!t || !anchorWin || !anchorWin.contentItem) return Qt.point(44, 0)
      return t.mapToItem(anchorWin.contentItem, 0, 0)
    }

    Rectangle {
      id: card
      width: Style.space(232)
      height: Math.ceil(menuCol.implicitHeight) + Style.space(12)
      x: Math.max(Style.space(8), Math.min(popup.width - width - Style.space(8), Math.round(popup.anchorPos.x)))
      y: popup.barThick + Style.space(6)
      radius: Style.space(14)
      color: root.glassSurface
      border.width: 1; border.color: root.glassOuterBorder

      Behavior on x { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }

      property real shown: root.activeMenu !== "" ? 1 : 0
      Behavior on shown {
        id: showAnim
        NumberAnimation { duration: Style.duration(showAnim.targetValue > 0 ? 150 : 100); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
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
          model: root.currentItems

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
                onClicked: {
                  var cmd = modelData ? String(modelData.cmd || "") : ""
                  root.close()
                  if (root.bar && cmd !== "") root.bar.run(cmd)
                }
              }
            }
          }
        }
      }
    }
  }
}
