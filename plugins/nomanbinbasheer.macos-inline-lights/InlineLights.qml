import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons

// Unified macOS traffic-light window controls rendered with exact macOS SVGs
// across T3 Code (inline in its 52px header) and every floating window's titlebar.
Item {
  id: root

  property var shell: null
  property var manifest: null
  property var windows: []
  property var cachedByAddr: ({})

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
      monitor: cached.monitor,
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

  property bool pendingRefresh: false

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
      if (root.pendingRefresh) {
        root.pendingRefresh = false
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

  // Re-probe newly opened windows right after Hyprland's popin 92% open animation settles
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
    target: Hyprland
    ignoreUnknownSignals: true
    function onRawEvent(event) {
      var n = String(event ? event.name : "")
      if (n === "activewindowv2") {
        root.fastPromoteAddress(event ? event.data : "")
        root.refresh()
      } else if (n === "activewindow") {
        root.refresh()
      } else if (n === "openwindow") {
        debounceTimer.restart()
        openSettleTimer.restart()
      } else if (n === "workspace" || n === "workspacev2"
          || n === "focusedmon" || n === "closewindow"
          || n === "movewindow" || n === "movewindowv2" || n === "changefloatingmode"
          || n === "fullscreen" || n === "activespecial" || n === "pin") {
        debounceTimer.restart()
      }
    }
  }

  Component.onCompleted: root.refresh()

  function screenByName(name) {
    var screens = Quickshell.screens
    for (var i = 0; i < screens.length; i++) {
      if (screens[i] && screens[i].name === name) return screens[i]
    }
    return screens.length > 0 ? screens[0] : null
  }

  // Up to 8 simultaneous visible floating windows across screens.
  Variants {
    model: [0, 1, 2, 3, 4, 5, 6, 7]

    PanelWindow {
      id: overlay
      required property int modelData

      readonly property var winInfo: (modelData < root.windows.length) ? root.windows[modelData] : null
      readonly property bool hasWin: winInfo !== null

      screen: hasWin ? root.screenByName(winInfo.monitor) : (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
      visible: hasWin
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "omarchy-macos-inline-lights"
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      anchors { top: true; bottom: true; left: true; right: true }

      // Click-through everywhere except this window's exact 56x16 traffic-light pill.
      mask: Region {
        item: overlay.hasWin ? cluster : null
      }

      Item {
        id: cluster
        visible: overlay.hasWin
        opacity: overlay.hasWin ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
        readonly property bool usePlate: overlay.hasWin ? !!overlay.winInfo.plate : false
        readonly property string plateBg: overlay.hasWin ? String(overlay.winInfo.bg || "#1a1b26") : "#1a1b26"
        readonly property int padLeft: usePlate ? 8 : 2
        readonly property int padTop: usePlate ? 7 : 2
        x: overlay.hasWin ? Math.round(overlay.winInfo.x - padLeft) : -200
        y: overlay.hasWin ? Math.round(overlay.winInfo.y - padTop) : -200
        width: usePlate ? 62 : 56
        height: usePlate ? 24 : 16

        readonly property bool isFocused: overlay.hasWin ? !!overlay.winInfo.focused : false
        readonly property bool clusterHovered: closeMa.containsMouse || minMa.containsMouse || zoomMa.containsMouse || (plateMa.enabled && plateMa.containsMouse)
        readonly property bool activeLook: isFocused || clusterHovered
        readonly property string addr: overlay.hasWin ? String(overlay.winInfo.address || "") : ""

        // Seamless tab-strip backing plate for Chrome CSD so native caption glyphs stay hidden.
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
    }
  }
}
