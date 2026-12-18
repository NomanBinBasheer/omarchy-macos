import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "StatusGlyphs.js" as StatusGlyphs

Panel {
  id: root
  moduleName: "nomanbinbasheer.macos-superwhisper"
  ipcTarget: "superwhisper"
  manageIpc: false

  property string page: ""
  property int rowIndex: 0
  property bool cursorActive: false
  property double nowSec: Date.now() / 1000

  // macOS 26 Tahoe Liquid Glass design tokens
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"
  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color appleBlue: "#0A84FF"
  readonly property color appleBlueVivid: "#007AFF"
  readonly property color appleGreen: "#30D158"
  readonly property color appleAmber: "#FF9F0A"
  readonly property color appleRed: "#FF453A"
  readonly property color applePink: "#FF375F"
  readonly property color applePurple: "#BF5AF2"
  readonly property color appleIndigo: "#5E5CE6"
  readonly property color appleSlate: "#8E8E93"
  readonly property color textPrimary: "#FFFFFF"
  readonly property color textSecondary: Qt.rgba(1, 1, 1, 0.76)
  readonly property color textMuted: Qt.rgba(1, 1, 1, 0.54)
  readonly property color glassFill: Qt.rgba(0.11, 0.16, 0.24, 0.62)
  readonly property color glassFillHover: Qt.rgba(0.17, 0.23, 0.33, 0.72)
  readonly property color barPillHover: Qt.rgba(1, 1, 1, 0.14)
  readonly property color barPillActive: Qt.rgba(1, 1, 1, 0.22)

  readonly property real iconSize: Math.max(8, Math.min(24, Number(setting("iconSize", 18))))
  readonly property real barGlyphSize: Style.bar.iconSize > 0
    ? Style.bar.iconSize * 1000 / 613 * iconSize / 20
    : Style.space(iconSize)

  readonly property var trayItem: {
    var values = SystemTray.items.values
    for (var i = 0; i < values.length; i++) {
      if (String(values[i].id) === "superwhisper") return values[i]
    }
    return null
  }
  readonly property string frame: trayItem ? Model.frameName(trayItem.icon) : ""
  readonly property string liveState: Model.stateLabel(frame)
  readonly property bool serviceOn: sw.powerBusy ? sw.powerOn : (sw.running || trayItem !== null)
  readonly property color barIconColor: serviceOn ? (root.opened ? "#FFFFFF" : barForeground) : Qt.rgba(barForeground.r, barForeground.g, barForeground.b, 0.45)

  readonly property bool canChooseProcessing: sw.processingOptions.length > 1
  readonly property var settingRows: (canChooseProcessing ? [{ id: "processing", label: "Processing", icon: "sparkles", badge: applePurple }] : []).concat([
    { id: "language", label: "Language", icon: "globe", badge: appleBlue },
    { id: "tone", label: "Tone", icon: "wand-stars", badge: appleAmber },
    { id: "microphone", label: "Microphone", icon: "mic-fill", badge: applePink }
  ])
  readonly property var rows: ["power"].concat(sw.running
    ? settingRows.map(function(r) { return r.id }).concat(sw.last ? ["last", "history", "settings"] : ["history", "settings"])
    : ["settings"])
  readonly property var pageOptions: optionsFor(page)
  readonly property string currentRow: cursorActive && page === "" ? rows[Math.min(rowIndex, rows.length - 1)] : ""

  function optionsFor(id) {
    if (id === "processing") return canChooseProcessing ? sw.processingOptions : []
    if (id === "language") return sw.languages
    if (id === "tone") return sw.tones
    if (id === "microphone") return sw.microphones
    return []
  }

  function valueOf(id) {
    if (id === "processing") return sw.processing
    if (id === "language") return sw.language
    if (id === "tone") return sw.tone
    if (id === "microphone") return sw.microphone
    return ""
  }

  function titleOf(id) {
    for (var i = 0; i < settingRows.length; i++) if (settingRows[i].id === id) return settingRows[i].label
    return ""
  }

  function labelOf(id) {
    var options = optionsFor(id)
    var index = Model.optionIndex(options, valueOf(id))
    if (index >= 0) return String(options[index].label)
    return id === "language" && sw.languageLabel !== "" ? sw.languageLabel + ", unsupported" : ""
  }

  readonly property bool languageUnsupported: sw.running && sw.languages.length > 0
    && Model.optionIndex(sw.languages, sw.language) < 0

  function openPage(id, byPointer) {
    page = id
    rowIndex = Math.max(0, Model.optionIndex(optionsFor(id), valueOf(id)))
    if (byPointer) cursorActive = false
    Qt.callLater(scrollCursorIntoView)
  }

  function leavePage(byPointer) {
    var from = page
    page = ""
    panelFlick.contentY = 0
    rowIndex = Math.max(0, rows.indexOf(from))
    if (byPointer) cursorActive = false
  }

  function choose(value, byPointer) {
    if (page === "processing") sw.setProcessing(value)
    else if (page === "language") sw.setLanguage(value)
    else if (page === "tone") sw.setTone(value)
    else if (page === "microphone") sw.setMicrophone(value)
    leavePage(byPointer)
  }

  function moveCursor(dx, dy) {
    cursorActive = true
    if (page !== "") {
      if (dx < 0) { leavePage(); return }
      if (dy === 0) return
      rowIndex = Math.max(-1, Math.min(pageOptions.length - 1, rowIndex + dy))
      scrollCursorIntoView()
      return
    }
    if (dx > 0 && optionsFor(currentRow).length > 0) { openPage(currentRow); return }
    if (dy === 0) return
    rowIndex = Math.max(0, Math.min(rows.length - 1, rowIndex + dy))
  }

  function setRowCursor(id) {
    cursorActive = true
    rowIndex = Math.max(0, rows.indexOf(id))
  }

  function activateCursor() {
    if (page !== "") {
      if (rowIndex < 0) leavePage()
      else if (rowIndex < pageOptions.length) choose(String(pageOptions[rowIndex].value))
      return
    }
    activate(currentRow)
  }

  function openSettings(tab) {
    Quickshell.execDetached([sw.cli, "settings"].concat(tab ? [tab] : []))
  }

  function activate(id) {
    if (optionsFor(id).length > 0) openPage(id)
    else if (id === "last") sw.copyLast()
    else if (id === "history") { root.openSettings("history"); root.close() }
    else if (id === "settings") { root.openSettings(""); root.close() }
    else if (id === "power") sw.togglePower()
  }

  function scrollCursorIntoView() {
    if (page === "" || rowIndex < 0 || rowIndex >= optionColumn.children.length) return
    var item = optionColumn.children[rowIndex]
    Qt.callLater(function() {
      if (!item) return
      var margin = Style.space(6)
      var top = item.mapToItem(panelFlick.contentItem, 0, 0).y
      var bottom = top + item.height
      var maxY = Math.max(0, panelFlick.contentHeight - panelFlick.height)
      if (top < panelFlick.contentY + margin) panelFlick.contentY = Math.max(0, top - margin)
      else if (bottom > panelFlick.contentY + panelFlick.height - margin) panelFlick.contentY = Math.min(maxY, bottom + margin - panelFlick.height)
    })
  }

  implicitWidth: Style.space(30)
  implicitHeight: bar ? bar.barSize : Style.space(28)

  function openPanel() { root.open() }
  function togglePanel() { if (root.opened) root.close(); else root.openPanel() }

  onOpenedChanged: {
    if (root.bar) {
      if (opened) root.bar.requestPopout(root)
      else if (root.bar.activePopout === root) root.bar.releasePopout(root)
    }
    if (opened) {
      popup.refreshAnchor()
      page = ""
      cursorActive = false
      rowIndex = 0
      nowSec = Date.now() / 1000
      panelFlick.contentY = 0
      sw.refresh()
      Qt.callLater(function() { if (keyCatcher) keyCatcher.forceActiveFocus() })
    }
  }
  onFrameChanged: if (frame === "IconComplete" || frame === "IconReady") sw.refresh()
  onTrayItemChanged: sw.refresh()

  Service { id: sw }
  property alias service: sw

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.openPanel() }
    function close(): void { root.close() }
    function show(): void { root.openPanel() }
    function hide(): void { root.close() }
    function toggle(): void { root.togglePanel() }
    function refresh(): string { sw.refresh(); return "ok" }
    function page(name: string): string {
      if (root.optionsFor(name).length === 0) return "unknown page: " + name
      root.openPanel()
      Qt.callLater(function() { root.openPage(name) })
      return "ok"
    }
  }

  Component.onCompleted: sw.refresh()

  FontLoader { id: statusFont; source: "SuperwhisperStatus.ttf" }

  Timer { interval: 30000; repeat: true; running: root.opened; onTriggered: root.nowSec = Date.now() / 1000 }
  Timer { interval: 3000; repeat: true; running: root.opened && !sw.powerBusy; onTriggered: sw.refresh() }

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

  component MacSwitch: Rectangle {
    id: swCtrl
    property bool checked: false
    property bool busy: false
    signal toggled()

    width: Style.space(44)
    height: Style.space(26)
    radius: height / 2
    color: checked ? root.appleGreen : Qt.rgba(1, 1, 1, 0.22)
    opacity: busy ? 0.65 : 1.0
    Behavior on color { ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

    Rectangle {
      x: swCtrl.checked ? parent.width - width - 2.5 : 2.5
      anchors.verticalCenter: parent.verticalCenter
      width: parent.height - 5
      height: parent.height - 5
      radius: width / 2
      color: "#FFFFFF"
      Behavior on x { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: swCtrl.toggled()
    }
  }

  component StatusGlyph: Item {
    id: glyphRoot
    property real size: Style.font.icon
    property string frameName: "IconReady"
    property color color: "#FFFFFF"
    readonly property var marker: StatusGlyphs.markers[frameName]
    property bool centred: false
    readonly property real inkShift: !centred ? 0
      : (500 - (StatusGlyphs.inkCenters[frameName] || StatusGlyphs.inkCenters.IconReady)) / 1000 * Math.round(size)

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    Text {
      x: glyphRoot.inkShift
      width: parent.width; height: parent.height
      visible: statusFont.status === FontLoader.Ready
      textFormat: Text.PlainText
      text: StatusGlyphs.frames[glyphRoot.frameName] || StatusGlyphs.frames.IconReady
      color: glyphRoot.color
      font.family: statusFont.name
      font.pixelSize: Math.round(glyphRoot.size)
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
    }

    Text {
      x: glyphRoot.inkShift
      width: parent.width; height: parent.height
      visible: statusFont.status === FontLoader.Ready && glyphRoot.marker !== undefined
      textFormat: Text.PlainText
      text: glyphRoot.marker ? glyphRoot.marker.glyph : ""
      opacity: glyphRoot.marker ? glyphRoot.marker.opacity : 0
      color: glyphRoot.marker && glyphRoot.marker.color ? glyphRoot.marker.color : glyphRoot.color
      font.family: statusFont.name
      font.pixelSize: Math.round(glyphRoot.size)
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
    }
  }

  // ==================== TOP BAR SUPERWHISPER PILL BUTTON ====================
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

      StatusGlyph {
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2
        centred: true
        size: root.barGlyphSize
        frameName: root.frame !== "" ? root.frame : "IconReady"
        color: root.barIconColor
      }
    }

    MouseArea {
      id: barMa
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: function(mouse) {
        if (mouse.button === Qt.RightButton) root.openSettings("")
        else root.togglePanel()
      }
    }
  }

  // ==================== FLOATING MACOS 26 TAHOE SUPERWHISPER ====================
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

    property real anchorCenterX: popup.width - Style.space(420)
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
    readonly property int maxPanelHeight: Math.max(Style.space(260), popup.height - barThick - Style.space(28))

    Item {
      id: container
      width: popup.cardWidth
      height: Math.min(column.implicitHeight, popup.maxPanelHeight)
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
        id: keyCatcher
        anchors.fill: parent
        onMoveRequested: function(dx, dy) {
          if (!root.cursorActive) { root.cursorActive = true; return }
          root.moveCursor(dx, dy)
        }
        onActivateRequested: if (root.cursorActive) root.activateCursor()
        onCloseRequested: {
          if (root.page !== "") root.leavePage(false)
          else root.close()
        }
        onTabRequested: function(direction) { root.switchPanel(direction) }
        onTextKey: function(t) {
          var key = t.toLowerCase()
          if (key === "c") sw.copyLast()
          else if (key === "r") sw.refresh()
        }

        Flickable {
          id: panelFlick
          anchors.fill: parent
          contentWidth: width
          contentHeight: column.implicitHeight
          clip: contentHeight > height
          boundsBehavior: Flickable.StopAtBounds
          flickableDirection: Flickable.VerticalFlick
          interactive: contentHeight > height

          Column {
            id: column
            width: panelFlick.width
            spacing: Style.space(10)

            // ==================== CARD 1: HERO LIQUID GLASS CAPSULE ====================
            LiquidGlassTile {
              width: parent.width
              height: Style.space(70)
              radius: Style.space(24)

              // Solid white Tahoe circular icon badge with Superwhisper mark
              Rectangle {
                id: swBadge
                anchors.left: parent.left
                anchors.leftMargin: Style.space(14)
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(42); height: width; radius: width / 2
                color: sw.running ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.16)
                Behavior on color { ColorAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

                StatusGlyph {
                  anchors.centerIn: parent
                  centred: true
                  size: Style.space(28)
                  frameName: "IconReady"
                  color: root.liveState === "Recording" ? root.appleRed : (sw.running ? root.appleBlueVivid : "#FFFFFF")
                }
              }

              Column {
                anchors.left: swBadge.right; anchors.leftMargin: Style.space(12)
                anchors.right: swToggle.left; anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(2)

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: "Superwhisper"
                  color: root.textPrimary
                  font.family: root.uiFont
                  font.pixelSize: Style.space(16)
                  font.weight: Font.DemiBold
                  font.letterSpacing: -0.25
                  elide: Text.ElideRight
                }

                Row {
                  spacing: Style.space(6)
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    readonly property string msg: sw.actionIsError ? "" : sw.actionStatus
                    text: msg !== "" ? msg
                      : (((sw.powerBusy && sw.powerOn) || sw.warming || root.frame === "IconLoading") ? "Starting up…"
                        : sw.powerOn ? Model.processingLine(sw.processing) : "Off")
                    color: root.textSecondary
                    font.family: root.uiFont
                    font.pixelSize: Style.space(12)
                    font.weight: Font.Medium
                  }

                  Rectangle {
                    visible: root.liveState !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    width: liveTxt.implicitWidth + Style.space(12)
                    height: Style.space(18)
                    radius: height / 2
                    color: Qt.rgba(255 / 255, 69 / 255, 58 / 255, 0.24)
                    border.width: 1
                    border.color: Qt.rgba(255 / 255, 69 / 255, 58 / 255, 0.55)
                    Text {
                      id: liveTxt
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: root.liveState
                      color: root.appleRed
                      font.family: root.uiFont
                      font.pixelSize: Style.space(10)
                      font.weight: Font.DemiBold
                    }
                  }
                }
              }

              MacSwitch {
                id: swToggle
                anchors.right: parent.right
                anchors.rightMargin: Style.space(14)
                anchors.verticalCenter: parent.verticalCenter
                checked: sw.powerOn
                busy: sw.powerBusy
                onToggled: sw.togglePower()
              }
            }

            // ==================== CARD 2: SETTINGS GROUPED LIST (MAIN PAGE) ====================
            LiquidGlassTile {
              visible: root.page === "" && sw.running
              width: parent.width
              implicitHeight: settingsCol.implicitHeight + Style.space(12)
              radius: Style.space(22)

              Column {
                id: settingsCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.topMargin: Style.space(6); anchors.bottomMargin: Style.space(6)
                spacing: 0

                Repeater {
                  model: root.settingRows

                  Item {
                    id: sRow
                    required property var modelData
                    required property int index
                    readonly property bool hot: sRowMa.containsMouse || root.currentRow === modelData.id
                    readonly property bool warn: modelData.id === "language" && root.languageUnsupported
                    width: settingsCol.width
                    height: Style.space(44)

                    // Inset macOS HIG hairline divider
                    Rectangle {
                      visible: sRow.index > 0
                      anchors.top: parent.top
                      anchors.left: parent.left; anchors.leftMargin: Style.space(52)
                      anchors.right: parent.right; anchors.rightMargin: Style.space(14)
                      height: 1
                      color: Qt.rgba(1, 1, 1, 0.10)
                    }

                    // Hover highlight capsule
                    Rectangle {
                      anchors.fill: parent
                      anchors.leftMargin: Style.space(6); anchors.rightMargin: Style.space(6)
                      anchors.topMargin: Style.space(2); anchors.bottomMargin: Style.space(2)
                      radius: Style.space(14)
                      color: sRow.hot ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                      Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
                    }

                    RowLayout {
                      anchors.fill: parent
                      anchors.leftMargin: Style.space(14); anchors.rightMargin: Style.space(14)
                      spacing: Style.space(11)

                      // Colored circular Apple System Settings icon badge
                      Rectangle {
                        Layout.preferredWidth: Style.space(28); Layout.preferredHeight: Style.space(28)
                        radius: Style.space(14)
                        color: sRow.modelData.badge
                        SfIcon { anchors.centerIn: parent; iconSize: Style.space(14); icon: sRow.modelData.icon }
                      }

                      Text {
                        textFormat: Text.PlainText
                        text: sRow.modelData.label
                        color: root.textPrimary
                        font.family: root.uiFont
                        font.pixelSize: Style.space(13.5)
                        font.weight: Font.Medium
                      }

                      Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        text: root.labelOf(sRow.modelData.id)
                        color: sRow.warn ? root.appleRed : root.textSecondary
                        font.family: root.uiFont
                        font.pixelSize: Style.space(12.5)
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                      }

                      SfIcon {
                        Layout.preferredWidth: Style.space(11); Layout.preferredHeight: Style.space(11)
                        icon: "chevron-right"
                        opacity: 0.50
                      }
                    }

                    MouseArea {
                      id: sRowMa
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onEntered: root.setRowCursor(sRow.modelData.id)
                      onClicked: root.openPage(sRow.modelData.id, true)
                    }
                  }
                }
              }
            }

            // ==================== CARD 3: LATEST DICTATION & HISTORY ====================
            LiquidGlassTile {
              visible: root.page === "" && sw.running
              width: parent.width
              implicitHeight: dictCol.implicitHeight + Style.space(14)
              radius: Style.space(22)

              Column {
                id: dictCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.topMargin: Style.space(8); anchors.bottomMargin: Style.space(6)
                spacing: Style.space(6)

                // Click-to-copy latest dictation block
                Rectangle {
                  id: lastBox
                  visible: sw.last !== null
                  readonly property bool hot: lastMa.containsMouse || root.currentRow === "last"
                  anchors.left: parent.left; anchors.right: parent.right
                  anchors.leftMargin: Style.space(8); anchors.rightMargin: Style.space(8)
                  implicitHeight: lastCol.implicitHeight + Style.space(20)
                  radius: Style.space(16)
                  color: hot ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06)
                  border.width: 1
                  border.color: sw.copied ? Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.50) : Qt.rgba(1, 1, 1, 0.12)
                  Behavior on color { ColorAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }

                  Column {
                    id: lastCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: Style.space(11)
                    spacing: Style.space(8)

                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      text: sw.last ? sw.last.text : ""
                      color: root.textPrimary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(13)
                      font.weight: Font.Normal
                      lineHeight: 1.32
                      wrapMode: Text.WordWrap
                      maximumLineCount: 3
                      elide: Text.ElideRight
                    }

                    Item {
                      width: parent.width
                      implicitHeight: Style.space(22)

                      Text {
                        anchors.left: parent.left
                        anchors.right: copyPill.left; anchors.rightMargin: Style.space(8)
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: [Model.statsLine(sw.last), sw.last ? Model.ago(sw.last.createdAt, root.nowSec) : ""]
                          .filter(function(p) { return p !== "" }).join(" · ")
                        color: root.textMuted
                        font.family: root.uiFont
                        font.pixelSize: Style.space(11)
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                      }

                      Rectangle {
                        id: copyPill
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: copyRow.implicitWidth + Style.space(14)
                        height: Style.space(22)
                        radius: height / 2
                        color: sw.copied ? Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.22) : Qt.rgba(1, 1, 1, 0.12)
                        border.width: 1
                        border.color: sw.copied ? Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.48) : Qt.rgba(1, 1, 1, 0.20)

                        Row {
                          id: copyRow
                          anchors.centerIn: parent
                          spacing: Style.space(4)
                          SfIcon { anchors.verticalCenter: parent.verticalCenter; iconSize: Style.space(11); icon: sw.copied ? "checkmark-green" : "doc-on-doc" }
                          Text {
                            anchors.verticalCenter: parent.verticalCenter
                            textFormat: Text.PlainText
                            text: sw.copied ? "Copied" : "Copy"
                            color: sw.copied ? root.appleGreen : "#FFFFFF"
                            font.family: root.uiFont
                            font.pixelSize: Style.space(10.5)
                            font.weight: Font.DemiBold
                          }
                        }
                      }
                    }
                  }

                  MouseArea {
                    id: lastMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.setRowCursor("last")
                    onClicked: sw.copyLast()
                  }
                }

                // View History Row
                Item {
                  readonly property bool hot: histMa.containsMouse || root.currentRow === "history"
                  width: dictCol.width
                  height: Style.space(42)

                  Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(6); anchors.rightMargin: Style.space(6)
                    anchors.topMargin: Style.space(2); anchors.bottomMargin: Style.space(2)
                    radius: Style.space(14)
                    color: parent.hot ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                    Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
                  }

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(14); anchors.rightMargin: Style.space(14)
                    spacing: Style.space(11)

                    Rectangle {
                      Layout.preferredWidth: Style.space(28); Layout.preferredHeight: Style.space(28)
                      radius: Style.space(14)
                      color: root.appleIndigo
                      SfIcon { anchors.centerIn: parent; iconSize: Style.space(14); icon: "clock-fill" }
                    }

                    Text {
                      Layout.fillWidth: true
                      textFormat: Text.PlainText
                      text: "View History"
                      color: root.textPrimary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(13.5)
                      font.weight: Font.Medium
                    }

                    SfIcon {
                      Layout.preferredWidth: Style.space(11); Layout.preferredHeight: Style.space(11)
                      icon: "chevron-right"
                      opacity: 0.50
                    }
                  }

                  MouseArea {
                    id: histMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.setRowCursor("history")
                    onClicked: root.activate("history")
                  }
                }
              }
            }

            // ==================== CARD 4: SETTINGS FLOATING CAPSULE ====================
            LiquidGlassTile {
              visible: root.page === ""
              width: parent.width
              height: Style.space(48)
              radius: Style.space(20)
              hovered: setMa.containsMouse || root.currentRow === "settings"

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Style.space(14); anchors.rightMargin: Style.space(14)
                spacing: Style.space(11)

                Rectangle {
                  Layout.preferredWidth: Style.space(28); Layout.preferredHeight: Style.space(28)
                  radius: Style.space(14)
                  color: root.appleSlate
                  SfIcon { anchors.centerIn: parent; iconSize: Style.space(15); icon: "gear-alt-fill" }
                }

                Text {
                  Layout.fillWidth: true
                  textFormat: Text.PlainText
                  text: "Settings"
                  color: root.textPrimary
                  font.family: root.uiFont
                  font.pixelSize: Style.space(13.5)
                  font.weight: Font.Medium
                }

                SfIcon {
                  Layout.preferredWidth: Style.space(11); Layout.preferredHeight: Style.space(11)
                  icon: "chevron-right"
                  opacity: 0.50
                }
              }

              MouseArea {
                id: setMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.setRowCursor("settings")
                onClicked: root.activate("settings")
              }
            }

            // ==================== CHOICE SUB-PAGE (Language / Tone / Mic / Processing) ====================
            LiquidGlassTile {
              visible: root.page !== ""
              width: parent.width
              implicitHeight: choiceCol.implicitHeight + Style.space(20)
              radius: Style.space(22)

              Column {
                id: choiceCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: Style.space(10)
                spacing: Style.space(6)

                // macOS Back header
                Item {
                  width: parent.width
                  height: Style.space(34)

                  Rectangle {
                    id: backBtn
                    anchors.left: parent.left; anchors.leftMargin: Style.space(4)
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(28); height: width; radius: width / 2
                    color: (backMa.containsMouse || (root.cursorActive && root.rowIndex < 0)) ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.13)
                    SfIcon { anchors.centerIn: parent; iconSize: Style.space(12); icon: "chevron-left" }
                    MouseArea {
                      id: backMa
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onEntered: { root.cursorActive = true; root.rowIndex = -1 }
                      onClicked: root.leavePage(true)
                    }
                  }

                  Text {
                    anchors.left: backBtn.right; anchors.leftMargin: Style.space(10)
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: root.titleOf(root.page)
                    color: "#FFFFFF"
                    font.family: root.uiFont
                    font.pixelSize: Style.space(14.5)
                    font.weight: Font.DemiBold
                  }
                }

                Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.10) }

                Column {
                  id: optionColumn
                  width: parent.width
                  spacing: Style.space(2)

                  Repeater {
                    model: root.pageOptions

                    Rectangle {
                      id: optRow
                      required property var modelData
                      required property int index
                      readonly property string optVal: modelData ? String(modelData.value) : ""
                      readonly property bool selected: optVal === root.valueOf(root.page)
                      readonly property bool hot: optMa.containsMouse || (root.cursorActive && root.rowIndex === index)
                      width: optionColumn.width
                      height: optTextCol.implicitHeight + Style.space(14)
                      radius: Style.space(12)
                      color: hot ? Qt.rgba(1, 1, 1, 0.14) : (selected ? Qt.rgba(10 / 255, 132 / 255, 1, 0.18) : "transparent")
                      Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }

                      RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
                        spacing: Style.space(9)

                        Item {
                          Layout.preferredWidth: Style.space(16); Layout.preferredHeight: Style.space(16)
                          SfIcon {
                            anchors.centerIn: parent
                            visible: optRow.selected
                            iconSize: Style.space(13)
                            icon: "checkmark-blue"
                          }
                        }

                        Column {
                          id: optTextCol
                          Layout.fillWidth: true
                          spacing: Style.space(1)
                          Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            text: optRow.modelData ? String(optRow.modelData.label) : ""
                            color: "#FFFFFF"
                            font.family: root.uiFont
                            font.pixelSize: Style.space(13)
                            font.weight: optRow.selected ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                          }
                          Text {
                            width: parent.width
                            visible: text !== ""
                            textFormat: Text.PlainText
                            text: optRow.modelData && optRow.modelData.caption ? String(optRow.modelData.caption) : ""
                            color: root.textMuted
                            font.family: root.uiFont
                            font.pixelSize: Style.space(11)
                            elide: Text.ElideRight
                          }
                        }
                      }

                      MouseArea {
                        id: optMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: { root.cursorActive = true; root.rowIndex = optRow.index }
                        onClicked: root.choose(optRow.optVal, true)
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
