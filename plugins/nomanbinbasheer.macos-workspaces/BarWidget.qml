import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "nomanbinbasheer.macos-workspaces"

  readonly property int slots: 10
  readonly property var monitor: {
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    return screen ? Hyprland.monitorFor(screen) : Hyprland.focusedMonitor
  }
  readonly property string monitorName: root.monitor ? root.monitor.name : ""

  property var blocks: ({})
  property real wheelAccumulator: 0

  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color fg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color popupBg: Commons.Color.popups.background
  readonly property bool isDark: (popupBg.r * 0.299 + popupBg.g * 0.587 + popupBg.b * 0.114) < 0.5
  readonly property color activePillFill: isDark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(0, 0, 0, 0.14)
  readonly property color activePillBorder: isDark ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(0, 0, 0, 0.18)
  readonly property color hoverFill: isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.08)

  function readBlocks(text) {
    var next = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    root.blocks = next
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitors/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readBlocks(text())
    onLoadFailed: root.readBlocks("")
  }

  function blockOf(id) { return Math.floor((id - 1) / root.slots) }
  function slotOf(id) { return (id - 1) % root.slots + 1 }
  function activeWorkspaceId() {
    return root.monitor && root.monitor.activeWorkspace ? root.monitor.activeWorkspace.id : -1
  }

  readonly property int block: {
    var b = root.blocks[root.monitorName]
    if (b !== undefined) return b
    var active = root.activeWorkspaceId()
    return active > 0 ? root.blockOf(active) : 0
  }

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }
    return null
  }

  function workspaceIds() {
    var base = root.block * root.slots
    var ids = [base + 1, base + 2, base + 3, base + 4, base + 5]
    var guests = []
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id <= 0) continue
      if (root.blockOf(id) === root.block) {
        if (ids.indexOf(id) === -1) ids.push(id)
      } else if (values[i].monitor && values[i].monitor.name === root.monitorName) {
        guests.push(id)
      }
    }
    ids.sort(function(a, b) { return a - b })
    guests.sort(function(a, b) { return a - b })
    return ids.concat(guests)
  }

  function focusWorkspace(id) {
    if (root.blockOf(id) === root.block) {
      Hyprland.dispatch("o.workspaces.focus(" + root.slotOf(id) + ", \"" + root.monitorName + "\")")
    } else {
      Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + id + "\" })")
    }
  }

  function cycleLayout() {
    if (!root.bar) return
    var cmd = "omarchy-hyprland-workspace-layout-toggle"
    if (root.monitor && !root.monitor.focused) {
      cmd = "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + root.monitorName + "\" })") + " >/dev/null && " + cmd
    }
    root.bar.run(cmd)
  }

  function scrollWorkspaces(delta) {
    var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
    root.wheelAccumulator = wheel.remainder
    if (wheel.steps === 0) return
    var ids = root.workspaceIds()
    var index = ids.indexOf(root.activeWorkspaceId())
    if (index === -1) return
    var target = ids[Util.clamp(index - wheel.steps, 0, ids.length - 1)]
    if (target !== ids[index]) root.focusWorkspace(target)
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      var switched = name === "workspacev2" && root.monitor !== null && root.monitor.focused
      if (switched || name === "moveworkspacev2" || name === "changeworkspaceid") {
        Hyprland.refreshMonitors()
        Hyprland.refreshWorkspaces()
      }
    }
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  implicitWidth: Math.ceil(row.implicitWidth) + Style.space(12)
  implicitHeight: barSize

  // Subtle vertical separator before spaces
  Rectangle {
    visible: !root.vertical
    anchors.left: parent.left
    anchors.leftMargin: Style.space(3)
    anchors.verticalCenter: parent.verticalCenter
    width: 1
    height: Style.space(12)
    color: root.fg
    opacity: 0.22
  }

  Row {
    id: row
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: parent.left
    anchors.leftMargin: Style.space(10)
    spacing: Style.space(3)

    Repeater {
      model: root.workspaceIds()

      Rectangle {
        required property int modelData
        readonly property var ws: root.workspaceById(modelData)
        readonly property bool occupied: ws !== null && ws.toplevels.values.length > 0
        readonly property bool active: root.monitor !== null && root.monitor.activeWorkspace !== null && root.monitor.activeWorkspace.id === modelData
        readonly property int slot: root.slotOf(modelData)

        width: active ? Style.space(22) : (occupied ? Style.space(18) : Style.space(14))
        height: Style.space(18)
        radius: Style.space(9)
        color: active ? root.activePillFill : (wsMa.containsMouse ? root.hoverFill : "transparent")
        border.width: active ? 1 : 0
        border.color: root.activePillBorder

        Behavior on width { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

        Text {
          visible: active || occupied || wsMa.containsMouse
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: slot === root.slots ? "0" : String(slot)
          color: root.fg
          opacity: active ? 1.0 : (occupied ? 0.72 : 0.45)
          font.family: root.uiFont
          font.pixelSize: Style.space(11)
          font.weight: active ? Font.DemiBold : Font.Normal
          renderType: Text.NativeRendering
        }

        Rectangle {
          visible: !active && !occupied && !wsMa.containsMouse
          anchors.centerIn: parent
          width: Style.space(4)
          height: Style.space(4)
          radius: width / 2
          color: root.fg
          opacity: 0.30
        }

        MouseArea {
          id: wsMa
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (active) root.cycleLayout()
            else root.focusWorkspace(modelData)
          }
          onWheel: function(wheel) {
            var delta = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x
            root.scrollWorkspaces(delta)
          }
        }
      }
    }
  }
}
