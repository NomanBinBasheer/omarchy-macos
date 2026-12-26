import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons

// Unified macOS traffic-light window controls rendered with exact macOS SVGs
// across T3 Code (inline in its 52px header), Chrome CSD, and every floating
// window's titlebar.
//
// Uses one PanelWindow per QScreen (via Variants { model: Quickshell.screens })
// so each layer surface is permanently bound to a single wl_output. Monitor
// hotplug / unplug / clamshell transitions cleanly tear down only the removed
// output's surface without ever orphaning surfaces on remaining displays.
Item {
  id: root

  property var shell: null
  property var manifest: null
  property var windows: []
  property var cachedByAddr: ({})
  property bool pendingRefresh: false

  readonly property string cfgHome: Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")
  readonly property string stateBin: cfgHome + "/omarchy/bin/macos-inline-lights-state"
  readonly property string snapBin: cfgHome + "/omarchy/bin/macos-window-snap"

  function normAddr(raw) {
    var s = String(raw || "").trim().toLowerCase()
    if (!s) return ""
    return s.indexOf("0x") === 0 ? s : ("0x" + s)
  }

  function dismissWindowImmediately(addr) {
    if (!addr) return
    var next = []
    for (var i = 0; i < root.windows.length; i++) {
      if (root.windows[i] && root.windows[i].address !== addr) next.push(root.windows[i])
    }
    root.windows = next
  }

  function refresh() {
    if (stateProc.running) {
      pendingRefresh = true
      return
    }
    stateProc.running = true
    procWatchdog.restart()
  }

  function fastPromoteAddress(rawAddr) {
    var addr = normAddr(rawAddr)
    if (!addr) return
    var cached = cachedByAddr[addr]
    if (!cached || !cached.plate) return
    var mon = Hyprland.focusedMonitor
    var activeWs = (mon && mon.activeWorkspace) ? mon.activeWorkspace.id : -1
    if (cached.wsId !== activeWs) return
    for (var i = 0; i < root.windows.length; i++) {
      var w = root.windows[i]
      if (w && normAddr(w.address) === addr && w.focused) return
    }
    root.windows = [{
      monitor: (mon && mon.name) ? String(mon.name) : cached.monitor,
      address: cached.address,
      "class": cached["class"],
      wsId: cached.wsId,
      x: cached.x,
      y: cached.y,
      focused: true,
      plate: true,
      bg: cached.bg
    }]
  }

  Process {
    id: stateProc
    command: ["python3", root.stateBin]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var parsed = JSON.parse(text.trim() || "[]")
          if (Array.isArray(parsed)) {
            root.windows = parsed
            var nextCache = Object.assign({}, root.cachedByAddr)
            for (var i = 0; i < parsed.length; i++) {
              var item = parsed[i]
              if (item && item.address && item.plate) {
                nextCache[root.normAddr(item.address)] = item
              }
            }
            root.cachedByAddr = nextCache
          }
        } catch (e) {
          root.windows = []
        }
      }
    }
    onExited: {
      procWatchdog.stop()
      if (root.pendingRefresh) {
        root.pendingRefresh = false
        debounceTimer.restart()
      }
    }
  }

  // Never allow a wedged subprocess (e.g. during sleep/wake or output change)
  // to freeze future refreshes.
  Timer {
    id: procWatchdog
    interval: 4000
    repeat: false
    onTriggered: {
      if (stateProc.running) {
        stateProc.running = false
        debounceTimer.restart()
      }
    }
  }

  Timer {
    id: debounceTimer
    interval: 16
    repeat: false
    onTriggered: root.refresh()
  }

  // Re-probe newly opened windows right after Hyprland's popin open animation settles
  // so Chrome popups (SSD + hyprbars) vs Chrome tabbed windows (CSD) lock in cleanly.
  Timer {
    id: openSettleTimer
    interval: 480
    repeat: false
    onTriggered: root.refresh()
  }

  // Light safety poll so drag/resize settlements never drift.
  Timer {
    id: safetyTimer
    interval: 900
    repeat: true
    running: true
    onTriggered: root.refresh()
  }

  Connections {
    target: ToplevelManager
    ignoreUnknownSignals: true
    function onActiveToplevelChanged() {
      root.refresh()
    }
  }

  Connections {
    target: Quickshell
    ignoreUnknownSignals: true
    function onScreensChanged() {
      debounceTimer.restart()
      openSettleTimer.restart()
    }
  }

  Connections {
    target: Hyprland
    ignoreUnknownSignals: true
    function onRawEvent(event) {
      var n = String(event ? event.name : "")
      if (n === "activewindowv2") {
        root.fastPromoteAddress(event ? event.data : "")
        root.refresh()
      } else if (n === "activewindow") {
        root.refresh()
      } else if (n === "openwindow"
          || n === "monitoradded" || n === "monitoraddedv2"
          || n === "monitorremoved" || n === "monitorremovedv2") {
        debounceTimer.restart()
        openSettleTimer.restart()
      } else if (n === "workspace" || n === "workspacev2"
          || n === "focusedmon" || n === "focusedmonv2" || n === "closewindow"
          || n === "movewindow" || n === "movewindowv2" || n === "changefloatingmode"
          || n === "fullscreen" || n === "activespecial" || n === "pin") {
        debounceTimer.restart()
      }
    }
  }

  Component.onCompleted: root.refresh()

  component TrafficLightCluster: Item {
    id: cluster
    property var winInfo: null
    readonly property bool hasWin: winInfo !== null

    visible: hasWin
    opacity: hasWin ? 1.0 : 0.0
    Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

    readonly property bool usePlate: hasWin ? !!winInfo.plate : false
    readonly property string plateBg: hasWin ? String(winInfo.bg || "#1a1b26") : "#1a1b26"
    readonly property int padLeft: usePlate ? 8 : 2
    readonly property int padTop: usePlate ? 7 : 2
    x: hasWin ? Math.round(winInfo.x - padLeft) : -200
    y: hasWin ? Math.round(winInfo.y - padTop) : -200
    width: usePlate ? 62 : 56
    height: usePlate ? 24 : 16

    readonly property bool isFocused: hasWin ? !!winInfo.focused : false
    readonly property bool clusterHovered: closeMa.containsMouse || minMa.containsMouse || zoomMa.containsMouse || (plateMa.enabled && plateMa.containsMouse)
    readonly property bool activeLook: isFocused || clusterHovered
    readonly property string addr: hasWin ? String(winInfo.address || "") : ""

    // Seamless tab-strip backing plate for Chrome CSD / T3 Code so native caption glyphs stay hidden.
    Rectangle {
      anchors.fill: parent
      visible: cluster.usePlate
      radius: 6
      color: cluster.plateBg
    }

    MouseArea {
      id: plateMa
      anchors.fill: parent
      enabled: cluster.usePlate
      hoverEnabled: true
    }

    Row {
      x: cluster.padLeft
      y: cluster.padTop
      spacing: 8

      // Red: Close
      Rectangle {
        id: closeDot
        width: 12; height: 12; radius: 6
        antialiasing: true
        color: cluster.activeLook ? (closeMa.pressed ? "#E0443E" : "#FF5F57") : Qt.rgba(1, 1, 1, 0.22)
        border.width: 0.5
        border.color: cluster.activeLook ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(1, 1, 1, 0.12)
        Behavior on color { ColorAnimation { duration: Style.duration(110) } }

        Image {
          anchors.fill: parent
          visible: cluster.clusterHovered
          source: Qt.resolvedUrl("assets/close.svg")
          sourceSize: Qt.size(48, 48)
          smooth: true
          mipmap: true
        }

        MouseArea {
          id: closeMa
          anchors.fill: parent; anchors.margins: -3
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (cluster.addr !== "") {
              var addr = cluster.addr
              root.dismissWindowImmediately(addr)
              Util.execDetached("hyprctl dispatch 'hl.dsp.window.close({ window = \"address:" + addr + "\" })'")
            }
          }
        }
      }

      // Yellow: Minimize to Dock
      Rectangle {
        id: minDot
        width: 12; height: 12; radius: 6
        antialiasing: true
        color: cluster.activeLook ? (minMa.pressed ? "#DEA123" : "#FEBC2E") : Qt.rgba(1, 1, 1, 0.22)
        border.width: 0.5
        border.color: cluster.activeLook ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(1, 1, 1, 0.12)
        Behavior on color { ColorAnimation { duration: Style.duration(110) } }

        Image {
          anchors.fill: parent
          visible: cluster.clusterHovered
          source: Qt.resolvedUrl("assets/minimize.svg")
          sourceSize: Qt.size(48, 48)
          smooth: true
          mipmap: true
        }

        MouseArea {
          id: minMa
          anchors.fill: parent; anchors.margins: -3
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (cluster.addr !== "") {
              var addr = cluster.addr
              root.dismissWindowImmediately(addr)
              Util.execDetached("python3 '" + root.snapBin + "' minimize " + addr)
            }
          }
        }
      }

      // Green: Fill / Zoom toggle (exact macOS opposing diagonal expand triangles)
      Rectangle {
        id: zoomDot
        width: 12; height: 12; radius: 6
        antialiasing: true
        color: cluster.activeLook ? (zoomMa.pressed ? "#1AAB29" : "#28C840") : Qt.rgba(1, 1, 1, 0.22)
        border.width: 0.5
        border.color: cluster.activeLook ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(1, 1, 1, 0.12)
        Behavior on color { ColorAnimation { duration: Style.duration(110) } }

        Image {
          anchors.fill: parent
          visible: cluster.clusterHovered
          source: Qt.resolvedUrl("assets/zoom.svg")
          sourceSize: Qt.size(48, 48)
          smooth: true
          mipmap: true
        }

        MouseArea {
          id: zoomMa
          anchors.fill: parent; anchors.margins: -3
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (cluster.addr !== "") {
              Util.execDetached("python3 '" + root.snapBin + "' zoom " + cluster.addr)
            }
          }
        }
      }
    }
  }

  // One fixed PanelWindow per connected monitor, supporting up to 8 visible
  // floating windows per screen without ever migrating a layer surface across outputs.
  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: overlay
      required property var modelData

      readonly property string screenName: modelData ? String(modelData.name) : ""
      readonly property var screenWindows: {
        var out = []
        for (var i = 0; i < root.windows.length; i++) {
          var w = root.windows[i]
          if (w && String(w.monitor || "") === screenName) out.push(w)
        }
        return out
      }

      screen: modelData
      visible: screenWindows.length > 0
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "omarchy-macos-inline-lights"
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      anchors { top: true; bottom: true; left: true; right: true }

      // Click-through everywhere except each visible window's traffic-light pill.
      mask: Region {
        Region { item: slot0.hasWin ? slot0 : null }
        Region { item: slot1.hasWin ? slot1 : null }
        Region { item: slot2.hasWin ? slot2 : null }
        Region { item: slot3.hasWin ? slot3 : null }
        Region { item: slot4.hasWin ? slot4 : null }
        Region { item: slot5.hasWin ? slot5 : null }
        Region { item: slot6.hasWin ? slot6 : null }
        Region { item: slot7.hasWin ? slot7 : null }
      }

      TrafficLightCluster { id: slot0; winInfo: overlay.screenWindows.length > 0 ? overlay.screenWindows[0] : null }
      TrafficLightCluster { id: slot1; winInfo: overlay.screenWindows.length > 1 ? overlay.screenWindows[1] : null }
      TrafficLightCluster { id: slot2; winInfo: overlay.screenWindows.length > 2 ? overlay.screenWindows[2] : null }
      TrafficLightCluster { id: slot3; winInfo: overlay.screenWindows.length > 3 ? overlay.screenWindows[3] : null }
      TrafficLightCluster { id: slot4; winInfo: overlay.screenWindows.length > 4 ? overlay.screenWindows[4] : null }
      TrafficLightCluster { id: slot5; winInfo: overlay.screenWindows.length > 5 ? overlay.screenWindows[5] : null }
      TrafficLightCluster { id: slot6; winInfo: overlay.screenWindows.length > 6 ? overlay.screenWindows[6] : null }
      TrafficLightCluster { id: slot7; winInfo: overlay.screenWindows.length > 7 ? overlay.screenWindows[7] : null }
    }
  }
}
