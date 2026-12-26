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
  moduleName: "nomanbinbasheer.macos-wifi"

  property bool popupOpen: false
  property bool wifiOn: true
  property string wifiSsid: ""
  property int wifiSignal: 80
  property var wifiNetworks: []
  property var savedConnections: ({})
  property bool wifiScanning: false
  property string connectingSsid: ""
  property string passwordSsid: ""
  property bool showPassword: false
  property string wifiError: ""

  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color fg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color popupBg: Commons.Color.popups.background
  readonly property bool isDark: (popupBg.r * 0.299 + popupBg.g * 0.587 + popupBg.b * 0.114) < 0.5
  readonly property color primaryText: "#FFFFFF"
  readonly property color secondaryText: Qt.rgba(1, 1, 1, 0.78)
  readonly property color glassSurface: Qt.rgba(0.10, 0.14, 0.21, 0.70)
  readonly property color glassOuterBorder: Qt.rgba(0, 0, 0, 0.24)
  readonly property color glassInnerRim: Qt.rgba(1, 1, 1, 0.34)
  readonly property color glassTile: Qt.rgba(1, 1, 1, 0.08)
  readonly property color glassTileHover: Qt.rgba(1, 1, 1, 0.16)
  readonly property color glassBorder: Qt.rgba(1, 1, 1, 0.18)
  readonly property color pillHover: Qt.rgba(1, 1, 1, 0.16)
  readonly property color inactiveCircle: Qt.rgba(1, 1, 1, 0.22)
  readonly property color appleBlue: "#007AFF"
  readonly property color appleRed: "#FF453A"

  function signalGlyph(sig) {
    if (sig >= 75) return "󰤨"
    if (sig >= 50) return "󰤥"
    if (sig >= 25) return "󰤢"
    return "󰤟"
  }

  readonly property string barGlyph: !wifiOn ? "󰤮" : (wifiSsid ? signalGlyph(wifiSignal) : "󰤯")

  function close() {
    popupOpen = false
    passwordSsid = ""
    wifiError = ""
  }

  function refreshStatus() {
    if (!statusProc.running) statusProc.running = true
  }

  function refreshList(rescan) {
    wifiScanning = true
    if (!savedProc.running) savedProc.running = true
    listProc.command = [
      "nmcli", "-t", "-f", "ACTIVE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list",
      "--rescan", rescan ? "yes" : "auto"
    ]
    if (listProc.running) listProc.running = false
    listProc.running = true
  }

  function connectWifi(net) {
    if (!net || !net.ssid || net.active) return
    wifiError = ""
    var ssid = net.ssid
    var isSaved = root.savedConnections[ssid] === true
    if (isSaved || !net.secured) {
      connectingSsid = ssid
      passwordSsid = ""
      connectProc.command = isSaved
        ? ["nmcli", "connection", "up", "id", ssid]
        : ["nmcli", "dev", "wifi", "connect", ssid]
      connectProc.running = true
    } else {
      passwordSsid = ssid
      showPassword = false
      passInput.text = ""
      Qt.callLater(function() { passInput.forceActiveFocus() })
    }
  }

  function submitPassword() {
    var ssid = passwordSsid
    var pass = passInput.text
    if (!ssid || !pass) return
    wifiError = ""
    connectingSsid = ssid
    connectProc.command = ["nmcli", "dev", "wifi", "connect", ssid, "password", pass]
    connectProc.running = true
  }

  function disconnectWifi(ssid) {
    if (!ssid) return
    connectingSsid = ssid
    connectProc.command = ["nmcli", "connection", "down", "id", ssid]
    connectProc.running = true
  }

  Component.onCompleted: refreshStatus()

  Timer {
    interval: 15000
    running: true
    repeat: true
    onTriggered: root.refreshStatus()
  }

  Timer {
    id: postToggleTimer
    interval: 500
    onTriggered: {
      root.refreshStatus()
      if (root.popupOpen && root.wifiOn) root.refreshList(false)
    }
  }

  Process {
    id: statusProc
    command: ["sh", "-c", "r=$(nmcli radio wifi 2>/dev/null); line=$(nmcli -t -f active,ssid,signal dev wifi 2>/dev/null | awk -F: '$1==\"yes\"{print $2 \"\\t\" $3; exit}'); printf '%s\\n%s\\n' \"$r\" \"$line\""]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = text.split("\n")
        root.wifiOn = (lines[0] || "").trim() === "enabled"
        var parts = (lines[1] || "").split("\t")
        root.wifiSsid = (parts[0] || "").trim()
        root.wifiSignal = parseInt(parts[1], 10) || 0
      }
    }
  }

  Process {
    id: savedProc
    command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
    stdout: StdioCollector {
      onStreamFinished: {
        var map = ({})
        var lines = text.split("\n")
        for (var i = 0; i < lines.length; i++) {
          var line = lines[i].trim()
          if (!line) continue
          var idx = line.lastIndexOf(":")
          if (idx > 0 && line.slice(idx + 1).indexOf("wireless") !== -1) map[line.slice(0, idx)] = true
        }
        root.savedConnections = map
      }
    }
  }

  Process {
    id: listProc
    stdout: StdioCollector {
      onStreamFinished: {
        root.wifiScanning = false
        var lines = text.split("\n")
        var bySsid = ({})
        for (var i = 0; i < lines.length; i++) {
          var raw = lines[i]
          if (!raw) continue
          var safe = raw.replace(/\\:/g, "\u0001")
          var parts = safe.split(":")
          if (parts.length < 4) continue
          var active = parts[0] === "yes"
          var ssid = parts[1].replace(/\u0001/g, ":").trim()
          if (!ssid) continue
          var signal = parseInt(parts[2], 10) || 0
          var sec = parts.slice(3).join(":").trim()
          var secured = sec.length > 0 && sec !== "--"
          var existing = bySsid[ssid]
          if (!existing || active || (!existing.active && signal > existing.signal)) {
            bySsid[ssid] = { ssid: ssid, active: active, signal: signal, secured: secured }
          }
          if (active) { root.wifiSsid = ssid; root.wifiSignal = signal }
        }
        var list = []
        for (var k in bySsid) list.push(bySsid[k])
        list.sort(function(a, b) {
          if (a.active !== b.active) return a.active ? -1 : 1
          return b.signal - a.signal
        })
        root.wifiNetworks = list
      }
    }
  }

  Process {
    id: connectProc
    stderr: StdioCollector {
      onStreamFinished: {
        var err = text.trim()
        if (err && root.connectingSsid !== "") root.wifiError = err.split("\n")[0]
      }
    }
    onExited: function(code) {
      if (code === 0) { root.passwordSsid = ""; root.wifiError = "" }
      root.connectingSsid = ""
      root.refreshStatus()
      root.refreshList(false)
    }
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  ShellIpc {
    target: "nomanbinbasheer.macos-wifi"
    function toggle(): void {
      if (root.popupOpen) root.close()
      else { root.refreshStatus(); root.refreshList(false); root.popupOpen = true }
    }
    function close(): void { root.close() }
  }

  // Exact Apple SF Symbols macOS Wi-Fi SVG component (3 prominent thick bars + slash when off)
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"

  component MacWifiIcon: Image {
    id: wifiIcon
    property bool blue: false
    property int signal: 100
    property bool enabled: true
    property bool connected: true

    readonly property int level: !enabled ? -1 : (!connected ? 0 : (signal >= 67 ? 3 : (signal >= 34 ? 2 : 1)))
    source: {
      var suf = blue ? "-blue.svg" : ".svg"
      if (level < 0) return root.sfDir + "wifi-slash" + suf
      return root.sfDir + "wifi-" + level + suf
    }
    fillMode: Image.PreserveAspectFit
    sourceSize: Qt.size(64, 64)
    smooth: true
    mipmap: true
  }

  implicitWidth: Style.space(30)
  implicitHeight: barSize

  Rectangle {
    anchors.centerIn: parent
    width: Style.space(28)
    height: Math.max(Style.space(20), parent.height - Style.space(6))
    radius: height / 2
    color: (root.popupOpen) ? root.pillHover : "transparent"
    border.width: root.popupOpen ? 1 : 0
    border.color: Qt.rgba(1, 1, 1, 0.32)
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    MacWifiIcon {
      anchors.centerIn: parent
      width: Style.space(18)
      height: Style.space(16)
      opacity: root.popupOpen ? 1.0 : 0.90
      blue: false
      enabled: root.wifiOn
      connected: root.wifiSsid !== ""
      signal: root.wifiSignal
    }
  }

  MouseArea {
    id: barMa
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onEntered: if (root.bar && !root.popupOpen) root.bar.showTooltip(root, root.wifiSsid ? (root.wifiSsid + " · " + strings.t("tooltip")) : strings.t("tooltip"))
    onExited: if (root.bar) root.bar.hideTooltip(root)
    onClicked: function(mouse) {
      if (root.bar) root.bar.hideTooltip(root)
      if (mouse.button === Qt.RightButton) {
        root.close()
        if (root.bar) root.bar.run("omarchy-shell omarchy.network toggle 2>/dev/null || omarchy-launch-floating-terminal-with-presentation nmtui")
        return
      }
      if (!root.popupOpen) {
        root.refreshStatus()
        root.refreshList(false)
        root.popupOpen = true
      } else {
        root.close()
      }
    }
  }

  // Real Hyprland-blurred Layer-Shell Liquid Glass Wi-Fi Dropdown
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
      width: Style.space(310)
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
          GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.15) }
          GradientStop { position: 0.28; color: Qt.rgba(1, 1, 1, 0.03) }
          GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.08) }
        }
      }

      Canvas {
        id: wifiRim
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
        Keys.onEscapePressed: {
          if (root.passwordSsid !== "") root.passwordSsid = ""
          else root.close()
        }
      }

      Column {
        id: col
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(14)
        spacing: Style.space(10)

        RowLayout {
          width: parent.width
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: strings.t("wifi")
            color: root.primaryText
            font.family: root.uiFont
            font.pixelSize: Style.space(14)
            font.weight: Font.DemiBold
            Layout.fillWidth: true
          }

          Rectangle {
            visible: root.wifiOn
            width: Style.space(26); height: Style.space(26); radius: width / 2
            color: scanMa.containsMouse ? root.glassTileHover : root.glassTile
            Image {
              anchors.centerIn: parent
              width: Style.space(13); height: Style.space(13)
              source: root.sfDir + "arrow-clockwise.svg"
              sourceSize: Qt.size(42, 42); fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true
              opacity: root.wifiScanning ? 0.45 : 0.88
            }
            MouseArea { id: scanMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refreshList(true) }
          }

          // macOS Pill Switch
          Rectangle {
            width: Style.space(40); height: Style.space(22); radius: height / 2
            color: root.wifiOn ? root.appleBlue : (root.isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.16))
            Behavior on color { ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
            Rectangle {
              x: root.wifiOn ? parent.width - width - 2 : 2
              anchors.verticalCenter: parent.verticalCenter
              width: parent.height - 4; height: parent.height - 4; radius: width / 2; color: "#FFFFFF"
              Behavior on x { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
            }
            MouseArea {
              anchors.fill: parent; cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (!root.bar) return
                var next = root.wifiOn ? "off" : "on"
                root.wifiOn = !root.wifiOn
                root.bar.run("nmcli radio wifi " + next)
                postToggleTimer.restart()
              }
            }
          }
        }

        // Inline Password Prompt
        Rectangle {
          visible: root.passwordSsid !== ""
          width: parent.width
          implicitHeight: visible ? passCol.implicitHeight + Style.space(20) : 0
          radius: Style.space(12)
          color: root.glassTile
          border.width: 1
          border.color: Qt.rgba(root.appleBlue.r, root.appleBlue.g, root.appleBlue.b, 0.65)

          Column {
            id: passCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(10)
            spacing: Style.space(8)

            Text { textFormat: Text.PlainText; text: root.passwordSsid; color: root.primaryText; font.family: root.uiFont; font.pixelSize: Style.space(12.5); font.weight: Font.DemiBold }

            Rectangle {
              width: parent.width; height: Style.space(32); radius: Style.space(8)
              color: root.isDark ? Qt.rgba(0, 0, 0, 0.35) : Qt.rgba(0, 0, 0, 0.06)
              border.width: 1; border.color: passInput.activeFocus ? root.appleBlue : root.glassBorder

              TextInput {
                id: passInput
                anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(30)
                verticalAlignment: TextInput.AlignVCenter
                echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                color: root.primaryText
                selectionColor: Qt.rgba(root.appleBlue.r, root.appleBlue.g, root.appleBlue.b, 0.4)
                font.family: root.uiFont; font.pixelSize: Style.space(12.5); clip: true
                onAccepted: root.submitPassword()
                Keys.onEscapePressed: root.passwordSsid = ""

                Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: passInput.text.length === 0; textFormat: Text.PlainText; text: strings.t("passwordPlaceholder"); color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(12) }
              }

              Text {
                anchors.right: parent.right; anchors.rightMargin: Style.space(8); anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText; text: root.showPassword ? "󰈉" : "󰈈"; color: root.secondaryText; font.family: Style.font.family; font.pixelSize: Style.space(13)
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.showPassword = !root.showPassword }
              }
            }

            Text { visible: root.wifiError !== ""; width: parent.width; textFormat: Text.PlainText; text: root.wifiError; color: root.appleRed; wrapMode: Text.Wrap; font.family: root.uiFont; font.pixelSize: Style.space(11) }

            RowLayout {
              width: parent.width
              Item { Layout.fillWidth: true }
              Rectangle {
                implicitWidth: cTxt.implicitWidth + Style.space(18); implicitHeight: Style.space(26); radius: Style.space(7)
                color: cMa.containsMouse ? root.glassTileHover : root.inactiveCircle
                Text { id: cTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: strings.t("cancel"); color: root.primaryText; font.family: root.uiFont; font.pixelSize: Style.space(12) }
                MouseArea { id: cMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.passwordSsid = "" }
              }
              Rectangle {
                implicitWidth: jTxt.implicitWidth + Style.space(22); implicitHeight: Style.space(26); radius: Style.space(7); color: root.appleBlue
                Text { id: jTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: strings.t("join"); color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(12); font.weight: Font.DemiBold }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.submitPassword() }
              }
            }
          }
        }

        Text {
          visible: !root.wifiOn
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          topPadding: Style.space(8)
          bottomPadding: Style.space(8)
          textFormat: Text.PlainText
          text: strings.t("wifiOff")
          color: root.secondaryText
          font.family: root.uiFont
          font.pixelSize: Style.space(12.5)
        }

        Flickable {
          visible: root.wifiOn
          width: parent.width
          height: Math.min(Style.space(260), Math.max(Style.space(44), netListCol.implicitHeight))
          contentWidth: width
          contentHeight: netListCol.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          Column {
            id: netListCol
            width: parent.width
            spacing: Style.space(4)

            Repeater {
              model: root.wifiNetworks

              Rectangle {
                required property var modelData
                readonly property bool isConnecting: root.connectingSsid === modelData.ssid
                width: parent.width
                height: Style.space(40)
                radius: Style.space(10)
                color: modelData.active
                  ? Qt.rgba(1, 1, 1, 0.18)
                  : (netMa.containsMouse ? root.glassTileHover : root.glassTile)
                border.width: modelData.active ? 1 : 0
                border.color: Qt.rgba(1, 1, 1, 0.30)

                RowLayout {
                  anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10); spacing: Style.space(9)

                  Rectangle {
                    width: Style.space(28); height: Style.space(28); radius: width / 2
                    color: modelData.active ? "#FFFFFF" : root.inactiveCircle
                    MacWifiIcon {
                      anchors.centerIn: parent
                      width: Style.space(16)
                      height: Style.space(14)
                      blue: modelData.active
                      enabled: true
                      connected: true
                      signal: modelData.signal
                    }
                  }

                  Column {
                    Layout.fillWidth: true
                    spacing: 1
                    Text { width: parent.width; textFormat: Text.PlainText; text: modelData.ssid; elide: Text.ElideRight; color: root.primaryText; font.family: root.uiFont; font.pixelSize: Style.space(12.5); font.weight: modelData.active ? Font.DemiBold : Font.Medium }
                    Text { visible: modelData.active || isConnecting; textFormat: Text.PlainText; text: isConnecting ? strings.t("connecting") : strings.t("connected"); color: modelData.active ? root.appleBlue : root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(10) }
                  }

                  Image {
                    visible: modelData.secured && !modelData.active
                    Layout.preferredWidth: Style.space(12)
                    Layout.preferredHeight: Style.space(12)
                    source: root.sfDir + "lock-fill.svg"
                    sourceSize: Qt.size(48, 48); fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true
                    opacity: 0.72
                  }

                  Rectangle {
                    visible: modelData.active
                    implicitWidth: dTxt.implicitWidth + Style.space(12); implicitHeight: Style.space(22); radius: Style.space(6)
                    color: dMa.containsMouse ? root.glassTileHover : root.inactiveCircle
                    Text { id: dTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: strings.t("disconnect"); color: root.primaryText; font.family: root.uiFont; font.pixelSize: Style.space(10.5) }
                    MouseArea { id: dMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.disconnectWifi(modelData.ssid) }
                  }
                }

                MouseArea {
                  id: netMa; anchors.fill: parent; enabled: !modelData.active; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                  onClicked: root.connectWifi(modelData)
                }
              }
            }

            Text {
              visible: root.wifiNetworks.length === 0
              width: parent.width; horizontalAlignment: Text.AlignHCenter; topPadding: Style.space(12)
              textFormat: Text.PlainText; text: root.wifiScanning ? strings.t("connecting") : strings.t("noNetworks")
              color: root.secondaryText; font.family: root.uiFont; font.pixelSize: Style.space(12)
            }
          }
        }

        Rectangle { width: parent.width; height: 1; color: root.glassBorder; opacity: 0.7 }

        // Omarchy's network tools, kept from its network panel.
        Rectangle {
          width: parent.width; height: Style.space(30); radius: Style.space(8)
          color: wifiQrMa.containsMouse ? root.glassTileHover : "transparent"
          Text { anchors.left: parent.left; anchors.leftMargin: Style.space(6); anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: "Share Network with QR Code…"; color: root.primaryText; opacity: 0.9; font.family: root.uiFont; font.pixelSize: Style.space(12) }
          MouseArea { id: wifiQrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); if (root.bar) root.bar.run("omarchy-shell shell summon omarchy.wifiqr '{}'") } }
        }
        Rectangle {
          width: parent.width; height: Style.space(30); radius: Style.space(8)
          color: wifiSpeedMa.containsMouse ? root.glassTileHover : "transparent"
          Text { anchors.left: parent.left; anchors.leftMargin: Style.space(6); anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: "Run Speed Test…"; color: root.primaryText; opacity: 0.9; font.family: root.uiFont; font.pixelSize: Style.space(12) }
          MouseArea { id: wifiSpeedMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); if (root.bar) root.bar.run("omarchy-shell shell summon omarchy.speedtest '{}'") } }
        }
        Rectangle {
          width: parent.width; height: Style.space(30); radius: Style.space(8)
          color: wsMa.containsMouse ? root.glassTileHover : "transparent"
          Text { anchors.left: parent.left; anchors.leftMargin: Style.space(6); anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: strings.t("wifiSettings"); color: root.primaryText; opacity: 0.9; font.family: root.uiFont; font.pixelSize: Style.space(12) }
          MouseArea { id: wsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); if (root.bar) root.bar.run("omarchy-shell omarchy.network toggle 2>/dev/null || omarchy-launch-floating-terminal-with-presentation nmtui") } }
        }
      }
    }
  }
}
