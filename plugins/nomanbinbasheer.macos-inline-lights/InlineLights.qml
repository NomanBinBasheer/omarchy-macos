import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons

// Inline macOS traffic-light window controls rendered directly inside T3 Code's
// 52px top-left header (hiddenInset style), matching native macOS Electron apps.
Item {
  id: root

  property var shell: null
  property var manifest: null
  property var windows: []

  readonly property string cfgHome: Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")
  readonly property string stateBin: cfgHome + "/omarchy/bin/macos-inline-lights-state"
  readonly property string snapBin: cfgHome + "/omarchy/bin/macos-window-snap"

  function refresh() {
    if (stateProc.running) {
      pendingRefresh = true
      return
    }
    stateProc.running = true
  }

  property bool pendingRefresh: false

  Process {
    id: stateProc
    command: ["python3", root.stateBin]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var parsed = JSON.parse(text.trim() || "[]")
          if (Array.isArray(parsed)) root.windows = parsed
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
    interval: 24
    repeat: false
    onTriggered: root.refresh()
  }

  // Light safety poll so drag/resize settlements never go stale.
  Timer {
    id: safetyTimer
    interval: 1200
    repeat: true
    running: true
    onTriggered: root.refresh()
  }

  Connections {
    target: Hyprland
    ignoreUnknownSignals: true
    function onRawEvent(event) {
      var n = String(event ? event.name : "")
      if (n === "activewindow" || n === "activewindowv2" || n === "workspace" || n === "workspacev2"
          || n === "focusedmon" || n === "openwindow" || n === "closewindow"
          || n === "movewindow" || n === "movewindowv2" || n === "changefloatingmode"
          || n === "fullscreen" || n === "activespecial" || n === "pin") {
        debounceTimer.restart()
      }
    }
  }

  Component.onCompleted: root.refresh()

  function windowForScreen(screenName) {
    for (var i = 0; i < root.windows.length; i++) {
      if (root.windows[i].monitor === screenName) return root.windows[i]
    }
    return null
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: overlay
      required property var modelData
      screen: modelData

      readonly property var winInfo: root.windowForScreen(modelData ? modelData.name : "")
      readonly property bool hasWin: winInfo !== null

      visible: hasWin
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "omarchy-macos-inline-lights"
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      anchors { top: true; bottom: true; left: true; right: true }

      // Click-through everywhere except the exact 54x16 traffic-light pill.
      mask: Region {
        item: overlay.hasWin ? cluster : null
      }

      Item {
        id: cluster
        visible: overlay.hasWin
        x: overlay.hasWin ? Math.round(overlay.winInfo.x - 2) : -200
        y: overlay.hasWin ? Math.round(overlay.winInfo.y - 2) : -200
        width: 56
        height: 16

        readonly property bool isFocused: overlay.hasWin ? !!overlay.winInfo.focused : false
        readonly property bool clusterHovered: closeMa.containsMouse || minMa.containsMouse || zoomMa.containsMouse
        readonly property bool activeLook: isFocused || clusterHovered
        readonly property string addr: overlay.hasWin ? String(overlay.winInfo.address || "") : ""

        Row {
          anchors.centerIn: parent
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
                  Util.execDetached("hyprctl dispatch 'hl.dsp.window.close({ window = \"address:" + cluster.addr + "\" })'")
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
                  Util.execDetached("omarchy-hyprland-window-minimize " + cluster.addr)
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
