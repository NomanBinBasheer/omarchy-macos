import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "nomanbinbasheer.macos-sound"

  property bool popupOpen: false

  readonly property var sink: Pipewire.defaultAudioSink
  readonly property var source: Pipewire.defaultAudioSource
  readonly property bool audioMuted: sink && sink.audio ? sink.audio.muted : false
  readonly property real audioVol: sink && sink.audio ? Math.max(0, Math.min(1, sink.audio.volume)) : 0
  readonly property int volumePct: Math.round(audioVol * 100)
  readonly property bool inputMuted: source && source.audio ? source.audio.muted : false
  readonly property real inputVol: source && source.audio ? Math.max(0, Math.min(1, source.audio.volume)) : 0
  readonly property int inputPct: Math.round(inputVol * 100)

  readonly property string audioSwitchBin: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/bin/macos-audio-switch"
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"

  property var audioOutputs: []
  property var audioInputs: []
  property string activeOutputLabel: ""

  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color primaryText: "#FFFFFF"
  readonly property color secondaryText: Qt.rgba(1, 1, 1, 0.78)
  readonly property color tertiaryText: Qt.rgba(1, 1, 1, 0.56)
  readonly property color glassSurface: Qt.rgba(0.10, 0.14, 0.21, 0.72)
  readonly property color glassRowFill: Qt.rgba(1, 1, 1, 0.08)
  readonly property color glassRowHover: Qt.rgba(1, 1, 1, 0.16)
  readonly property color pillHover: Qt.rgba(1, 1, 1, 0.16)
  readonly property color barPillActive: Qt.rgba(1, 1, 1, 0.26)
  readonly property color inactiveCircle: Qt.rgba(1, 1, 1, 0.22)
  readonly property color appleBlue: "#007AFF"
  readonly property color appleRed: "#FF453A"

  readonly property string barIconName: {
    if (audioMuted || volumePct === 0) return "speaker-slash-fill"
    if (volumePct <= 45) return "speaker-fill"
    return "speaker-3-fill"
  }

  readonly property string activeLabel: {
    if (activeOutputLabel !== "") return activeOutputLabel
    if (!sink) return strings.t("sound")
    var name = String(sink.name || "")
    if (name.indexOf("HiFi__Speaker__sink") !== -1) return strings.t("builtInSpeakers")
    if (name.indexOf("HiFi__Headphones__sink") !== -1) return strings.t("wiredHeadphones")
    return String(sink.nickname || sink.description || strings.t("sound")).slice(0, 64)
  }

  function close() {
    popupOpen = false
  }

  function refreshAudioDevices() {
    if (!audioListProc.running) audioListProc.running = true
  }

  function setVolume(fraction) {
    var clamped = Math.max(0, Math.min(1, fraction))
    if (sink && sink.audio) {
      if (sink.audio.muted && clamped > 0) sink.audio.muted = false
      sink.audio.volume = clamped
    } else if (root.bar) {
      root.bar.run("wpctl set-volume @DEFAULT_AUDIO_SINK@ " + Math.round(clamped * 100) + "%")
    }
  }

  function toggleMute() {
    if (sink && sink.audio) sink.audio.muted = !sink.audio.muted
    else if (root.bar) root.bar.run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
  }

  function setInputVolume(fraction) {
    var clamped = Math.max(0, Math.min(1, fraction))
    if (source && source.audio) {
      if (source.audio.muted && clamped > 0) source.audio.muted = false
      source.audio.volume = clamped
    } else if (root.bar) {
      root.bar.run("wpctl set-volume @DEFAULT_AUDIO_SOURCE@ " + Math.round(clamped * 100) + "%")
    }
  }

  function toggleInputMute() {
    if (source && source.audio) source.audio.muted = !source.audio.muted
    else if (root.bar) root.bar.run("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle")
  }

  function selectAudioOutput(dev) {
    if (!dev || !dev.nodeName) return
    var cmd = [root.audioSwitchBin, "set-output", String(dev.nodeName)]
    if (dev.cardName && dev.profileName) {
      cmd.push(String(dev.cardName))
      cmd.push(String(dev.profileName))
    }
    audioSwitchProc.command = cmd
    if (audioSwitchProc.running) audioSwitchProc.running = false
    audioSwitchProc.running = true
  }

  function selectAudioInput(dev) {
    if (!dev || !dev.nodeName) return
    audioSwitchProc.command = [root.audioSwitchBin, "set-input", String(dev.nodeName)]
    if (audioSwitchProc.running) audioSwitchProc.running = false
    audioSwitchProc.running = true
  }

  function audioKindSfIcon(kind, active) {
    var k = String(kind || "")
    if (k === "speaker") return active ? "device-laptop-blue" : "device-laptop"
    if (k === "airpods") return active ? "airpodspro-blue" : "airpodspro"
    if (k === "hdmi") return active ? "tv-blue" : "tv"
    return ""
  }

  function audioKindGlyph(kind) {
    var k = String(kind || "")
    if (k === "headphones" || k === "bluetooth") return "󰋋"
    if (k === "usb") return "󰓃"
    if (k === "headset-mic") return "󰋎"
    if (k === "mic" || k === "usb-mic") return "󰍬"
    return "󰕾"
  }

  PwObjectTracker {
    objects: {
      var list = []
      if (root.sink) list.push(root.sink)
      if (root.source) list.push(root.source)
      return list
    }
  }

  Connections {
    target: Pipewire
    function onDefaultAudioSinkChanged() { refreshDebounce.restart() }
    function onDefaultAudioSourceChanged() { refreshDebounce.restart() }
  }

  Timer {
    id: refreshDebounce
    interval: 200
    onTriggered: root.refreshAudioDevices()
  }

  Process {
    id: audioListProc
    command: [root.audioSwitchBin, "list"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var data = JSON.parse(text.trim())
          if (!data || typeof data !== "object" || Array.isArray(data)) return
          var outs = Array.isArray(data.outputs) ? data.outputs.slice(0, 24) : []
          var ins = Array.isArray(data.inputs) ? data.inputs.slice(0, 24) : []
          var cleanOut = []
          for (var i = 0; i < outs.length; i++) {
            var o = outs[i]
            if (!o || typeof o !== "object" || !o.nodeName) continue
            cleanOut.push({
              nodeName: String(o.nodeName).slice(0, 200),
              label: String(o.label || o.nodeName).slice(0, 64),
              sublabel: String(o.sublabel || "").slice(0, 32),
              kind: String(o.kind || "speaker").slice(0, 24),
              active: o.active === true,
              cardName: String(o.cardName || "").slice(0, 200),
              profileName: String(o.profileName || "").slice(0, 200)
            })
          }
          var cleanIn = []
          for (var j = 0; j < ins.length; j++) {
            var inp = ins[j]
            if (!inp || typeof inp !== "object" || !inp.nodeName) continue
            cleanIn.push({
              nodeName: String(inp.nodeName).slice(0, 200),
              label: String(inp.label || inp.nodeName).slice(0, 64),
              sublabel: String(inp.sublabel || "").slice(0, 32),
              kind: String(inp.kind || "mic").slice(0, 24),
              active: inp.active === true
            })
          }
          root.audioOutputs = cleanOut
          root.audioInputs = cleanIn
          root.activeOutputLabel = String(data.activeOutputLabel || "").slice(0, 64)
        } catch (e) {}
      }
    }
  }

  Process {
    id: audioSwitchProc
    onExited: refreshDebounce.restart()
  }

  Component.onCompleted: refreshAudioDevices()

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  ShellIpc {
    target: "nomanbinbasheer.macos-sound"
    function toggle(): void {
      if (root.popupOpen) root.close()
      else { root.refreshAudioDevices(); root.popupOpen = true }
    }
    function close(): void { root.close() }
  }

  component SfIcon: Item {
    id: sfWrap
    property string icon: ""
    property real iconSize: Style.space(16)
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

  component TahoeSlider: Item {
    id: slider
    property real value: 0.5
    property bool dimmed: false
    signal moved(real v)

    implicitHeight: Style.space(22)

    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      height: Style.space(5)
      radius: height / 2
      color: Qt.rgba(1, 1, 1, 0.24)

      Rectangle {
        width: slider.dimmed ? 0 : Math.max(height, Math.round(parent.width * Math.max(0, Math.min(1, slider.value))))
        height: parent.height
        radius: height / 2
        color: "#FFFFFF"
      }
    }

    Rectangle {
      readonly property real pos: Math.max(0, Math.min(1, slider.value))
      x: Math.round((parent.width - width) * pos)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(15)
      height: Style.space(15)
      radius: width / 2
      color: "#FFFFFF"
      border.width: 1
      border.color: Qt.rgba(0, 0, 0, 0.14)
      opacity: sliderMa.containsMouse || sliderMa.pressed ? 1.0 : 0.0
      scale: sliderMa.pressed ? 1.12 : (sliderMa.containsMouse ? 1.0 : 0.65)
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    }

    MouseArea {
      id: sliderMa
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      function emitForX(mx) { slider.moved(Math.max(0, Math.min(1, mx / Math.max(1, width)))) }
      onPressed: function(m) { emitForX(m.x) }
      onPositionChanged: function(m) { if (pressed) emitForX(m.x) }
    }
  }

  // ==================== TOP BAR SOUND ICON ====================
  implicitWidth: Style.space(30)
  implicitHeight: barSize

  // Leaves the icon's center where macos-osd looks for it, so the volume and
  // brightness overlay can hang under it. Another plugin can't see this widget.
  TransformWatcher {
    a: root.QsWindow.window ? root.QsWindow.window.contentItem : null
    b: root
    onTransformChanged: osdIconSave.restart()
  }
  Timer {
    id: osdIconSave
    interval: 150
    running: true
    onTriggered: {
      var win = root.QsWindow.window
      if (!win || !win.screen || !win.screen.name || root.width <= 0) return
      osdIcon.path = (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/omarchy-macos-icon-sound-" + win.screen.name
      osdIcon.setText(String(Math.round(root.mapToItem(win.contentItem, root.width / 2, 0).x)))
    }
  }
  FileView { id: osdIcon; preload: false; printErrors: false }

  Rectangle {
    anchors.centerIn: parent
    width: Style.space(28)
    height: Math.max(Style.space(20), parent.height - Style.space(6))
    radius: height / 2
    color: root.popupOpen ? root.barPillActive : (barMa.containsMouse ? root.pillHover : "transparent")
    border.width: root.popupOpen ? 1 : 0
    border.color: Qt.rgba(1, 1, 1, 0.32)
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    SfIcon {
      anchors.centerIn: parent
      iconSize: Style.space(16)
      icon: root.barIconName
      opacity: root.audioMuted ? 0.62 : 1.0
      scale: barMa.pressed ? 0.90 : 1.0
      Behavior on scale { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
    }
  }

  MouseArea {
    id: barMa
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onEntered: {
      if (root.bar && !root.popupOpen) {
        var volText = root.audioMuted ? strings.t("muted") : (Commons.I18n.formatNumber(root.volumePct) + "%")
        root.bar.showTooltip(root, root.activeLabel + " · " + volText)
      }
    }
    onExited: if (root.bar) root.bar.hideTooltip(root)
    onWheel: function(wheel) {
      var delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05
      root.setVolume(root.audioVol + delta)
    }
    onClicked: function(mouse) {
      if (root.bar) root.bar.hideTooltip(root)
      if (mouse.button === Qt.RightButton) {
        root.toggleMute()
        return
      }
      if (!root.popupOpen) {
        root.refreshAudioDevices()
        root.popupOpen = true
      } else {
        root.close()
      }
    }
  }

  // ==================== LIQUID GLASS SOUND POPOVER ====================
  PanelWindow {
    id: popup
    readonly property var anchorWin: root.QsWindow.window
    screen: anchorWin ? anchorWin.screen : null

    visible: root.popupOpen || card.opacity > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-macos-popup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.popupOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    anchors { top: true; bottom: true; left: true; right: true }

    mask: Region {
      item: root.popupOpen ? dismissBackdrop : null
      Region {
        x: 0; y: 0; width: popup.width; height: root.bar ? root.bar.barSize : 28
        intersection: Intersection.Subtract
      }
    }

    Connections {
      target: root
      function onPopupOpenChanged() {
        if (root.popupOpen) popup.updateAnchor()
        if (!root.bar) return
        if (root.popupOpen) {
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
    property point anchorPos: Qt.point(popup.width - Style.space(320), 0)
    function updateAnchor() {
      if (anchorWin && anchorWin.contentItem) {
        anchorPos = root.mapToItem(anchorWin.contentItem, 0, 0)
      }
    }

    Rectangle {
      id: card
      width: Style.space(320)
      height: Math.min(popup.height - popup.barThick - Style.space(24), Math.ceil(col.implicitHeight) + Style.space(28))
      x: Math.max(Style.space(10), Math.min(popup.width - width - Style.space(10), Math.round(popup.anchorPos.x + root.width / 2 - width / 2)))
      y: popup.barThick + Style.space(8)
      radius: Style.space(26)
      color: root.glassSurface
      border.width: 0
      clip: true

      Behavior on height { NumberAnimation { duration: Style.duration(170); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

      property real shown: root.popupOpen ? 1 : 0
      Behavior on shown {
        id: showAnim
        NumberAnimation { duration: Style.duration(showAnim.targetValue > 0 ? 180 : 120); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      opacity: shown
      scale: 0.96 + 0.04 * shown
      transformOrigin: Item.Top

      Rectangle {
        anchors.fill: parent; radius: parent.radius
        gradient: Gradient {
          GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.14) }
          GradientStop { position: 0.28; color: Qt.rgba(1, 1, 1, 0.03) }
          GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.08) }
        }
      }

      Canvas {
        id: soundRim
        anchors.fill: parent
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
          var ctx = getContext("2d")
          ctx.clearRect(0, 0, width, height)
          var w = width, h = height
          if (w <= 4 || h <= 4) return
          var r = Math.min(card.radius, w / 2 - 1, h / 2 - 1)
          ctx.beginPath()
          ctx.roundedRect(0.5, 0.5, w - 1, h - 1, r, r)
          ctx.strokeStyle = "rgba(0, 0, 0, 0.22)"
          ctx.lineWidth = 1.0
          ctx.stroke()
          var grad = ctx.createLinearGradient(0, 0, w, h)
          grad.addColorStop(0.00, "rgba(255, 255, 255, 0.65)")
          grad.addColorStop(0.28, "rgba(255, 255, 255, 0.20)")
          grad.addColorStop(0.50, "rgba(255, 255, 255, 0.10)")
          grad.addColorStop(0.75, "rgba(255, 255, 255, 0.22)")
          grad.addColorStop(1.00, "rgba(255, 255, 255, 0.52)")
          ctx.beginPath()
          ctx.roundedRect(1.0, 1.0, w - 2.0, h - 2.0, Math.max(1, r - 0.5), Math.max(1, r - 0.5))
          ctx.strokeStyle = grad
          ctx.lineWidth = 1.25
          ctx.stroke()
        }
      }

      MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

      Item {
        id: keyTrap
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.close()
      }

      Column {
        id: col
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(14)
        spacing: Style.space(10)

        // Header: Sound + percentage / muted
        RowLayout {
          width: parent.width
          spacing: Style.space(8)
          Text {
            textFormat: Text.PlainText
            text: strings.t("sound")
            color: root.primaryText
            font.family: root.uiFont
            font.pixelSize: Style.space(14.5)
            font.weight: Font.DemiBold
            Layout.fillWidth: true
          }
          Text {
            textFormat: Text.PlainText
            text: root.audioMuted ? strings.t("muted") : (Commons.I18n.formatNumber(root.volumePct) + "%")
            color: root.audioMuted ? root.appleRed : root.secondaryText
            font.family: root.uiFont
            font.pixelSize: Style.space(12)
          }
        }

        // Output volume slider
        RowLayout {
          width: parent.width
          spacing: Style.space(10)
          Item {
            implicitWidth: Style.space(16); implicitHeight: Style.space(16)
            SfIcon { anchors.centerIn: parent; iconSize: Style.space(15); icon: root.audioMuted ? "speaker-slash-fill" : "speaker-fill" }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleMute() }
          }
          TahoeSlider { Layout.fillWidth: true; value: root.audioVol; dimmed: root.audioMuted; onMoved: function(v) { root.setVolume(v) } }
          SfIcon { Layout.preferredWidth: Style.space(19); Layout.preferredHeight: Style.space(17); icon: "speaker-3-fill" }
        }

        Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.14) }

        Flickable {
          width: parent.width
          height: Math.min(Style.space(320), devicesCol.implicitHeight)
          contentWidth: width
          contentHeight: devicesCol.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          Column {
            id: devicesCol
            width: parent.width
            spacing: Style.space(8)

            // Output section
            Text {
              textFormat: Text.PlainText
              text: strings.t("output")
              color: root.secondaryText
              font.family: root.uiFont
              font.pixelSize: Style.space(11.5)
              font.weight: Font.DemiBold
            }

            Column {
              width: parent.width
              spacing: Style.space(5)
              Repeater {
                model: root.audioOutputs
                Rectangle {
                  required property var modelData
                  readonly property bool active: modelData.active === true
                  readonly property string sfIconName: root.audioKindSfIcon(modelData.kind, active)
                  width: parent.width
                  height: Style.space(44)
                  radius: Style.space(14)
                  color: active ? Qt.rgba(1, 1, 1, 0.18) : (outMa.containsMouse ? root.glassRowHover : root.glassRowFill)
                  border.width: active ? 1 : 0
                  border.color: Qt.rgba(1, 1, 1, 0.30)

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(10)
                    anchors.rightMargin: Style.space(11)
                    spacing: Style.space(10)

                    Rectangle {
                      width: Style.space(28); height: Style.space(28); radius: width / 2
                      color: active ? "#FFFFFF" : root.inactiveCircle
                      SfIcon {
                        visible: sfIconName !== ""
                        anchors.centerIn: parent
                        iconSize: Style.space(15)
                        icon: sfIconName
                      }
                      Text {
                        visible: sfIconName === ""
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: root.audioKindGlyph(modelData.kind)
                        color: active ? root.appleBlue : "#FFFFFF"
                        font.family: Style.font.family
                        font.pixelSize: Style.space(14)
                      }
                    }

                    Column {
                      Layout.fillWidth: true
                      spacing: 1
                      Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: modelData.label
                        elide: Text.ElideRight
                        color: "#FFFFFF"
                        font.family: root.uiFont
                        font.pixelSize: Style.space(13)
                        font.weight: active ? Font.DemiBold : Font.Medium
                      }
                      Text {
                        visible: modelData.sublabel !== ""
                        width: parent.width
                        textFormat: Text.PlainText
                        text: modelData.sublabel
                        elide: Text.ElideRight
                        color: root.secondaryText
                        font.family: root.uiFont
                        font.pixelSize: Style.space(10.5)
                      }
                    }

                    Text {
                      visible: active
                      textFormat: Text.PlainText
                      text: "✓"
                      color: "#FFFFFF"
                      font.family: root.uiFont
                      font.pixelSize: Style.space(13.5)
                      font.bold: true
                    }
                  }

                  MouseArea {
                    id: outMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectAudioOutput(modelData)
                  }
                }
              }

              Text {
                visible: root.audioOutputs.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                topPadding: Style.space(6)
                textFormat: Text.PlainText
                text: strings.t("noOutputs")
                color: root.secondaryText
                font.family: root.uiFont
                font.pixelSize: Style.space(12)
              }
            }

            Rectangle {
              visible: root.audioInputs.length > 0
              width: parent.width
              height: 1
              color: Qt.rgba(1, 1, 1, 0.12)
            }

            // Input section
            RowLayout {
              visible: root.audioInputs.length > 0
              width: parent.width
              spacing: Style.space(8)
              Text {
                textFormat: Text.PlainText
                text: strings.t("input")
                color: root.secondaryText
                font.family: root.uiFont
                font.pixelSize: Style.space(11.5)
                font.weight: Font.DemiBold
                Layout.fillWidth: true
              }
              Text {
                textFormat: Text.PlainText
                text: root.inputMuted ? strings.t("muted") : (Commons.I18n.formatNumber(root.inputPct) + "%")
                color: root.inputMuted ? root.appleRed : root.secondaryText
                font.family: root.uiFont
                font.pixelSize: Style.space(11)
              }
            }

            RowLayout {
              visible: root.audioInputs.length > 0
              width: parent.width
              spacing: Style.space(10)
              Item {
                implicitWidth: Style.space(18); implicitHeight: Style.space(18)
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.inputMuted ? "󰍭" : "󰍬"
                  color: root.inputMuted ? root.appleRed : "#FFFFFF"
                  font.family: Style.font.family
                  font.pixelSize: Style.space(14)
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleInputMute() }
              }
              TahoeSlider { Layout.fillWidth: true; value: root.inputVol; dimmed: root.inputMuted; onMoved: function(v) { root.setInputVolume(v) } }
            }

            Column {
              visible: root.audioInputs.length > 0
              width: parent.width
              spacing: Style.space(5)
              Repeater {
                model: root.audioInputs
                Rectangle {
                  required property var modelData
                  readonly property bool active: modelData.active === true
                  readonly property string sfIconName: root.audioKindSfIcon(modelData.kind, active)
                  width: parent.width
                  height: Style.space(42)
                  radius: Style.space(14)
                  color: active ? Qt.rgba(1, 1, 1, 0.18) : (inMa.containsMouse ? root.glassRowHover : root.glassRowFill)
                  border.width: active ? 1 : 0
                  border.color: Qt.rgba(1, 1, 1, 0.30)

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(10)
                    anchors.rightMargin: Style.space(11)
                    spacing: Style.space(10)

                    Rectangle {
                      width: Style.space(26); height: Style.space(26); radius: width / 2
                      color: active ? "#FFFFFF" : root.inactiveCircle
                      SfIcon {
                        visible: sfIconName !== ""
                        anchors.centerIn: parent
                        iconSize: Style.space(14)
                        icon: sfIconName
                      }
                      Text {
                        visible: sfIconName === ""
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: root.audioKindGlyph(modelData.kind)
                        color: active ? root.appleBlue : "#FFFFFF"
                        font.family: Style.font.family
                        font.pixelSize: Style.space(13)
                      }
                    }

                    Column {
                      Layout.fillWidth: true
                      spacing: 1
                      Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: modelData.label
                        elide: Text.ElideRight
                        color: "#FFFFFF"
                        font.family: root.uiFont
                        font.pixelSize: Style.space(12.5)
                        font.weight: active ? Font.DemiBold : Font.Medium
                      }
                      Text {
                        visible: modelData.sublabel !== ""
                        width: parent.width
                        textFormat: Text.PlainText
                        text: modelData.sublabel
                        elide: Text.ElideRight
                        color: root.secondaryText
                        font.family: root.uiFont
                        font.pixelSize: Style.space(10.5)
                      }
                    }

                    Text {
                      visible: active
                      textFormat: Text.PlainText
                      text: "✓"
                      color: "#FFFFFF"
                      font.family: root.uiFont
                      font.pixelSize: Style.space(13.5)
                      font.bold: true
                    }
                  }

                  MouseArea {
                    id: inMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectAudioInput(modelData)
                  }
                }
              }
            }
          }
        }

        Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.16) }

        Rectangle {
          width: parent.width
          height: Style.space(32)
          radius: Style.space(10)
          color: sndSetMa.containsMouse ? root.glassRowHover : "transparent"
          Text {
            anchors.left: parent.left
            anchors.leftMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: strings.t("soundSettings")
            color: "#FFFFFF"
            opacity: 0.92
            font.family: root.uiFont
            font.pixelSize: Style.space(12.5)
          }
          MouseArea {
            id: sndSetMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.close()
              if (root.bar) root.bar.run("omarchy-shell omarchy.audio toggle")
            }
          }
        }
      }
    }
  }
}
