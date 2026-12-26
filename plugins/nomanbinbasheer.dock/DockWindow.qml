import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockModel.js" as DockModel

// One screen's macOS Liquid Glass Dock.
PanelWindow {
  id: window
  visible: window.present
  Binding { target: window.contentItem; property: "LayoutMirroring.enabled"; value: Commons.I18n.rightToLeft }
  Binding { target: window.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }

  property var dock: null

  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color themeBg: Commons.Color.popups.background
  readonly property color themeFg: Commons.Color.popups.text
  readonly property bool isDark: (themeBg.r * 0.299 + themeBg.g * 0.587 + themeBg.b * 0.114) < 0.5
  readonly property color glassShelfFill: isDark
    ? Qt.rgba(themeBg.r, themeBg.g, themeBg.b, 0.44)
    : Qt.rgba(0.97, 0.98, 1.0, 0.52)
  readonly property color glassOuterBorder: isDark
    ? Qt.rgba(0, 0, 0, 0.36)
    : Qt.rgba(0, 0, 0, 0.14)
  readonly property color glassInnerRim: isDark
    ? Qt.rgba(1, 1, 1, 0.24)
    : Qt.rgba(1, 1, 1, 0.72)
  readonly property color glassPopupFill: isDark
    ? Qt.rgba(themeBg.r, themeBg.g, themeBg.b, 0.88)
    : Qt.rgba(0.97, 0.98, 1.0, 0.92)
  readonly property color glassPopupBorder: isDark
    ? Qt.rgba(1, 1, 1, 0.18)
    : Qt.rgba(0, 0, 0, 0.12)
  readonly property color appleBlue: "#0A84FF"

  readonly property string position: dock ? dock.position : "bottom"
  readonly property bool vertical: dock ? dock.vertical : false
  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property var workspace: monitor ? monitor.activeWorkspace : null
  readonly property int workspaceId: workspace ? workspace.id : -1
  readonly property int fullscreenMode: currentFullscreenMode()

  function currentFullscreenMode() {
    var mode = 0
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i]
      if (!toplevel.workspace || toplevel.workspace.id !== workspaceId) continue
      var ipc = toplevel.lastIpcObject
      mode = Math.max(mode, ipc && ipc.fullscreen ? ipc.fullscreen : 0)
    }
    return mode
  }

  function covered() {
    return currentFullscreenMode() >= 2
  }
  readonly property bool floating: !!dock && dock.isFloating(workspaceId)
  readonly property bool occupied: {
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      if (toplevels[i].workspace && toplevels[i].workspace.id === workspaceId) return true
    }
    return false
  }
  readonly property bool glassy: !!dock && (dock.background === "glassy" || (dock.background === "auto" && occupied))
  readonly property bool present: !!dock && dock.visibility !== "off" && (floating || !!workspace)
  readonly property bool shown: present && fullscreenMode < 2
  readonly property bool autohide: !!dock && (dock.visibility === "hidden" || fullscreenMode === 1 || (dock.visibility === "first-app" && occupied))
  property bool revealed: false
  readonly property bool menuOpen: menuItem !== null || settingsMenu
  property bool holdBounce: false
  readonly property bool tucked: autohide && !(revealed || menuOpen || dragging || movingDock || holdOpen || holdBounce || insertIndex >= 0)
  readonly property bool contentShown: shown && !tucked

  // Lush macOS Dock geometry
  readonly property int gap: Style.space(8)
  readonly property int iconSize: Math.round(44 * Style.fontScale)
  readonly property int iconInset: Style.space(8)
  readonly property int slotSize: iconSize + iconInset * 2
  readonly property int leftInset: position === "left" ? gap : 0
  readonly property int topInset: position === "top" ? gap : 0
  readonly property real pulseOpacity: 0.7
  readonly property int popupRoom: Math.max(Style.space(180), Style.spacing.popupRowHeight * 5 + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap * 2)
  readonly property int submenuRoom: Math.max(Style.space(150), Math.ceil(submenu.widestOf(false))) + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap
  readonly property int popOrigin: position === "top" ? Item.Top
    : position === "left" ? Item.Left
    : position === "right" ? Item.Right
    : Item.Bottom

  // macOS Magnification Wave state
  property bool pointerOverBody: bodyHover.hovered && !window.hoverStale && !window.dragging && !window.movingDock && !window.menuOpen
  property real pointerAlong: 0
  property string hoveredLabel: ""
  property real hoveredCenterX: 0
  property real hoveredCenterY: 0
  property bool tooltipActive: false

  function magnificationFor(slotCenterAlong) {
    if (!window.pointerOverBody || Style.reduceMotion) return 1.0
    var dist = Math.abs(slotCenterAlong - window.pointerAlong)
    var radius = window.slotSize * 2.15
    if (dist >= radius) return 1.0
    var wave = 0.5 * (1.0 + Math.cos(Math.PI * dist / radius))
    return 1.0 + 0.34 * wave
  }

  function spreadFor(slotCenterAlong) {
    if (!window.pointerOverBody || Style.reduceMotion) return 0
    var diff = slotCenterAlong - window.pointerAlong
    var dist = Math.abs(diff)
    var radius = window.slotSize * 2.2
    if (dist < 2 || dist >= radius) return 0
    var wave = Math.sin(Math.PI * dist / radius)
    return (diff > 0 ? 1 : -1) * Style.space(9) * wave
  }

  function showSlotTooltip(slotItem, text) {
    if (!slotItem || !text || window.dragging || window.movingDock || window.menuOpen) {
      window.tooltipActive = false
      return
    }
    var pt = slotItem.mapToItem(window.contentItem, slotItem.width / 2, slotItem.height / 2)
    window.hoveredLabel = text
    window.hoveredCenterX = pt.x
    window.hoveredCenterY = pt.y
    window.tooltipActive = true
  }

  function hideSlotTooltip(text) {
    if (!text || window.hoveredLabel === text) window.tooltipActive = false
  }

  property int dragIndex: -1
  property int dropIndex: -1
  property real dragOffset: 0
  readonly property bool dragging: dragIndex >= 0
  property bool animateShifts: true
  property bool hoverStale: false
  property point dropPoint
  property int insertIndex: -1
  property bool movingDock: false
  property bool holdOpen: false

  function holdOpenBriefly() {
    window.holdOpen = true
    holdTimer.restart()
  }

  function holdForBounce() {
    window.holdBounce = true
    bounceHoldTimer.restart()
  }

  Timer {
    id: bounceHoldTimer
    interval: Style.duration(520)
    onTriggered: {
      window.holdBounce = false
      if (window.autohide) hideTimer.restart()
    }
  }

  Timer {
    id: slotAnchorSyncTimer
    interval: 350
    repeat: false
    onTriggered: window.writeSlotAnchors()
  }

  function writeSlotAnchors() {
    if (!window.dock || !window.screen || !body || body.width <= 0) return
    var mon = window.monitor
    var monX = (mon && mon.lastIpcObject && mon.lastIpcObject.x !== undefined) ? mon.lastIpcObject.x : 0
    var monY = (mon && mon.lastIpcObject && mon.lastIpcObject.y !== undefined) ? mon.lastIpcObject.y : 0
    var at = window.origin()
    // Always compute resting (untucked) Dock icon positions so minimize targets stay accurate while auto-hidden.
    var restBodyX = window.position === "left" ? 0
      : window.position === "right" ? window.width - body.width
      : Math.round((window.width - body.width) / 2)
    var restBodyY = window.position === "top" ? 0
      : window.position === "bottom" ? window.height - body.height
      : Math.round((window.height - body.height) / 2)
    var map = {}
    map["_default"] = {
      x: Math.round(monX + at.x + restBodyX + body.width / 2),
      y: Math.round(monY + at.y + restBodyY + body.height / 2)
    }
    for (var i = 0; i < appRepeater.count; i++) {
      var item = appRepeater.itemAt(i)
      if (!item || !item.key) continue
      var pt = item.mapToItem(body, item.width / 2, item.height / 2)
      map[String(item.key)] = {
        x: Math.round(monX + at.x + restBodyX + pt.x),
        y: Math.round(monY + at.y + restBodyY + pt.y)
      }
    }
    Util.execArgv([
      "python3", "-c",
      "import os,sys; p=f'/tmp/omarchy-dock-slots-{os.getuid()}.json'; t=f'{p}.{os.getpid()}.tmp'; open(t,'w').write(sys.argv[1]); os.replace(t,p)",
      JSON.stringify(map)
    ])
  }

  property bool moveRequested: false

  function moveTo(edge) {
    window.moveRequested = true
    window.holdOpenBriefly()
    Util.execDetached("omarchy-dock position " + edge)
  }

  onWidthChanged: slotAnchorSyncTimer.restart()
  onHeightChanged: slotAnchorSyncTimer.restart()
  onContentShownChanged: slotAnchorSyncTimer.restart()
  onPositionChanged: {
    slotAnchorSyncTimer.restart()
    if (!window.moveRequested) return
    window.moveRequested = false
    window.holdOpenBriefly()
  }

  Timer {
    id: holdTimer
    interval: 1000
    onTriggered: {
      window.holdOpen = false
      if (window.autohide) hideTimer.restart()
    }
  }

  function trackMove(point) {
    if (!window.dock) return
    window.dock.moveScreen = window.screen
    window.dock.moveLength = window.vertical ? body.height : body.width
    window.dock.moveThickness = window.slotSize
    window.dock.moveEdge = DockModel.nearestEdge(point.x, point.y, window.screen.width, window.screen.height, window.barEdge)
  }

  function endMove() {
    window.movingDock = false
    if (!window.dock) return
    window.dock.moveEdge = ""
    window.dock.moveScreen = null
  }
  readonly property string barEdge: dock && dock.shell && dock.shell.bar && !dock.shell.bar.barHidden ? String(dock.shell.bar.position || "top") : ""

  function origin() {
    var reserved = monitor && monitor.lastIpcObject && monitor.lastIpcObject.reserved ? monitor.lastIpcObject.reserved : [0, 0, 0, 0]
    var left = reserved[0] || 0, top = reserved[1] || 0, right = reserved[2] || 0, bottom = reserved[3] || 0
    var x = window.position === "right" ? screen.width - right - window.width : left
    var y = window.position === "bottom" ? screen.height - bottom - window.height : top
    return Qt.point(x, y)
  }

  function moveExternalDrag(screenX, screenY) {
    var at = window.origin()
    var point = Qt.point(screenX - at.x - body.x, screenY - at.y - body.y)
    var reach = window.slotSize
    var along = window.vertical ? point.y : point.x
    var across = window.vertical ? point.x : point.y
    var length = window.vertical ? body.height : body.width
    var depth = window.vertical ? body.width : body.height
    var near = along >= -window.slotSize && along <= length + window.slotSize && across >= -reach && across <= depth + reach
    if (window.shown && window.autohide && near) window.revealed = true
    window.insertIndex = window.shown && near ? window.slotIndexAt(point) : -1
  }

  function dropExternalDrag(screenX, screenY, key) {
    window.moveExternalDrag(screenX, screenY)
    window.settleShifts()
    if (window.insertIndex >= 0 && key && window.dock) window.dock.pinAt(key, window.insertIndex)
    window.endExternalDrag()
  }

  function endExternalDrag() {
    window.insertIndex = -1
    if (window.autohide) hideTimer.restart()
  }

  function slotIndexAt(point) {
    var along = window.vertical ? point.y : point.x
    var first = window.slotSize + Style.space(12)
    var count = window.dock ? window.dock.itemModel.count : 0
    return Math.max(0, Math.min(count, Math.round((along - first) / window.slotSize)))
  }
  property var menuItem: null
  property Item menuSlot: null
  property bool settingsMenu: false
  property string openSubmenu: ""
  readonly property bool submenuBefore: submenu.x < menu.x

  onWorkspaceIdChanged: if (dock) dock.readMode(workspaceId)
  onShownChanged: {
    if (shown) return
    closeMenu()
    endMove()
    window.tooltipActive = false
    window.revealed = false
  }
  Component.onCompleted: {
    if (dock) dock.readMode(workspaceId)
    slotAnchorSyncTimer.restart()
  }

  function openMenu(item, slot) {
    window.tooltipActive = false
    window.settingsMenu = false
    window.menuItem = item
    window.menuSlot = slot
  }

  function openSettingsMenu(slot) {
    window.tooltipActive = false
    window.menuItem = null
    window.openSubmenu = ""
    window.settingsMenu = true
    window.menuSlot = slot
  }

  function setLayout(mode) {
    var command = "omarchy-hyprland-workspace-layout-toggle " + mode
      + " && if [[ $(omarchy-hyprland-workspace-layout-default) != \"" + mode + "\" ]]; then omarchy-hyprland-workspace-layout-default " + mode + "; fi"
    if (window.monitor && !window.monitor.focused)
      command = "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + window.monitor.name + "\" })") + " >/dev/null && { " + command + "; }"
    Util.execDetached(command)
  }

  function settleShifts() {
    window.animateShifts = false
    Qt.callLater(function() { window.animateShifts = true })
  }

  function endDrag() {
    window.settleShifts()
    window.hoverStale = true
    window.dragIndex = -1
    window.dropIndex = -1
    window.dragOffset = 0
  }

  function closeMenu() {
    window.menuItem = null
    window.settingsMenu = false
    window.openSubmenu = ""
    window.menuSlot = null
    if (window.autohide) hideTimer.restart()
  }

  function popupX(slot, popup) {
    if (!slot) return 0
    var center = slot.mapToItem(window.contentItem, slot.width / 2, 0).x
    if (window.position === "left") return body.x + body.width + window.gap
    if (window.position === "right") return body.x - window.gap - popup.width
    return Math.max(window.gap, Math.min(window.width - popup.width - window.gap, center - popup.width / 2))
  }

  function submenuX(popup) {
    var after = menu.x + menu.width - 1
    var before = menu.x - popup.width + 1
    if (window.position === "left") return after
    if (window.position === "right") return before
    if (Commons.I18n.rightToLeft) return before >= window.gap ? before : after
    return after + popup.width <= window.width - window.gap ? after : before
  }

  function submenuY(row, popup) {
    if (!row) return 0
    var top = menu.y + menuColumn.y + row.y - Style.space(5)
    var low = window.position === "top" ? body.y + body.height + window.gap : window.gap
    var high = window.position === "bottom" ? body.y - window.gap - popup.height : window.height - popup.height - window.gap
    return Math.max(low, Math.min(high, top))
  }

  function popupY(slot, popup) {
    if (!slot) return 0
    var center = slot.mapToItem(window.contentItem, 0, slot.height / 2).y
    if (window.position === "top") return body.y + body.height + window.gap
    if (window.position === "bottom") return body.y - window.gap - popup.height - Style.space(6)
    return Math.max(window.gap, Math.min(window.height - popup.height - window.gap, center - popup.height / 2))
  }

  color: "transparent"
  WlrLayershell.namespace: "omarchy-dock"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: 0

  anchors {
    top: window.position !== "bottom"
    bottom: window.position !== "top"
    left: window.position !== "right"
    right: window.position !== "left"
  }

  implicitWidth: window.vertical ? window.gap + window.slotSize + window.popupRoom + window.submenuRoom : 0
  implicitHeight: window.vertical ? 0 : window.gap + window.slotSize + window.popupRoom

  mask: Region {
    item: window.contentShown ? body : null

    Region { item: window.shown && window.autohide ? edgeTrigger : null }
    Region { item: menu.visible ? menu : null }
    Region { item: submenu.visible ? submenu : null }
  }

  onAutohideChanged: window.revealed = false

  Timer {
    id: hideTimer
    interval: 240
    onTriggered: {
      if (!bodyHover.hovered && !edgeHover.hovered && !window.menuOpen && !window.dragging && !window.movingDock && !window.holdOpen) {
        window.tooltipActive = false
        window.revealed = false
      }
    }
  }

  Item {
    id: edgeTrigger

    readonly property int margin: Math.round((window.slotSize + window.gap) / 2)
    readonly property int depth: window.tucked ? (window.gap + Style.spacing.xxs) * 2 : window.gap + window.slotSize + margin
    readonly property int length: (window.vertical ? body.height : body.width) + margin * 2

    x: window.position === "left" ? 0 : window.position === "right" ? window.width - depth : body.x - margin
    y: window.position === "top" ? 0 : window.position === "bottom" ? window.height - depth : body.y - margin
    width: window.vertical ? depth : length
    height: window.vertical ? length : depth

    HoverHandler {
      id: edgeHover
      onHoveredChanged: {
        if (hovered) window.revealed = true
        else hideTimer.restart()
      }
    }
  }

  HyprlandFocusGrab {
    active: window.menuOpen
    windows: [window]
    onCleared: window.closeMenu()
  }

  // macOS 26 Tahoe / 27 Liquid Glass Dock Capsule
  Rectangle {
    readonly property int inset: Style.space(2)
    readonly property int past: Style.space(10)

    id: shelf

    property bool on: false
    readonly property bool leaving: window.tucked && body.tuck < body.tuckTarget

    function place() {
      if (!(window.glassy && leaving)) on = window.glassy
    }

    onLeavingChanged: place()
    Component.onCompleted: place()

    Connections {
      target: window
      function onGlassyChanged() { Qt.callLater(shelf.place) }
    }

    visible: on && window.present && body.tuck < window.slotSize + window.gap
    opacity: body.opacity
    color: window.glassShelfFill
    border.width: 1
    border.color: window.glassOuterBorder
    radius: window.vertical ? Math.round(width * 0.34) : Math.round(height * 0.34)

    x: window.vertical ? body.x + window.leftInset + inset : body.x - past
    y: window.vertical ? body.y - past : body.y + window.topInset + inset
    width: window.vertical ? window.slotSize - inset * 2 : body.width + past * 2
    height: window.vertical ? body.height + past * 2 : window.slotSize - inset * 2

    // Liquid Glass vertical specular refraction sheen
    Rectangle {
      anchors.fill: parent
      anchors.margins: 1
      radius: Math.max(2, parent.radius - 1)
      border.width: 1
      border.color: window.glassInnerRim
      gradient: Gradient {
        GradientStop { position: 0.0; color: window.isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.45) }
        GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.03) }
        GradientStop { position: 0.80; color: Qt.rgba(1, 1, 1, 0.01) }
        GradientStop { position: 1.0; color: window.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.22) }
      }
    }
  }

  // Floating macOS Liquid Glass Tooltip Pill above hovered dock icon
  Rectangle {
    id: dockTooltip
    visible: window.contentShown && !window.menuOpen && !window.dragging && !window.movingDock && opacity > 0
    opacity: window.tooltipActive && window.hoveredLabel !== "" ? 1 : 0
    z: 20

    width: Math.ceil(tooltipText.implicitWidth) + Style.space(22)
    height: Style.space(26)
    radius: height / 2
    color: window.glassPopupFill
    border.width: 1
    border.color: window.glassPopupBorder

    x: window.position === "left"
      ? body.x + body.width + Style.space(18)
      : window.position === "right"
        ? body.x - width - Style.space(18)
        : Math.max(window.gap, Math.min(window.width - width - window.gap, Math.round(window.hoveredCenterX - width / 2)))
    y: window.position === "top"
      ? body.y + body.height + Style.space(18)
      : window.position === "bottom"
        ? body.y - height - Style.space(20)
        : Math.max(window.gap, Math.min(window.height - height - window.gap, Math.round(window.hoveredCenterY - height / 2)))

    Behavior on opacity { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }
    Behavior on x { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }
    Behavior on y { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }

    Text {
      id: tooltipText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: window.hoveredLabel
      color: window.themeFg
      font.family: window.uiFont
      font.pixelSize: Style.space(12)
      font.weight: Font.Medium
      renderType: Text.NativeRendering
    }
  }

  Item {
    id: body

    opacity: window.movingDock ? 0.45 : 1
    Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true

    width: slots.implicitWidth
    height: slots.implicitHeight
    readonly property real tuckTarget: window.tucked ? window.slotSize + window.gap + Style.space(12) : 0
    property real tuck: 0
    property int tuckWorkspace: -1

    function placeTuck() {
      if (window.covered()) return
      tuckMotion.stop()
      if (window.present && tuckWorkspace === window.workspaceId) {
        tuckMotion.to = tuckTarget
        tuckMotion.start()
      } else {
        tuck = tuckTarget
      }
    }

    function catchUpTuck() {
      if (window.covered()) return
      tuckMotion.stop()
      tuck = tuckTarget
    }

    function settleWorkspace() {
      tuckWorkspace = window.workspaceId
    }

    onTuckTargetChanged: placeTuck()
    Component.onCompleted: {
      settleWorkspace()
      tuck = tuckTarget
    }

    Connections {
      target: window
      function onWorkspaceIdChanged() { Qt.callLater(body.settleWorkspace) }
      function onShownChanged() { body.catchUpTuck() }
    }

    NumberAnimation {
      id: tuckMotion
      target: body
      property: "tuck"
      duration: Style.duration(tuckMotion.to > 0 ? 210 : 250)
      easing.type: Easing.BezierSpline
      easing.bezierCurve: [0.22, 1.0, 0.36, 1.0, 1.0, 1.0]
    }

    x: window.position === "left" ? -tuck
      : window.position === "right" ? window.width - width + tuck
      : Math.round((window.width - width) / 2)
    y: window.position === "top" ? -tuck
      : window.position === "bottom" ? window.height - height + tuck
      : Math.round((window.height - height) / 2)

    HoverHandler {
      id: bodyHover
      onHoveredChanged: {
        if (!hovered) {
          window.tooltipActive = false
          if (window.autohide) hideTimer.restart()
        }
      }
      onPointChanged: {
        var at = point.position
        window.pointerAlong = window.vertical ? at.y : at.x
        if (!window.hoverStale || window.dragging) return
        if (Math.hypot(at.x - window.dropPoint.x, at.y - window.dropPoint.y) > Style.space(4)) window.hoverStale = false
      }
    }

    Grid {
      id: slots
      anchors.centerIn: parent
      columns: window.vertical ? 1 : appRepeater.count + 2

      AppsSlot {}

      // Authentic macOS frosted vertical divider between Apps launcher and pinned apps
      Item {
        width: window.vertical ? window.slotSize + window.gap : Style.space(12)
        height: window.vertical ? Style.space(12) : window.slotSize + window.gap

        Rectangle {
          anchors.centerIn: parent
          anchors.verticalCenterOffset: window.vertical ? 0 : (window.position === "bottom" ? -window.gap / 2 : window.gap / 2)
          anchors.horizontalCenterOffset: window.vertical ? (window.position === "right" ? -window.gap / 2 : window.gap / 2) : 0
          width: window.vertical ? Math.round(window.iconSize * 0.72) : 1
          height: window.vertical ? 1 : Math.round(window.iconSize * 0.72)
          color: window.isDark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(0, 0, 0, 0.18)
        }
      }

      Repeater {
        id: appRepeater
        model: window.dock ? window.dock.itemModel : null
        onCountChanged: slotAnchorSyncTimer.restart()

        delegate: AppSlot {}
      }
    }
  }

  component Slot: Item {
    id: slot

    property bool hovered: mouse.containsMouse && !window.hoverStale && !window.dragging
    property bool pressed: mouse.pressed
    property alias mouse: mouse
    readonly property real centerAlong: window.vertical ? (y + height / 2) : (x + width / 2)
    readonly property real mag: window.magnificationFor(centerAlong)
    readonly property real spread: window.spreadFor(centerAlong)

    width: window.slotSize + (window.vertical ? window.gap : 0)
    height: window.slotSize + (window.vertical ? 0 : window.gap)

    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    }
  }

  component AppsSlot: Slot {
    id: appsSlot

    property real displayedShift: window.insertIndex >= 0 ? -window.slotSize / 2 : 0
    property point pressPoint
    property bool dragged: false

    mouse.cursorShape: window.movingDock ? Qt.ClosedHandCursor : Qt.PointingHandCursor

    onHoveredChanged: {
      if (hovered) window.showSlotTooltip(appsSlot, Commons.I18n.t("dock.apps") || "Apps")
      else window.hideSlotTooltip(Commons.I18n.t("dock.apps") || "Apps")
    }

    function screenPoint(event) {
      var at = window.origin()
      var point = appsSlot.mapToItem(window.contentItem, event.x, event.y)
      return Qt.point(at.x + point.x, at.y + point.y)
    }

    mouse.onPressed: function(event) {
      if (!window.movingDock) appsSlot.dragged = false
      if (event.button === Qt.LeftButton) appsSlot.pressPoint = Qt.point(event.x, event.y)
    }

    mouse.onPositionChanged: function(event) {
      if (!(appsSlot.mouse.pressedButtons & Qt.LeftButton)) return
      if (!window.movingDock) {
        if (Math.hypot(event.x - appsSlot.pressPoint.x, event.y - appsSlot.pressPoint.y) < Style.space(6)) return
        window.closeMenu()
        appsSlot.dragged = true
        window.movingDock = true
      }
      window.trackMove(appsSlot.screenPoint(event))
    }

    mouse.onReleased: function(event) {
      if (!window.movingDock || event.button !== Qt.LeftButton) return
      window.trackMove(appsSlot.screenPoint(event))
      var edge = window.dock ? window.dock.moveEdge : ""
      window.endMove()
      if (edge && edge !== window.position) window.moveTo(edge)
      else if (window.autohide) hideTimer.restart()
    }

    mouse.onCanceled: {
      window.endMove()
      if (window.autohide) hideTimer.restart()
    }

    Behavior on displayedShift {
      enabled: window.animateShifts
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    transform: Translate {
      x: window.vertical ? 0 : appsSlot.displayedShift
      y: window.vertical ? appsSlot.displayedShift : 0
    }

    mouse.onClicked: function(event) {
      if (appsSlot.dragged) {
        appsSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openSettingsMenu(appsSlot)
        return
      }
      window.closeMenu()
      window.tooltipActive = false
      if (window.dock) window.dock.openApps()
    }

    // Authentic macOS Tahoe Liquid Glass Apps / Launchpad Squircle Icon
    Rectangle {
      id: appsIconCard
      readonly property real iconScale: appsSlot.mag
      readonly property real lift: (iconScale - 1.0) * Style.space(18)

      x: window.leftInset + window.iconInset + (window.position === "left" ? lift : window.position === "right" ? -lift : 0)
      y: window.topInset + window.iconInset + (window.position === "bottom" ? -lift : window.position === "top" ? lift : 0)
      width: window.iconSize
      height: window.iconSize
      radius: Math.round(window.iconSize * 0.24)
      scale: iconScale
      transformOrigin: window.popOrigin
      layer.enabled: true
      layer.effect: MultiEffect {
        brightness: appsSlot.pressed ? -0.32 : 0.0
        Behavior on brightness { NumberAnimation { duration: Style.duration(appsSlot.pressed ? 55 : 110); easing.type: Easing.OutCubic } }
      }

      border.width: 1
      border.color: window.isDark ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(0, 0, 0, 0.14)
      gradient: Gradient {
        GradientStop { position: 0.0; color: window.isDark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.85) }
        GradientStop { position: 1.0; color: window.isDark ? Qt.rgba(0.55, 0.62, 0.82, 0.18) : Qt.rgba(0.86, 0.88, 0.94, 0.85) }
      }

      Behavior on scale { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }
      Behavior on x { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }
      Behavior on y { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }

      Grid {
        readonly property real tile: Math.round(window.iconSize * 0.195)
        readonly property var palette: [
          "#FF5E57", "#FF9F0A", "#FFD60A",
          "#30D158", "#64D2FF", "#0A84FF",
          "#BF5AF2", "#FF375F", "#5E5CE6"
        ]

        anchors.centerIn: parent
        columns: 3
        spacing: Math.max(2, Math.round(window.iconSize * 0.075))

        Repeater {
          model: 9
          delegate: Rectangle {
            required property int index
            width: parent.tile
            height: parent.tile
            radius: Math.max(2, Math.round(parent.tile * 0.30))
            color: parent.palette[index]
          }
        }
      }
    }
  }

  component AppSlot: Slot {
    id: appSlot

    required property int index
    required property string key
    readonly property var modelData: window.dock ? window.dock.itemFor(key) : null
    readonly property bool isRunning: !!modelData && modelData.windows && modelData.windows.length > 0
    readonly property string appLabel: {
      if (!modelData) return ""
      if (window.dock && window.dock.appLibrary) {
        var e = window.dock.entryFor(modelData)
        if (e) return window.dock.appLibrary.entryName(e)
      }
      return String(modelData.name || modelData.key || "")
    }
    readonly property bool launching: !!window.dock && window.dock.isLaunching(key)
    readonly property bool lifted: window.dragIndex === index
    property point pressPoint
    property bool dragged: false
    property real bounceOffset: 0

    function screenCenterPoint() {
      var mon = window.monitor
      var monX = (mon && mon.lastIpcObject && mon.lastIpcObject.x !== undefined) ? mon.lastIpcObject.x : 0
      var monY = (mon && mon.lastIpcObject && mon.lastIpcObject.y !== undefined) ? mon.lastIpcObject.y : 0
      var at = window.origin()
      var pt = appSlot.mapToItem(window.contentItem, appSlot.width / 2, appSlot.height / 2)
      return Qt.point(monX + at.x + pt.x, monY + at.y + pt.y)
    }

    function triggerLaunchBounce() {
      if (Style.reduceMotion) return
      restoreHopAnim.stop()
      settleBounceAnim.stop()
      bounceLoopPause.stop()
      window.holdForBounce()
      if (!launchBounceAnim.running) {
        launchBounceAnim.restart()
      }
    }

    function triggerRestoreHop() {
      if (Style.reduceMotion) return
      if (launchBounceAnim.running) return
      window.holdForBounce()
      restoreHopAnim.restart()
    }

    Connections {
      target: window.dock
      ignoreUnknownSignals: true
      function onLaunchBounceRequested(bouncedKey) {
        if (bouncedKey === appSlot.key) appSlot.triggerLaunchBounce()
      }
      function onRestoreHopRequested(hoppedKey) {
        if (hoppedKey === appSlot.key) appSlot.triggerRestoreHop()
      }
    }

    onHoveredChanged: {
      if (hovered) window.showSlotTooltip(appSlot, appSlot.appLabel)
      else window.hideSlotTooltip(appSlot.appLabel)
    }

    readonly property real shift: window.insertIndex >= 0 ? (index >= window.insertIndex ? 1 : -1) * window.slotSize / 2
      : !window.dragging ? 0
      : lifted ? window.dragOffset
      : (window.dragIndex < index && index <= window.dropIndex) ? -window.slotSize
      : (window.dropIndex <= index && index < window.dragIndex) ? window.slotSize
      : 0
    property real displayedShift: shift

    Behavior on displayedShift {
      enabled: window.animateShifts && ((window.dragging && !appSlot.lifted) || window.insertIndex >= 0)
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    z: lifted ? 3 : (hovered ? 2 : 0)

    function bodyPoint(event) {
      return appSlot.mapToItem(body, event.x, event.y)
    }

    mouse.onPressed: function(event) {
      appSlot.dragged = false
      if (event.button === Qt.LeftButton) appSlot.pressPoint = appSlot.bodyPoint(event)
    }

    mouse.onPositionChanged: function(event) {
      if (!(appSlot.mouse.pressedButtons & Qt.LeftButton)) return
      var point = appSlot.bodyPoint(event)
      var delta = window.vertical ? point.y - appSlot.pressPoint.y : point.x - appSlot.pressPoint.x
      if (Math.hypot(point.x - appSlot.pressPoint.x, point.y - appSlot.pressPoint.y) > Style.space(4)) appSlot.dragged = true
      if (!window.dragging) {
        if (Math.abs(delta) < Style.space(6)) return
        window.closeMenu()
        window.tooltipActive = false
        window.dropIndex = appSlot.index
        window.dragIndex = appSlot.index
      }
      if (!appSlot.lifted) return
      window.dragOffset = delta
      window.dropIndex = DockModel.dropIndex(appSlot.index, delta, window.slotSize, appRepeater.count)
    }

    mouse.onReleased: function(event) {
      if (!appSlot.lifted) return
      window.dropPoint = appSlot.mapToItem(body, event.x, event.y)
      var from = window.dragIndex
      var to = window.dropIndex
      appSlot.dragged = true
      window.endDrag()
      window.dock.moveItem(from, to)
    }

    mouse.onCanceled: if (appSlot.lifted) window.endDrag()

    mouse.onClicked: function(event) {
      if (appSlot.dragged) {
        appSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openMenu(appSlot.modelData, appSlot)
        return
      }
      window.closeMenu()
      window.tooltipActive = false
      var center = appSlot.screenCenterPoint()
      if (event.button === Qt.MiddleButton) window.dock.launch(appSlot.modelData)
      else window.dock.activate(appSlot.modelData, center.x, center.y)
    }

    AppIcon {
      readonly property real iconScale: appSlot.lifted ? 1.24 : appSlot.mag
      readonly property real magLift: (iconScale - 1.0) * Style.space(18)
      property real smoothMagLift: magLift
      Behavior on smoothMagLift { NumberAnimation { duration: Style.duration(115); easing.type: Easing.OutCubic } }
      property real smoothSpread: appSlot.spread
      Behavior on smoothSpread { NumberAnimation { duration: Style.duration(115); easing.type: Easing.OutCubic } }
      readonly property real lift: smoothMagLift + appSlot.bounceOffset

      x: window.leftInset + window.iconInset + (window.position === "left" ? lift : window.position === "right" ? -lift : smoothSpread)
      y: window.topInset + window.iconInset + (window.position === "bottom" ? -lift : window.position === "top" ? lift : smoothSpread)
      width: window.iconSize
      height: window.iconSize
      source: window.dock && appSlot.modelData ? window.dock.iconFor(appSlot.modelData) : ""
      transform: Translate {
        x: window.vertical ? 0 : appSlot.displayedShift
        y: window.vertical ? appSlot.displayedShift : 0
      }
      scale: iconScale
      transformOrigin: window.popOrigin
      layer.enabled: true
      layer.effect: MultiEffect {
        brightness: appSlot.pressed ? -0.32 : 0.0
        Behavior on brightness { NumberAnimation { duration: Style.duration(appSlot.pressed ? 55 : 110); easing.type: Easing.OutCubic } }
      }

      Behavior on scale { NumberAnimation { duration: Style.duration(115); easing.type: Easing.OutCubic } }
    }

    // Authentic macOS running indicator dot beneath running apps (smooth bloom/fade)
    Rectangle {
      readonly property bool shownDot: appSlot.isRunning && !appSlot.lifted
      visible: opacity > 0.01
      opacity: shownDot ? 1.0 : 0.0
      scale: shownDot ? 1.0 : 0.35
      width: Style.space(4.5)
      height: Style.space(4.5)
      radius: width / 2
      color: window.isDark ? Qt.rgba(1, 1, 1, 0.88) : Qt.rgba(0, 0, 0, 0.65)
      x: window.position === "left"
        ? window.leftInset + Style.space(2)
        : window.position === "right"
          ? parent.width - window.gap - width - Style.space(2)
          : Math.round((parent.width - width) / 2) + appSlot.displayedShift
      y: window.position === "top"
        ? window.topInset + Style.space(2)
        : window.position === "bottom"
          ? parent.height - window.gap - height - Style.space(2.5)
          : Math.round((parent.height - height) / 2) + appSlot.displayedShift

      Behavior on opacity { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutBack; easing.overshoot: 1.35 } }
    }

    // Authentic macOS parabolic gravity launch bounce (always finishes cleanly, never snaps mid-air)
    SequentialAnimation {
      id: launchBounceAnim
      NumberAnimation {
        target: appSlot; property: "bounceOffset"
        from: 0; to: Style.space(26)
        duration: Style.duration(205)
        easing.type: Easing.OutQuad
      }
      PauseAnimation { duration: Style.duration(18) }
      NumberAnimation {
        target: appSlot; property: "bounceOffset"
        from: Style.space(26); to: 0
        duration: Style.duration(205)
        easing.type: Easing.InQuad
      }
      onFinished: {
        if (appSlot.launching && !Style.reduceMotion) {
          bounceLoopPause.restart()
        } else if (!Style.reduceMotion) {
          settleBounceAnim.restart()
        } else {
          appSlot.bounceOffset = 0
        }
      }
    }

    // Gentle macOS damped landing rebound right as the app opens
    SequentialAnimation {
      id: settleBounceAnim
      NumberAnimation {
        target: appSlot; property: "bounceOffset"
        from: 0; to: Style.space(7)
        duration: Style.duration(95)
        easing.type: Easing.OutQuad
      }
      NumberAnimation {
        target: appSlot; property: "bounceOffset"
        from: Style.space(7); to: 0
        duration: Style.duration(95)
        easing.type: Easing.InQuad
      }
    }

    Timer {
      id: bounceLoopPause
      interval: Style.duration(95)
      repeat: false
      onTriggered: {
        if (appSlot.launching && !Style.reduceMotion) launchBounceAnim.restart()
      }
    }

    // Snappy single tactile hop when restoring a minimized window from the Dock
    SequentialAnimation {
      id: restoreHopAnim
      NumberAnimation {
        target: appSlot; property: "bounceOffset"
        from: 0; to: Style.space(11)
        duration: Style.duration(110)
        easing.type: Easing.OutQuad
      }
      NumberAnimation {
        target: appSlot; property: "bounceOffset"
        from: Style.space(11); to: 0
        duration: Style.duration(110)
        easing.type: Easing.InQuad
      }
    }
  }

  component AppIcon: Item {
    id: appIcon

    property url source

    function reveal() {
      if (current.status !== Image.Loading && previous.source.toString() !== "") fadeIn.restart()
    }

    onSourceChanged: {
      fadeIn.stop()
      if (current.status === Image.Ready) previous.source = current.source
      current.opacity = previous.source.toString() !== "" ? 0 : 1
      current.source = appIcon.source
      appIcon.reveal()
    }
    Component.onCompleted: current.source = appIcon.source

    Image {
      id: previous
      anchors.fill: parent
      sourceSize: current.sourceSize
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      smooth: true
      mipmap: true
    }

    Image {
      id: current
      anchors.fill: parent
      sourceSize: Qt.size(window.iconSize * 2, window.iconSize * 2)
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      smooth: true
      mipmap: true
      onStatusChanged: appIcon.reveal()
    }

    NumberAnimation {
      id: fadeIn
      target: current
      property: "opacity"
      to: 1
      duration: Style.duration(250)
      easing.type: Easing.OutCubic
      onFinished: previous.source = ""
    }
  }

  // Reusable macOS Liquid Glass context menu row
  component GlassMenuRow: Rectangle {
    id: grow
    property string text: ""
    property bool submenu: false
    property bool submenuBefore: false
    property bool highlighted: false
    property bool checked: false
    readonly property bool hovered: rowMa.containsMouse
    readonly property real contentWidth: labelTxt.implicitWidth + Style.space(44)
    signal triggered()

    width: parent ? parent.width : 0
    height: visible ? Style.space(27) : 0
    radius: Style.space(6)
    color: (rowMa.containsMouse || highlighted) ? window.appleBlue : "transparent"

    Text {
      visible: grow.checked
      anchors.left: parent.left
      anchors.leftMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "✓"
      color: (rowMa.containsMouse || grow.highlighted) ? "#FFFFFF" : window.themeFg
      font.family: window.uiFont
      font.pixelSize: Style.space(11.5)
      font.bold: true
    }

    Text {
      id: labelTxt
      anchors.left: parent.left
      anchors.leftMargin: grow.checked ? Style.space(24) : Style.space(10)
      anchors.right: parent.right
      anchors.rightMargin: grow.submenu ? Style.space(22) : Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: grow.text
      elide: Text.ElideRight
      color: (rowMa.containsMouse || grow.highlighted) ? "#FFFFFF" : window.themeFg
      font.family: window.uiFont
      font.pixelSize: Style.space(12.5)
    }

    Text {
      visible: grow.submenu
      anchors.right: parent.right
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: grow.submenuBefore ? "‹" : "›"
      color: (rowMa.containsMouse || grow.highlighted) ? "#FFFFFF" : window.themeFg
      opacity: (rowMa.containsMouse || grow.highlighted) ? 0.95 : 0.55
      font.family: window.uiFont
      font.pixelSize: Style.space(13)
    }

    MouseArea {
      id: rowMa
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: grow.triggered()
    }
  }

  // macOS Liquid Glass Right-Click Menu
  Rectangle {
    id: menu

    readonly property var item: window.menuItem
    readonly property bool hasEntry: !!item && !!window.dock && !!window.dock.entryFor(item)
    readonly property bool running: !!item && item.windows.length > 0

    readonly property bool menuActive: window.contentShown && (!!item || window.settingsMenu)
    visible: menuActive || opacity > 0.01
    opacity: menuActive ? 1.0 : 0.0
    scale: menuActive ? 1.0 : 0.96
    transformOrigin: window.popOrigin
    Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    width: Math.max(Style.space(156), menuColumn.implicitWidth) + Style.space(12)
    height: menuColumn.implicitHeight + Style.space(12)
    x: window.popupX(window.menuSlot, menu)
    y: window.popupY(window.menuSlot, menu)
    radius: Style.space(12)
    color: window.glassPopupFill
    border.width: 1
    border.color: window.glassPopupBorder

    Column {
      id: menuColumn
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(6)
      spacing: Style.space(1)

      GlassMenuRow {
        id: positionRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.position")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "position"
        onHoveredChanged: if (hovered) window.openSubmenu = "position"
        onTriggered: window.openSubmenu = "position"
      }

      GlassMenuRow {
        id: layoutRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.layout")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "layout"
        onHoveredChanged: if (hovered) window.openSubmenu = "layout"
        onTriggered: window.openSubmenu = "layout"
      }

      GlassMenuRow {
        id: visibilityRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.visibility")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "visibility"
        onHoveredChanged: if (hovered) window.openSubmenu = "visibility"
        onTriggered: window.openSubmenu = "visibility"
      }

      GlassMenuRow {
        id: backgroundRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.background")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "background"
        onHoveredChanged: if (hovered) window.openSubmenu = "background"
        onTriggered: window.openSubmenu = "background"
      }

      GlassMenuRow {
        visible: menu.hasEntry && menu.running
        text: Commons.I18n.t("dock.newWindow")
        onTriggered: {
          window.dock.launch(menu.item)
          window.closeMenu()
        }
      }

      GlassMenuRow {
        visible: menu.hasEntry
        text: menu.item && menu.item.pinned ? Commons.I18n.t("dock.removeFromDock") : Commons.I18n.t("dock.keepInDock")
        onTriggered: {
          window.dock.setPinned(menu.item.key, !menu.item.pinned)
          window.closeMenu()
        }
      }

      GlassMenuRow {
        visible: menu.running
        text: Commons.I18n.t("dock.quit")
        onTriggered: {
          window.dock.quit(menu.item)
          window.closeMenu()
        }
      }
    }
  }

  // macOS Liquid Glass Submenu
  Rectangle {
    id: submenu

    function widestOf(showing) {
      var w = 0
      for (var i = 0; i < submenuColumn.children.length; i++) {
        var choice = submenuColumn.children[i]
        if ((choice.visible || !showing) && choice.contentWidth > w) w = choice.contentWidth
      }
      return w
    }
    readonly property Item row: window.openSubmenu === "position" ? positionRow
      : window.openSubmenu === "layout" ? layoutRow
      : window.openSubmenu === "visibility" ? visibilityRow
      : window.openSubmenu === "background" ? backgroundRow
      : null

    visible: menu.visible && window.settingsMenu && !!row
    width: Math.max(Style.space(146), Math.ceil(widestOf(true))) + Style.space(12)
    height: submenuColumn.implicitHeight + Style.space(12)
    x: window.submenuX(submenu)
    y: window.submenuY(row, submenu)
    radius: Style.space(12)
    color: window.glassPopupFill
    border.width: 1
    border.color: window.glassPopupBorder

    Column {
      id: submenuColumn
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(6)
      spacing: Style.space(1)

      Repeater {
        model: [["top", Commons.I18n.t("dock.positionTop")], ["bottom", Commons.I18n.t("dock.positionBottom")], ["left", Commons.I18n.t("dock.positionLeft")], ["right", Commons.I18n.t("dock.positionRight")]]

        delegate: GlassMenuRow {
          required property var modelData
          visible: window.openSubmenu === "position" && modelData[0] !== window.barEdge
          text: modelData[1]
          checked: window.position === modelData[0]
          onTriggered: {
            if (modelData[0] !== window.position) window.moveTo(modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["dwindle", Commons.I18n.t("dock.layoutTiling")], ["floating", Commons.I18n.t("dock.layoutFloating")], ["scrolling", Commons.I18n.t("dock.layoutScrolling")]]

        delegate: GlassMenuRow {
          required property var modelData
          visible: window.openSubmenu === "layout"
          text: modelData[1]
          checked: !!window.dock && (window.dock.modes[window.workspaceId] || "dwindle") === modelData[0]
          onTriggered: {
            window.setLayout(modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["always", Commons.I18n.t("dock.visibilityAlways")], ["first-app", Commons.I18n.t("dock.visibilityFirstApp")], ["hidden", Commons.I18n.t("dock.visibilityHidden")]]

        delegate: GlassMenuRow {
          required property var modelData
          visible: window.openSubmenu === "visibility"
          text: modelData[1]
          checked: !!window.dock && window.dock.visibility === modelData[0]
          onTriggered: {
            Util.execDetached("omarchy-dock visibility " + modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["auto", Commons.I18n.t("dock.backgroundAuto")], ["glassy", Commons.I18n.t("dock.backgroundGlassy")], ["none", Commons.I18n.t("dock.backgroundClear")]]

        delegate: GlassMenuRow {
          required property var modelData
          visible: window.openSubmenu === "background"
          text: modelData[1]
          checked: !!window.dock && window.dock.background === modelData[0]
          onTriggered: {
            Util.execDetached("omarchy-dock background " + modelData[0])
            window.closeMenu()
          }
        }
      }
    }
  }
}
