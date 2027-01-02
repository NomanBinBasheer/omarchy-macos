import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "MenuModel.js" as MenuModel

BarWidget {
  id: root
  moduleName: "nomanbinbasheer.macos-active-app"

  property string activeMenu: "" // "", "app", "file", "window"
  property string displayedMenu: "file"
  property int highlightedIndex: -1
  property bool snapHide: false
  property var snapshot: ({})
  property bool snapshotReady: false
  property string pendingCmd: ""

  readonly property var menuOrder: ["app", "file", "window"]

  readonly property var toplevel: ToplevelManager.activeToplevel
  readonly property string rawAppId: toplevel ? String(toplevel.appId || "") : ""
  readonly property string rawTitle: toplevel ? String(toplevel.title || "") : ""
  readonly property string appName: MenuModel.prettyAppName(rawAppId, rawTitle, strings.t("finder"))

  readonly property string sfDir: "file://" + Quickshell.env("HOME") + "/.config/omarchy/assets/macos-sf/"
  readonly property string snapBin: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/bin/macos-window-snap"
  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color fg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color barPillActive: Qt.rgba(1, 1, 1, 0.24)
  readonly property color primaryText: "#FFFFFF"
  readonly property color secondaryText: Qt.rgba(1, 1, 1, 0.56)
  readonly property color appleBlue: "#0A84FF"
  readonly property color recordingRed: "#FF453A"

  readonly property var menuContext: {
    var snap = root.snapshot || {}
    var out = {}
    for (var k in snap) out[k] = snap[k]
    out.snapshotReady = root.snapshotReady
    out.hasFallbackActive = root.toplevel !== null
    out.fallbackAppName = root.appName
    return out
  }

  readonly property var currentItems: {
    var menu = root.activeMenu !== "" ? root.activeMenu : root.displayedMenu
    if (!menu) return []
    return MenuModel.buildItems(
      menu,
      root.menuContext,
      function(key) { return strings.t(key) },
      { snapBin: root.snapBin }
    )
  }

  readonly property Item currentAnchor: {
    var menu = root.activeMenu !== "" ? root.activeMenu : root.displayedMenu
    if (menu === "file") return fileBtn
    if (menu === "window") return windowBtn
    return appBtn
  }

  function refreshSnapshot() {
    if (snapshotProc.running) return
    snapshotProc.running = true
  }

  function openMenu(name) {
    if (!name) {
      close()
      return
    }
    snapHide = false
    displayedMenu = name
    highlightedIndex = -1
    activeMenu = name
    refreshSnapshot()
    popup.updateAnchor()
    Qt.callLater(popup.updateAnchor)
  }

  function toggleMenu(name) {
    if (activeMenu === name) close()
    else openMenu(name)
  }

  function switchMenuBy(delta) {
    if (activeMenu === "") return
    var idx = menuOrder.indexOf(activeMenu)
    if (idx < 0) idx = 0
    var next = menuOrder[(idx + delta + menuOrder.length) % menuOrder.length]
    openMenu(next)
  }

  function close() {
    activeMenu = ""
    highlightedIndex = -1
  }

  function instantClose() {
    snapHide = true
    activeMenu = ""
    highlightedIndex = -1
  }

  function stepHighlight(delta) {
    var next = MenuModel.nextSelectableIndex(root.currentItems, root.highlightedIndex, delta)
    if (next >= 0) {
      root.highlightedIndex = next
      var item = menuRep.itemAt(next)
      if (item && menuFlick.contentHeight > menuFlick.height) {
        if (item.y < menuFlick.contentY) {
          menuFlick.contentY = item.y
        } else if (item.y + item.height > menuFlick.contentY + menuFlick.height) {
          menuFlick.contentY = Math.max(0, item.y + item.height - menuFlick.height)
        }
      }
    }
  }

  function activateItem(item) {
    if (!item || item.kind !== "item" || item.enabled === false) return
    var cmd = String(item.cmd || "")
    var mode = String(item.delayMode || "instant")
    if (cmd === "") {
      root.close()
      return
    }

    if (mode === "capture") {
      root.pendingCmd = cmd
      root.instantClose()
      pendingCmdTimer.interval = 160
      pendingCmdTimer.restart()
      return
    }

    if (mode === "overlay") {
      root.pendingCmd = cmd
      root.close()
      pendingCmdTimer.interval = 40
      pendingCmdTimer.restart()
      return
    }

    root.close()
    if (root.bar) root.bar.run(cmd)
  }

  Component.onCompleted: refreshSnapshot()

  onRawAppIdChanged: {
    if (activeMenu !== "") {
      refreshSnapshot()
      Qt.callLater(popup.updateAnchor)
    }
  }

  Timer {
    id: pendingCmdTimer
    repeat: false
    onTriggered: {
      var cmd = root.pendingCmd
      root.pendingCmd = ""
      if (root.bar && cmd !== "") root.bar.run(cmd)
    }
  }

  Timer {
    id: eventRefreshTimer
    interval: 120
    repeat: false
    onTriggered: if (root.activeMenu !== "") root.refreshSnapshot()
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (root.activeMenu === "") return
      var name = event ? String(event.name || "") : ""
      if (name === "openwindow" || name === "closewindow" || name === "movewindowv2"
          || name === "activewindowv2" || name === "fullscreen" || name === "changefloatingmode"
          || name === "pin" || name === "workspacev2") {
        eventRefreshTimer.restart()
      }
    }
  }

  Process {
    id: snapshotProc
    command: ["python3", root.snapBin, "snapshot"]
    stdout: StdioCollector {
      onStreamFinished: {
        var raw = String(text || "").trim()
        if (!raw) return
        try {
          var parsed = JSON.parse(raw)
          if (parsed && typeof parsed === "object") {
            root.snapshot = parsed
            root.snapshotReady = true
          }
        } catch (e) {
        }
      }
    }
  }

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
      color: (root.activeMenu === "app") ? root.barPillActive : "transparent"
      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
      onWidthChanged: if (root.activeMenu !== "") Qt.callLater(popup.updateAnchor)

      Text {
        id: appText
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Style.space(8)
        anchors.rightMargin: Style.space(8)
        textFormat: Text.PlainText
        text: root.appName
        elide: Text.ElideRight
        color: root.fg
        font.family: root.uiFont
        font.pixelSize: Style.space(13)
        font.weight: Font.Bold
        renderType: Text.NativeRendering
      }

      MouseArea {
        id: appMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: if (root.activeMenu !== "" && root.activeMenu !== "app") root.openMenu("app")
        onClicked: root.toggleMenu("app")
      }
    }

    Rectangle {
      id: fileBtn
      anchors.verticalCenter: parent.verticalCenter
      width: Math.ceil(fileText.implicitWidth) + Style.space(16)
      height: Math.max(Style.space(20), parent.height - Style.space(6))
      radius: Style.space(6)
      color: (root.activeMenu === "file") ? root.barPillActive : "transparent"
      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Text {
        id: fileText
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: strings.t("file")
        color: root.fg
        opacity: root.activeMenu === "file" ? 1.0 : 0.90
        font.family: root.uiFont
        font.pixelSize: Style.space(13)
        font.weight: Font.Normal
        renderType: Text.NativeRendering
      }

      MouseArea {
        id: fileMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: if (root.activeMenu !== "" && root.activeMenu !== "file") root.openMenu("file")
        onClicked: root.toggleMenu("file")
      }
    }

    Rectangle {
      id: windowBtn
      anchors.verticalCenter: parent.verticalCenter
      width: Math.ceil(windowText.implicitWidth) + Style.space(16)
      height: Math.max(Style.space(20), parent.height - Style.space(6))
      radius: Style.space(6)
      color: (root.activeMenu === "window") ? root.barPillActive : "transparent"
      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Text {
        id: windowText
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: strings.t("window")
        color: root.fg
        opacity: root.activeMenu === "window" ? 1.0 : 0.90
        font.family: root.uiFont
        font.pixelSize: Style.space(13)
        font.weight: Font.Normal
        renderType: Text.NativeRendering
      }

      MouseArea {
        id: windowMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: if (root.activeMenu !== "" && root.activeMenu !== "window") root.openMenu("window")
        onClicked: root.toggleMenu("window")
      }
    }
  }

  PanelWindow {
    id: popup
    readonly property var anchorWin: root.QsWindow.window
    screen: anchorWin ? anchorWin.screen : null

    visible: !root.snapHide && (root.activeMenu !== "" || card.opacity > 0.005)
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
        if (root.activeMenu !== "") popup.updateAnchor()
        if (!root.bar) return
        if (root.activeMenu !== "") {
          root.bar.requestPopout(popoutOwner)
          Qt.callLater(function() { keyTrap.forceActiveFocus() })
        } else if (root.bar.activePopout === popoutOwner) {
          root.bar.releasePopout(popoutOwner)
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
    readonly property real maxListHeight: Math.max(Style.space(180), popup.height - barThick - Style.space(32))
    property point anchorPos: Qt.point(44, 0)

    function updateAnchor() {
      var t = root.currentAnchor
      if (t && anchorWin && anchorWin.contentItem) {
        anchorPos = t.mapToItem(anchorWin.contentItem, 0, 0)
      }
    }

    LiquidGlassTile {
      id: card
      readonly property string shownMenu: root.activeMenu !== "" ? root.activeMenu : root.displayedMenu
      width: shownMenu === "window" ? Style.space(276) : Style.space(262)
      height: Math.min(Math.ceil(menuCol.implicitHeight), popup.maxListHeight) + Style.space(14)
      x: Math.max(Style.space(8), Math.min(popup.width - width - Style.space(8), Math.round(popup.anchorPos.x)))
      y: popup.barThick + Style.space(6)
      radius: Style.space(16)
      fillTint: Qt.rgba(0.095, 0.135, 0.20, 0.74)

      Behavior on x {
        enabled: root.activeMenu !== "" && card.opacity > 0.5
        NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic }
      }

      property real shown: root.activeMenu !== "" ? 1 : 0
      Behavior on shown {
        id: showAnim
        enabled: !root.snapHide
        NumberAnimation {
          duration: Style.duration(showAnim.targetValue > 0 ? 160 : 105)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }
      opacity: root.snapHide ? 0 : shown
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
        Keys.onLeftPressed: root.switchMenuBy(-1)
        Keys.onRightPressed: root.switchMenuBy(1)
        Keys.onReturnPressed: if (root.highlightedIndex >= 0) root.activateItem(root.currentItems[root.highlightedIndex])
        Keys.onEnterPressed: if (root.highlightedIndex >= 0) root.activateItem(root.currentItems[root.highlightedIndex])
        Keys.onSpacePressed: if (root.highlightedIndex >= 0) root.activateItem(root.currentItems[root.highlightedIndex])
      }

      Flickable {
        id: menuFlick
        anchors.fill: parent
        anchors.margins: Style.space(7)
        contentWidth: width
        contentHeight: menuCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
          id: menuCol
          width: menuFlick.width
          spacing: Style.space(1)

          Repeater {
            id: menuRep
            model: root.currentItems

            Item {
              id: rowItem
              required property var modelData
              required property int index
              readonly property string kind: modelData ? String(modelData.kind || "item") : "item"
              readonly property bool rowEnabled: !modelData || modelData.enabled !== false
              readonly property bool isHot: kind === "item" && rowEnabled && (itemMa.containsMouse || root.highlightedIndex === rowItem.index)

              width: menuCol.width
              height: kind === "sep"
                ? Style.space(11)
                : (kind === "header" ? Style.space(20) : Style.space(28))

              // Inset hairline divider
              Rectangle {
                visible: rowItem.kind === "sep"
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                height: 1
                color: Qt.rgba(1, 1, 1, 0.13)
              }

              // Subtle macOS section header
              Text {
                visible: rowItem.kind === "header"
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                textFormat: Text.PlainText
                text: rowItem.modelData ? String(rowItem.modelData.label || "") : ""
                color: Qt.rgba(1, 1, 1, 0.44)
                font.family: root.uiFont
                font.pixelSize: Style.space(11)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                renderType: Text.NativeRendering
              }

              // Interactive menu row
              Rectangle {
                visible: rowItem.kind === "item"
                anchors.fill: parent
                radius: Style.space(8)
                color: rowItem.isHot
                  ? ((rowItem.modelData && rowItem.modelData.destructive) ? "#D93829" : root.appleBlue)
                  : "transparent"

                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(10)
                  anchors.rightMargin: Style.space(10)
                  spacing: Style.space(8)

                  // Leading icon / checkmark / window state indicator
                  Item {
                    Layout.preferredWidth: Style.space(16)
                    Layout.preferredHeight: Style.space(16)

                    // Open-window minimized diamond
                    Text {
                      visible: !!(rowItem.modelData && rowItem.modelData.isWindowRow && rowItem.modelData.windowMinimized)
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: "◆"
                      color: "#FFFFFF"
                      opacity: rowItem.isHot ? 0.95 : 0.56
                      font.family: root.uiFont
                      font.pixelSize: Style.space(9)
                      renderType: Text.NativeRendering
                    }

                    // Checkmark (active window or checked toggle) or SF Symbol
                    Image {
                      id: iconImg
                      readonly property bool showCheck: !!(rowItem.modelData && (rowItem.modelData.checked || (rowItem.modelData.isWindowRow && rowItem.modelData.windowFocused)))
                      readonly property string iconName: showCheck
                        ? "checkmark"
                        : ((rowItem.modelData && !rowItem.modelData.isWindowRow && rowItem.modelData.icon) ? String(rowItem.modelData.icon) : "")
                      visible: iconName !== ""
                      anchors.centerIn: parent
                      width: showCheck ? Style.space(12) : Style.space(14)
                      height: showCheck ? Style.space(12) : Style.space(14)
                      source: iconName !== "" ? (root.sfDir + iconName + ".svg") : ""
                      sourceSize: Qt.size(36, 36)
                      smooth: true
                      mipmap: true
                      opacity: !rowItem.rowEnabled ? 0.30 : (rowItem.isHot ? 1.0 : (showCheck ? 0.96 : 0.86))
                      transform: Scale {
                        origin.x: iconImg.width / 2
                        origin.y: iconImg.height / 2
                        xScale: (rowItem.modelData && rowItem.modelData.iconFlipX) ? -1 : 1
                        yScale: (rowItem.modelData && rowItem.modelData.iconFlipY) ? -1 : 1
                      }
                    }
                  }

                  Text {
                    textFormat: Text.PlainText
                    text: rowItem.modelData ? String(rowItem.modelData.label || "") : ""
                    color: root.primaryText
                    opacity: !rowItem.rowEnabled ? 0.34 : (rowItem.isHot ? 1.0 : 0.94)
                    font.family: root.uiFont
                    font.pixelSize: Style.space(13)
                    font.weight: (rowItem.modelData && rowItem.modelData.windowFocused) ? Font.Medium : Font.Normal
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    renderType: Text.NativeRendering
                  }

                  // Live recording indicator dot
                  Rectangle {
                    visible: !!(rowItem.modelData && rowItem.modelData.recordingDot)
                    Layout.preferredWidth: Style.space(7)
                    Layout.preferredHeight: Style.space(7)
                    radius: Style.space(3.5)
                    color: rowItem.isHot ? "#FFFFFF" : root.recordingRed
                  }

                  // Compact count badge (e.g. minimized count or app window count)
                  Rectangle {
                    readonly property string badgeText: rowItem.modelData ? String(rowItem.modelData.badge || "") : ""
                    visible: badgeText !== ""
                    Layout.preferredWidth: Math.max(Style.space(18), Math.ceil(badgeLabel.implicitWidth) + Style.space(8))
                    Layout.preferredHeight: Style.space(16)
                    radius: Style.space(8)
                    color: rowItem.isHot ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.13)

                    Text {
                      id: badgeLabel
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: parent.badgeText
                      color: "#FFFFFF"
                      opacity: rowItem.rowEnabled ? 0.92 : 0.40
                      font.family: root.uiFont
                      font.pixelSize: Style.space(10.5)
                      font.weight: Font.DemiBold
                      renderType: Text.NativeRendering
                    }
                  }

                  Text {
                    readonly property string scText: rowItem.modelData ? String(rowItem.modelData.shortcut || "") : ""
                    visible: scText !== ""
                    textFormat: Text.PlainText
                    text: scText
                    color: rowItem.isHot ? Qt.rgba(1, 1, 1, 0.90) : root.secondaryText
                    opacity: rowItem.rowEnabled ? 1.0 : 0.36
                    font.family: root.uiFont
                    font.pixelSize: Style.space(11.5)
                    font.weight: Font.Normal
                    renderType: Text.NativeRendering
                  }
                }

                MouseArea {
                  id: itemMa
                  anchors.fill: parent
                  enabled: rowItem.rowEnabled
                  hoverEnabled: true
                  cursorShape: rowItem.rowEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onEntered: if (rowItem.rowEnabled) root.highlightedIndex = rowItem.index
                  onExited: if (root.highlightedIndex === rowItem.index) root.highlightedIndex = -1
                  onClicked: root.activateItem(rowItem.modelData)
                }
              }
            }
          }
        }
      }
    }
  }
}
