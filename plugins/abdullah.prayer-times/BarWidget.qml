import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "abdullah.prayer-times"

  property string city: ""
  property string savedCity: ""
  property string savedCountry: ""
  property var location: null
  property var days: []
  property string loadedDay: ""
  property string errorText: ""
  property date now: new Date()
  readonly property var utcOffset: location && location.timezone ? location.timezone.offset : undefined
  readonly property var display: Model.display(days, now, city, errorText, utcOffset)
  property bool opened: false
  property bool editingLocation: false
  property bool savingLocation: false
  property string locationError: ""
  property var locationSuggestions: []
  property int suggestionIndex: 0
  property string geocodePendingQuery: ""
  property string geocodeActiveQuery: ""
  readonly property string openMeteoUserAgent: "omarchy-shell (+https://github.com/omacom/omarchy)"

  // macOS 26 Tahoe Liquid Glass design tokens
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"
  readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
  readonly property string fontDir: "file://" + dataHome + "/macos-airpods/fonts/"
  readonly property string fontPath: dataHome + "/macos-airpods/fonts/"
  property bool fontsPresent: false
  Process {
    command: ["test", "-r", root.fontPath + "SF-Pro-Text-Regular.otf", "-a", "-r", root.fontPath + "SF-Pro-Text-Semibold.otf"]
    running: true
    onExited: function(code) { root.fontsPresent = code === 0 }
  }
  FontLoader { id: sfText; source: root.fontsPresent ? root.fontDir + "SF-Pro-Text-Regular.otf" : "" }
  FontLoader { id: sfTextSemibold; source: root.fontsPresent ? root.fontDir + "SF-Pro-Text-Semibold.otf" : "" }
  readonly property bool sfReady: sfText.status === FontLoader.Ready && sfTextSemibold.status === FontLoader.Ready
  readonly property string uiFont: sfReady ? sfText.name : (Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans")
  readonly property color barFg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property bool fgIsLight: (barFg.r * 0.299 + barFg.g * 0.587 + barFg.b * 0.114) >= 0.5
  readonly property color barInk: fgIsLight ? "#FFFFFF" : "#000000"
  readonly property color appleBlue: "#0A84FF"
  readonly property color appleGreen: "#30D158"
  readonly property color appleTeal: "#00C7BE"
  readonly property color appleAmber: "#FF9F0A"
  readonly property color appleGold: "#FFB800"
  readonly property color appleOrange: "#FF7A00"
  readonly property color appleCoral: "#FF5E3A"
  readonly property color appleIndigo: "#5E5CE6"
  readonly property color appleNight: "#3A66D6"
  readonly property color textPrimary: "#FFFFFF"
  readonly property color textSecondary: Qt.rgba(1, 1, 1, 0.78)
  readonly property color textMuted: Qt.rgba(1, 1, 1, 0.54)
  readonly property color glassFill: Qt.rgba(0.11, 0.16, 0.24, 0.62)
  readonly property color glassFillHover: Qt.rgba(0.17, 0.23, 0.33, 0.72)
  readonly property color barPillHover: Qt.rgba(1, 1, 1, 0.14)
  readonly property color barPillActive: Qt.rgba(1, 1, 1, 0.22)

  function prayerIcon(name) {
    switch (String(name || "")) {
      case "Fajr": return "moon-stars-fill"
      case "Sunrise": return "sunrise-fill"
      case "Dhuhr": return "sun-max-fill"
      case "Asr": return "sun-haze-fill"
      case "Maghrib": return "sunset-fill"
      case "Isha": return "moon-fill"
      default: return "clock-fill"
    }
  }

  function prayerColor(name) {
    switch (String(name || "")) {
      case "Fajr": return appleIndigo
      case "Sunrise": return appleAmber
      case "Dhuhr": return appleGold
      case "Asr": return appleOrange
      case "Maghrib": return appleCoral
      case "Isha": return appleNight
      default: return appleBlue
    }
  }

  function open() {
    popup.refreshAnchor()
    opened = true
  }
  function close() {
    if (editingLocation) cancelEditingLocation()
    opened = false
  }
  function togglePanel() { if (opened) close(); else open() }

  function scriptPath() {
    return decodeURIComponent(Qt.resolvedUrl("calendar.py").toString().replace(/^file:\/\//, ""))
  }

  function startEditingLocation() {
    editingLocation = true
    savingLocation = false
    locationError = ""
    locationSuggestions = []
    suggestionIndex = 0
    Qt.callLater(function() {
      locationField.text = root.savedCity || ""
      locationField.selectAll()
      locationField.forceActiveFocus()
    })
  }

  function cancelEditingLocation() {
    editingLocation = false
    savingLocation = false
    locationError = ""
    locationSuggestions = []
    suggestionIndex = 0
    geocodeDebounce.stop()
    Qt.callLater(function() { if (root.opened && keys) keys.forceActiveFocus() })
  }

  function requestGeocode() {
    var query = locationField.text.trim()
    if (query.length < 2) { locationSuggestions = []; return }
    geocodePendingQuery = query
    if (!geocodeProc.running) startGeocode()
  }

  function startGeocode() {
    geocodeActiveQuery = geocodePendingQuery
    geocodeProc.command = ["curl", "-fsS", "--max-time", "5", "--max-filesize", "262144",
      "-A", root.openMeteoUserAgent,
      "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(geocodeActiveQuery) + "&count=5&language=en&format=json"]
    geocodeProc.running = true
  }

  function applyLocation(choice) {
    if (!choice || !choice.name) return
    var args = ["python3", scriptPath(), "--city", choice.name]
    if (choice.country) args = args.concat(["--country", choice.country])
    if (choice.latitude !== null && choice.latitude !== undefined
        && choice.longitude !== null && choice.longitude !== undefined) {
      args = args.concat(["--latitude", String(choice.latitude), "--longitude", String(choice.longitude)])
    }
    if (choice.timezone) args = args.concat(["--zone", choice.timezone])
    savingLocation = true
    locationError = ""
    geocodeDebounce.stop()
    if (calendarProc.running) calendarProc.running = false
    calendarProc.command = args
    calendarProc.running = true
  }

  function commitLocation() {
    var choice = Model.locationCommit(locationField.text, locationSuggestions, suggestionIndex)
    if (!choice) { cancelEditingLocation(); return }
    if ((choice.latitude === null || choice.latitude === undefined) && !choice.country) {
      locationError = "Pick a city from the list or enter City, Country"
      return
    }
    applyLocation(choice)
  }

  function detectLocation() {
    savingLocation = true
    locationError = ""
    geocodeDebounce.stop()
    if (calendarProc.running) calendarProc.running = false
    calendarProc.command = ["python3", scriptPath(), "--detect"]
    calendarProc.running = true
  }

  onOpenedChanged: {
    if (!root.bar) return
    if (opened) {
      root.bar.requestPopout(popupOwner)
      Qt.callLater(function() { keys.forceActiveFocus() })
    } else if (root.bar.activePopout === popupOwner) {
      root.bar.releasePopout(popupOwner)
    }
  }

  // Offline engine: calendar.py prints the saved city, this month's cached
  // timetable (downloaded once per month) and the UTC offset. `force` re-downloads.
  function refresh(force) {
    if (calendarProc.running) return
    calendarProc.command = ["python3", scriptPath()].concat(force === true ? ["--refresh"] : [])
    calendarProc.running = true
  }

  Component.onCompleted: refresh()

  QtObject {
    id: popupOwner
    function close() { root.close() }
  }

  IpcHandler {
    target: "abdullah.prayer-times"
    function open(): void { root.open() }
    function show(): void { root.open() }
    function close(): void { root.close() }
    function hide(): void { root.close() }
    function toggle(): void { root.togglePanel() }
  }

  SystemClock {
    precision: SystemClock.Minutes
    onDateChanged: {
      root.now = date
      if (root.loadedDay !== Model.dayKey(date, root.utcOffset) && !root.errorText) root.refresh()
    }
  }

  Timer {
    interval: 900000
    running: true
    repeat: true
    onTriggered: root.refresh()
  }

  Process {
    id: calendarProc
    onExited: function(exitCode) {
      if (exitCode !== 0 && root.savingLocation) {
        root.savingLocation = false
        if (!root.locationError) root.locationError = "Unable to update location. Try again."
      }
    }
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var result = JSON.parse(text)
          if (result.city && result.city !== root.city) root.days = []
          root.city = result.city || ""
          root.savedCity = result.savedCity || ""
          root.savedCountry = result.savedCountry || ""
          root.location = { timezone: { offset: Number(result.offset) || 0 } }
          root.days = Array.isArray(result.days) ? result.days : []
          root.loadedDay = Model.dayKey(root.now, root.utcOffset)
          // "· showing saved times" is informational; only block when nothing is cached.
          root.errorText = root.days.length ? "" : (result.error || "No saved timetable yet. Click refresh while online.")
          if (root.savingLocation) {
            root.savingLocation = false
            if (result.error) root.locationError = String(result.error)
            else root.cancelEditingLocation()
          }
        } catch (error) {
          root.errorText = "Unable to read prayer times. Click refresh to retry."
          if (root.savingLocation) {
            root.savingLocation = false
            root.locationError = "Unable to update location. Try again."
          }
        }
      }
    }
  }

  Process {
    id: geocodeProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.locationSuggestions = root.editingLocation ? Model.parseGeocodingResults(text) : []
        root.suggestionIndex = 0
        if (root.editingLocation && root.geocodePendingQuery !== root.geocodeActiveQuery)
          Qt.callLater(root.startGeocode)
      }
    }
  }

  Timer { id: geocodeDebounce; interval: 280; onTriggered: root.requestGeocode() }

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

  // ==================== TOP BAR PRAYER PILL (macOS 26 TAHOE) ====================
  implicitWidth: barPillContent.implicitWidth + Style.space(18)
  implicitHeight: bar ? bar.barSize : Style.space(28)

  Item {
    id: button
    anchors.fill: parent

    Rectangle {
      anchors.centerIn: parent
      width: parent.width - Style.space(4)
      height: Math.max(Style.space(20), parent.height - Style.space(6))
      radius: height / 2
      color: root.opened ? root.barPillActive : "transparent"
      border.width: root.opened ? 1 : 0
      border.color: Qt.rgba(1, 1, 1, 0.32)
      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Row {
        id: barPillContent
        anchors.centerIn: parent
        spacing: Style.space(5)

        SfIcon {
          anchors.verticalCenter: parent.verticalCenter
          iconSize: Style.space(12)
          icon: "moon-stars-fill"
          opacity: 1.0
        }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.display.text
          color: root.barInk
          font.family: root.uiFont
          font.pixelSize: Style.space(12.5)
          font.weight: root.sfReady ? Font.DemiBold : Font.Medium
          renderType: Text.NativeRendering
        }
      }
    }

    MouseArea {
      id: barMa
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.togglePanel()
    }
  }

  // ==================== FLOATING MACOS 26 TAHOE PRAYER TIMES ====================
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

    property real anchorCenterX: popup.width - Style.space(320)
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

    Item {
      id: container
      width: popup.cardWidth
      height: content.implicitHeight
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

      // Absorb clicks on the glass cards so clicking near a control does not dismiss the popup.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      }

      PanelKeyCatcher {
        id: keys
        anchors.fill: parent
        blocked: root.editingLocation
        onCloseRequested: root.close()

        Column {
          id: content
          width: parent.width
          spacing: Style.space(10)

          // ==================== CARD 1: HERO LIQUID GLASS CAPSULE ====================
          LiquidGlassTile {
            width: parent.width
            implicitHeight: heroInner.implicitHeight + Style.space(28)
            radius: Style.space(24)

            Column {
              id: heroInner
              anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
              anchors.margins: Style.space(14)
              spacing: Style.space(10)

              Item {
                width: parent.width
                implicitHeight: Math.max(Style.space(46), headerCol.implicitHeight)

                // Solid white Tahoe circular badge with Emerald Crescent & Star
                Rectangle {
                  id: heroBadge
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(42); height: width; radius: width / 2
                  color: "#FFFFFF"
                  SfIcon {
                    anchors.centerIn: parent
                    iconSize: Style.space(24)
                    icon: "prayer-emerald"
                  }
                }

                Column {
                  id: headerCol
                  anchors.left: heroBadge.right; anchors.leftMargin: Style.space(12)
                  anchors.right: refreshBtn.left; anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(4)

                  Row {
                    spacing: Style.space(7)
                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: "Prayer Times"
                      color: root.textPrimary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(16)
                      font.weight: Font.DemiBold
                      font.letterSpacing: -0.25
                    }
                    Rectangle {
                      anchors.verticalCenter: parent.verticalCenter
                      width: madhabTxt.implicitWidth + Style.space(12)
                      height: Style.space(19)
                      radius: height / 2
                      color: Qt.rgba(1, 1, 1, 0.13)
                      border.width: 1
                      border.color: Qt.rgba(1, 1, 1, 0.20)
                      Text {
                        id: madhabTxt
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "Hanafi"
                        color: Qt.rgba(1, 1, 1, 0.88)
                        font.family: root.uiFont
                        font.pixelSize: Style.space(10.5)
                        font.weight: Font.DemiBold
                      }
                    }
                  }

                  // Clickable frosted location pill (opens inline city picker)
                  Rectangle {
                    id: locPill
                    width: Math.min(headerCol.width, locRow.implicitWidth + Style.space(16))
                    height: Style.space(24)
                    radius: height / 2
                    color: (locMa.containsMouse || root.editingLocation) ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.10)
                    border.width: 1
                    border.color: (locMa.containsMouse || root.editingLocation) ? Qt.rgba(1, 1, 1, 0.34) : Qt.rgba(1, 1, 1, 0.18)
                    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

                    Row {
                      id: locRow
                      anchors.centerIn: parent
                      spacing: Style.space(5)
                      SfIcon { anchors.verticalCenter: parent.verticalCenter; iconSize: Style.space(10.5); icon: "location-fill"; opacity: 0.85 }
                      Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, Math.max(Style.space(80), headerCol.width - Style.space(44)))
                        textFormat: Text.PlainText
                        text: (root.city || "Detecting city…") + " · " + (root.display.date || Qt.formatDate(root.now, "d MMM yyyy"))
                        color: root.textPrimary
                        font.family: root.uiFont
                        font.pixelSize: Style.space(11.5)
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                      }
                      SfIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconSize: Style.space(10)
                        icon: "pencil"
                        opacity: (locMa.containsMouse || root.editingLocation) ? 1.0 : 0.78
                        Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                      }
                    }

                    MouseArea {
                      id: locMa
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        if (root.editingLocation) root.cancelEditingLocation()
                        else root.startEditingLocation()
                      }
                    }
                  }
                }

                // Circular Liquid Glass Refresh Button
                Rectangle {
                  id: refreshBtn
                  readonly property bool busy: calendarProc.running
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(34); height: width; radius: width / 2
                  color: refMa.pressed ? Qt.rgba(1, 1, 1, 0.30) : (refMa.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.13))
                  border.width: 1
                  border.color: Qt.rgba(1, 1, 1, 0.24)
                  scale: refMa.pressed ? 0.92 : 1.0
                  Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                  Behavior on scale { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }

                  SfIcon {
                    anchors.centerIn: parent
                    iconSize: Style.space(15)
                    icon: "arrow-clockwise"
                    RotationAnimator on rotation {
                      running: refreshBtn.busy
                      from: 0; to: 360
                      duration: Style.duration(900)
                      loops: Animation.Infinite
                    }
                  }

                  MouseArea {
                    id: refMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.refresh(true)
                  }
                }
              }

              // Inline macOS Glass City Search Field
              Rectangle {
                visible: root.editingLocation
                width: parent.width
                height: Style.space(34)
                radius: height / 2
                color: Qt.rgba(0, 0, 0, 0.30)
                border.width: 1.5
                border.color: locationField.activeFocus ? root.appleBlue : Qt.rgba(1, 1, 1, 0.24)

                TextInput {
                  id: locationField
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(14)
                  anchors.rightMargin: Style.space(58)
                  verticalAlignment: TextInput.AlignVCenter
                  enabled: !root.savingLocation
                  color: "#FFFFFF"
                  selectionColor: root.appleBlue
                  font.family: root.uiFont
                  font.pixelSize: Style.space(13)
                  font.weight: Font.Medium
                  clip: true
                  onTextChanged: {
                    root.locationError = ""
                    if (root.editingLocation && !root.savingLocation) geocodeDebounce.restart()
                  }

                  Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: locationField.text.length === 0
                    textFormat: Text.PlainText
                    text: "Search city (e.g. Lahore)…"
                    color: Qt.rgba(1, 1, 1, 0.45)
                    font.family: root.uiFont
                    font.pixelSize: Style.space(12.5)
                  }

                  Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Escape) { root.cancelEditingLocation(); event.accepted = true }
                    else if (event.key === Qt.Key_Down) { if (root.suggestionIndex < root.locationSuggestions.length - 1) root.suggestionIndex++; event.accepted = true }
                    else if (event.key === Qt.Key_Up) { if (root.suggestionIndex > 0) root.suggestionIndex--; event.accepted = true }
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.commitLocation(); event.accepted = true }
                  }
                }

                Row {
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(6)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(4)

                  Rectangle {
                    visible: !root.savingLocation
                    width: Style.space(22); height: width; radius: width / 2
                    color: autoMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.12)
                    SfIcon { anchors.centerIn: parent; iconSize: Style.space(11); icon: "location-fill" }
                    MouseArea { id: autoMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.detectLocation() }
                  }

                  Rectangle {
                    visible: !root.savingLocation
                    width: Style.space(22); height: width; radius: width / 2
                    color: cancelMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.12)
                    SfIcon { anchors.centerIn: parent; iconSize: Style.space(10); icon: "xmark" }
                    MouseArea { id: cancelMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.cancelEditingLocation() }
                  }
                }
              }

              Text {
                visible: root.editingLocation && root.locationError !== ""
                width: parent.width
                leftPadding: Style.space(6)
                textFormat: Text.PlainText
                text: root.locationError
                color: root.appleAmber
                font.family: root.uiFont
                font.pixelSize: Style.space(11.5)
                wrapMode: Text.WordWrap
              }

              // Geocoding autocomplete dropdown
              Column {
                visible: root.editingLocation && !root.savingLocation && root.locationSuggestions.length > 0
                width: parent.width
                spacing: Style.space(3)

                Repeater {
                  model: root.locationSuggestions

                  Rectangle {
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: Style.space(34)
                    radius: Style.space(10)
                    color: index === root.suggestionIndex ? Qt.rgba(10 / 255, 132 / 255, 1, 0.35) : Qt.rgba(1, 1, 1, 0.06)

                    RowLayout {
                      anchors.fill: parent
                      anchors.leftMargin: Style.space(12); anchors.rightMargin: Style.space(12)
                      spacing: Style.space(6)
                      Text {
                        textFormat: Text.PlainText
                        text: modelData.name
                        color: "#FFFFFF"
                        font.family: root.uiFont
                        font.pixelSize: Style.space(13)
                        font.weight: Font.DemiBold
                      }
                      Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        visible: text !== ""
                        text: modelData.description
                        color: root.textSecondary
                        font.family: root.uiFont
                        font.pixelSize: Style.space(12)
                        elide: Text.ElideRight
                      }
                    }

                    MouseArea {
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onPositionChanged: root.suggestionIndex = index
                      onClicked: root.applyLocation(modelData)
                    }
                  }
                }
              }
            }
          }

          // ==================== CARD 2: DAILY PRAYER TIMETABLE ====================
          LiquidGlassTile {
            width: parent.width
            implicitHeight: rowsCol.implicitHeight + Style.space(14)
            radius: Style.space(22)

            Column {
              id: rowsCol
              anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
              anchors.topMargin: Style.space(7); anchors.bottomMargin: Style.space(7)
              spacing: 0

              Repeater {
                model: root.display.rows

                Item {
                  id: pRow
                  required property var modelData
                  required property int index
                  readonly property bool upcoming: modelData.name === root.display.next
                  readonly property bool isSunrise: modelData.name === "Sunrise"
                  width: rowsCol.width
                  height: Style.space(46)

                  // Classic macOS HIG inset hairline
                  Rectangle {
                    visible: pRow.index > 0 && !pRow.upcoming
                    anchors.top: parent.top
                    anchors.left: parent.left; anchors.leftMargin: Style.space(54)
                    anchors.right: parent.right; anchors.rightMargin: Style.space(14)
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.09)
                  }

                  // Luminous frosted pill highlight for the upcoming prayer
                  Rectangle {
                    visible: pRow.upcoming
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(7); anchors.rightMargin: Style.space(7)
                    anchors.topMargin: Style.space(2); anchors.bottomMargin: Style.space(2)
                    radius: Style.space(15)
                    color: Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.16)
                    border.width: 1
                    border.color: Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.42)
                  }

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(15); anchors.rightMargin: Style.space(15)
                    spacing: Style.space(11)
                    opacity: pRow.isSunrise ? 0.72 : 1.0

                    // Sky-colored circular Apple SF Symbol badge for each time of day
                    Rectangle {
                      Layout.preferredWidth: Style.space(28); Layout.preferredHeight: Style.space(28)
                      radius: Style.space(14)
                      color: root.prayerColor(pRow.modelData.name)
                      SfIcon {
                        anchors.centerIn: parent
                        iconSize: Style.space(14)
                        icon: root.prayerIcon(pRow.modelData.name)
                      }
                    }

                    Text {
                      textFormat: Text.PlainText
                      text: pRow.modelData.name
                      color: root.textPrimary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(14)
                      font.weight: pRow.upcoming ? Font.DemiBold : Font.Medium
                    }

                    Rectangle {
                      visible: pRow.upcoming
                      Layout.preferredWidth: nextTxt.implicitWidth + Style.space(12)
                      Layout.preferredHeight: Style.space(19)
                      radius: Layout.preferredHeight / 2
                      color: Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.24)
                      border.width: 1
                      border.color: Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.50)
                      Text {
                        id: nextTxt
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "Next"
                        color: root.appleGreen
                        font.family: root.uiFont
                        font.pixelSize: Style.space(10.5)
                        font.weight: Font.DemiBold
                      }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                      textFormat: Text.PlainText
                      text: pRow.modelData.time
                      color: pRow.upcoming ? root.appleGreen : root.textPrimary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(14)
                      font.weight: Font.DemiBold
                    }
                  }
                }
              }

              Text {
                visible: root.errorText !== "" || !root.display.rows.length
                width: parent.width - Style.space(28)
                x: Style.space(14)
                topPadding: Style.space(10); bottomPadding: Style.space(10)
                textFormat: Text.PlainText
                text: root.errorText || "Loading prayer times…"
                wrapMode: Text.WordWrap
                color: root.textSecondary
                font.family: root.uiFont
                font.pixelSize: Style.space(12.5)
              }
            }
          }

          // ==================== CARD 3: METHOD & DISCLAIMER FOOTER PILL ====================
          LiquidGlassTile {
            width: parent.width
            implicitHeight: footTxt.implicitHeight + Style.space(20)
            radius: Style.space(18)

            Text {
              id: footTxt
              anchors.left: parent.left; anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(14); anchors.rightMargin: Style.space(14)
              textFormat: Text.PlainText
              text: "Saved location · works offline · Karachi method (Hanafi)\nPrayer start times, not mosque jamaat times."
              color: root.textMuted
              font.family: root.uiFont
              font.pixelSize: Style.space(11)
              font.weight: Font.Medium
              lineHeight: 1.35
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
            }
          }
        }
      }
    }
  }
}
