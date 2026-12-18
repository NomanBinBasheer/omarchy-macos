import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "nomanbinbasheer.macos-weather"
  ipcTarget: "omarchy.weather"
  manageIpc: false

  property var anchorItem: null
  property bool openedFromHotkey: false
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root
  readonly property string openMeteoUserAgent: "omarchy-shell (+https://github.com/omacom/omarchy)"

  // macOS 26 Tahoe Liquid Glass design tokens
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"
  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color appleBlue: "#0A84FF"
  readonly property color appleCyan: "#64D2FF"
  readonly property color appleAmber: "#FF9F0A"
  readonly property color appleYellow: "#FFD60A"
  readonly property color textPrimary: "#FFFFFF"
  readonly property color textSecondary: Qt.rgba(1, 1, 1, 0.78)
  readonly property color textMuted: Qt.rgba(1, 1, 1, 0.56)
  readonly property color glassFill: Qt.rgba(0.11, 0.16, 0.24, 0.62)
  readonly property color glassFillHover: Qt.rgba(0.17, 0.23, 0.33, 0.72)

  function open() {
    openedFromHotkey = false
    root.controller.show()
    locationFile.reload()
    root.refresh()
  }

  function openFromHotkey() {
    openedFromHotkey = true
    root.controller.show()
    locationFile.reload()
    root.refresh()
  }

  function close() {
    if (root.editingLocation) root.cancelEditingLocation()
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.openFromHotkey()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  onOpenedChanged: {
    if (root.bar) {
      if (opened) root.bar.requestPopout(root.barIdentity)
      else if (root.bar.activePopout === root.barIdentity) root.bar.releasePopout(root.barIdentity)
    }
    if (opened) {
      popup.refreshAnchor()
      Qt.callLater(function() { if (keyCatcher) keyCatcher.forceActiveFocus() })
    }
  }

  // Weather data state (100% preserved from omarchy.weather)
  property var report: null
  property string reportQuery: ""
  property string forecastRequestQuery: ""
  property var dailyForecastReport: null
  property var configuredLocationState: ({ name: "", latitude: null, longitude: null, country: "" })
  readonly property string configuredLocation: configuredLocationState.name
  property var detectedLocationState: ({ name: "", latitude: null, longitude: null, country: "" })
  property bool detectingLocation: false
  readonly property bool autoLocation: Model.isAutoLocation(configuredLocationState)
  onAutoLocationChanged: if (autoLocation) detectLocation()

  readonly property var locationState: Model.effectiveLocation(configuredLocationState, detectedLocationState)
  readonly property string locationQuery: Model.wttrLocationQuery(locationState.name, locationState.latitude, locationState.longitude)

  onLocationQueryChanged: {
    if (savingLocation) savingLocationQueryStarted = true
    forecastRetries = 0
    dailyForecastRetries = 0
    forecastProc.running = false
    dailyForecastProc.running = false
    Qt.callLater(refresh)
  }

  property FileView locationFile: FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/settings/weather.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.configuredLocationState = Model.parseLocationFile(text())
    onLoadFailed: root.configuredLocationState = Model.parseLocationFile("")
  }

  Timer {
    interval: 1500
    running: true
    onTriggered: locationFile.reload()
  }

  property int forecastRetries: 0
  property int dailyForecastRetries: 0
  property bool editingLocation: false
  property bool savingLocation: false
  property bool savingLocationQueryStarted: false
  property var locationSuggestions: []
  property int suggestionIndex: 0
  property string geocodePendingQuery: ""
  property string geocodeActiveQuery: ""
  property string label: ""

  readonly property bool hasConfiguredCoordinates: !isNaN(parseFloat(String(configuredLocationState.latitude))) && !isNaN(parseFloat(String(configuredLocationState.longitude)))
  readonly property bool hasCoordinates: !isNaN(parseFloat(String(locationState.latitude))) && !isNaN(parseFloat(String(locationState.longitude)))
  readonly property var openMeteoCurrent: Model.openMeteoCurrentCondition(dailyForecastReport)
  readonly property var current: (hasCoordinates && openMeteoCurrent) ? openMeteoCurrent : ((report && report.current_condition && report.current_condition[0]) ? report.current_condition[0] : openMeteoCurrent)
  readonly property var areaInfo: (report && reportQuery === locationQuery && report.nearest_area && report.nearest_area[0]) ? report.nearest_area[0] : null
  readonly property var forecastDays: buildForecastDays()
  readonly property string reportCountry: areaInfo && areaInfo.country && areaInfo.country[0] ? areaInfo.country[0].value : ""

  readonly property string unitCountry: String(locationState.country || "") || reportCountry
  readonly property string unitLocale: Model.measurementLocale(Quickshell.env("LC_ALL"), Quickshell.env("LC_MEASUREMENT"), Quickshell.env("LANG") || Qt.locale().name)
  readonly property bool useImperial: Model.shouldUseImperial(setting("unit", ""), unitLocale, unitCountry)
  readonly property int refreshMinutes: Math.max(1, parseInt(setting("refreshMinutes", 15), 10) || 15)

  readonly property string reportLocation:  configuredLocation || (autoLocation ? detectedLocationState.name : "") || (areaInfo && areaInfo.areaName && areaInfo.areaName[0] ? areaInfo.areaName[0].value : "")
  readonly property string reportTempNum:   current ? displayNumber(useImperial ? current.temp_F : current.temp_C) : ""
  readonly property string tempUnit:        "°" + (useImperial ? "F" : "C")
  readonly property string reportFeels:     current ? formatTemp(useImperial ? current.FeelsLikeF : current.FeelsLikeC) : ""
  readonly property string reportWind:      current ? (useImperial ? (displayNumber(current.windspeedMiles) + " mph") : (displayNumber(current.windspeedKmph) + " km/h")) : ""
  readonly property string reportHumidity:  current ? (displayNumber(current.humidity) + "%") : ""

  readonly property bool isNight: current && current.isDay !== undefined && Number(current.isDay) === 0

  // Map Open-Meteo / wttr weather codes to Apple Weather multi-color SVGs, monochrome bar SF symbols, and human condition names
  function weatherKindForCurrent(cur) {
    if (!cur) return "cloud"
    var night = cur.isDay !== undefined && Number(cur.isDay) === 0
    if (cur.openMeteoWeatherCode !== undefined && cur.openMeteoWeatherCode !== null)
      return weatherKindForOpenMeteo(cur.openMeteoWeatherCode, night)
    if (cur.weatherCode !== undefined && cur.weatherCode !== null)
      return weatherKindForWttr(cur.weatherCode, night)
    return "cloud"
  }

  function weatherKindForOpenMeteo(code, night) {
    var c = parseInt(String(code || "0"), 10)
    if (c === 0) return night ? "moon" : "sun"
    if (c === 1 || c === 2) return night ? "cloud-moon" : "cloud-sun"
    if (c === 3) return "cloud"
    if (c === 45 || c === 48) return "fog"
    if (c >= 51 && c <= 67) return "rain"
    if (c >= 71 && c <= 77 || c === 85 || c === 86) return "snow"
    if (c >= 80 && c <= 82) return "rain"
    if (c >= 95) return "storm"
    return "cloud"
  }

  function weatherKindForWttr(code, night) {
    var c = parseInt(String(code || "0"), 10)
    if (c === 113) return night ? "moon" : "sun"
    if (c === 116) return night ? "cloud-moon" : "cloud-sun"
    if (c === 119 || c === 122) return "cloud"
    if (c === 143 || c === 248 || c === 260) return "fog"
    if (c === 200 || c === 386 || c === 389 || c === 392 || c === 395) return "storm"
    if (c === 179 || c === 227 || c === 230 || c === 323 || c === 326 || c === 329 || c === 332 || c === 335 || c === 338 || c === 368 || c === 371) return "snow"
    if (c >= 176) return "rain"
    return "cloud"
  }

  function weatherKindForDay(day) {
    if (!day) return "cloud"
    if (day.openMeteoWeatherCode !== undefined && day.openMeteoWeatherCode !== null)
      return weatherKindForOpenMeteo(day.openMeteoWeatherCode, false)
    if (day.hourly && day.hourly.length > 0) {
      var best = day.hourly[0], bestDist = 9999
      for (var i = 0; i < day.hourly.length; i++) {
        var dist = Math.abs(parseInt(String(day.hourly[i].time || "0"), 10) - 1200)
        if (dist < bestDist) { bestDist = dist; best = day.hourly[i] }
      }
      return weatherKindForWttr(best.weatherCode, false)
    }
    return "cloud"
  }

  function conditionLabel(kind) {
    switch (kind) {
      case "sun": return "Clear"
      case "moon": return "Clear Night"
      case "cloud-sun": return "Partly Cloudy"
      case "cloud-moon": return "Partly Cloudy"
      case "cloud": return "Cloudy"
      case "fog": return "Misty"
      case "rain": return "Rain"
      case "storm": return "Thunderstorm"
      case "snow": return "Snow"
      default: return ""
    }
  }

  function barSfForKind(kind) {
    switch (kind) {
      case "sun": return "sun-max-fill"
      case "moon": return "moon-fill"
      case "cloud-sun": return "cloud-sun-fill"
      case "cloud-moon": return "cloud-moon-fill"
      case "fog": return "cloud-fog-fill"
      case "rain": return "cloud-rain-fill"
      case "storm": return "cloud-bolt-rain-fill"
      case "snow": return "cloud-snow-fill"
      default: return "cloud-fill"
    }
  }

  readonly property string currentWeatherKind: weatherKindForCurrent(current)
  readonly property string currentBarSfIcon: barSfForKind(currentWeatherKind)
  readonly property string currentConditionText: conditionLabel(currentWeatherKind)

  // Compute global min/max across forecast days for Apple Weather range bars
  readonly property var forecastRange: {
    var lo = 999, hi = -999
    for (var i = 0; i < forecastDays.length; i++) {
      var d = forecastDays[i]
      var dLo = Number(useImperial ? d.mintempF : d.mintempC)
      var dHi = Number(useImperial ? d.maxtempF : d.maxtempC)
      if (isFinite(dLo) && dLo < lo) lo = dLo
      if (isFinite(dHi) && dHi > hi) hi = dHi
    }
    if (lo > hi) { lo = 0; hi = 30 }
    if (hi - lo < 4) hi = lo + 4
    return { min: lo, max: hi }
  }

  function displayNumber(value) {
    if (value === undefined || value === null || value === "") return ""
    return Commons.I18n.formatNumber(value)
  }

  function refresh() {
    forecastRetries = 0
    dailyForecastRetries = 0
    if (detectingLocation && locationQuery === "") return
    startForecast()
    refreshDailyForecast(null)
  }

  function detectLocation() {
    if (locationProc.running) return
    detectingLocation = true
    locationProc.running = true
  }

  function refreshDailyForecast(sourceReport) {
    if (dailyForecastProc.running) return
    var lat = parseFloat(String(root.locationState.latitude))
    var lon = parseFloat(String(root.locationState.longitude))
    if (isNaN(lat) || isNaN(lon)) {
      var area = sourceReport && sourceReport.nearest_area && sourceReport.nearest_area[0] ? sourceReport.nearest_area[0] : root.areaInfo
      if (!area) return
      lat = parseFloat(String(area.latitude || ""))
      lon = parseFloat(String(area.longitude || ""))
    }
    if (isNaN(lat) || isNaN(lon)) return

    var url = "https://api.open-meteo.com/v1/forecast"
      + "?latitude=" + encodeURIComponent(String(lat))
      + "&longitude=" + encodeURIComponent(String(lon))
      + "&daily=weather_code,temperature_2m_max,temperature_2m_min"
      + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day"
      + "&forecast_days=4"
      + "&timezone=auto"
    dailyForecastProc.command = ["curl", "-fsS", "--max-time", "5", "-A", root.openMeteoUserAgent, url]
    dailyForecastProc.running = true
  }

  function startEditingLocation() {
    editingLocation = true
    savingLocation = false
    savingLocationQueryStarted = false
    locationSuggestions = []
    suggestionIndex = 0
    Qt.callLater(function() {
      locationField.text = root.configuredLocation
      locationField.selectAll()
      locationField.forceActiveFocus()
    })
  }

  function cancelEditingLocation() {
    editingLocation = false
    savingLocation = false
    savingLocationQueryStarted = false
    locationSuggestions = []
    geocodeDebounce.stop()
    Qt.callLater(function() { if (keyCatcher) keyCatcher.forceActiveFocus() })
  }

  function commitLocation() {
    var location = Model.locationCommit(locationField.text, locationSuggestions, suggestionIndex)
    if (location.name === "") { clearLocation(); return }
    savingLocation = true
    savingLocationQueryStarted = false
    configuredLocationState = {
      name: location.name,
      latitude: location.latitude,
      longitude: location.longitude,
      country: location.country || ""
    }
    persistLocation(location.name, location.latitude, location.longitude, location.country)
  }

  function clearLocation() {
    persistLocation("", null, null)
    cancelEditingLocation()
  }

  function pickSuggestion(suggestion) {
    if (!suggestion) return
    savingLocation = true
    savingLocationQueryStarted = false
    configuredLocationState = {
      name: suggestion.name,
      latitude: suggestion.latitude,
      longitude: suggestion.longitude,
      country: suggestion.country || ""
    }
    persistLocation(suggestion.name, suggestion.latitude, suggestion.longitude, suggestion.country)
  }

  function finishSavingLocation() {
    if (savingLocation && savingLocationQueryStarted) cancelEditingLocation()
  }

  function persistLocation(name, latitude, longitude, country) {
    var args = ["omarchy-weather-location"]
    if (name && latitude !== null && longitude !== null)
      args = args.concat(["--set", name, latitude + "," + longitude])
    else if (name)
      args = args.concat(["--set", name])
    else
      args.push("--clear")
    if (name && country) args = args.concat(["--country", country])
    locationSaveProc.command = args
    locationSaveProc.running = true
  }

  function requestGeocode() {
    var query = locationField.text.trim()
    if (query.length < 2) { locationSuggestions = []; return }
    geocodePendingQuery = query
    if (!geocodeProc.running) startGeocode()
  }

  function startGeocode() {
    geocodeActiveQuery = geocodePendingQuery
    geocodeProc.command = ["curl", "-fsS", "--max-time", "5", "-A", root.openMeteoUserAgent,
      "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(geocodeActiveQuery) + "&count=5&language=en&format=json"]
    geocodeProc.running = true
  }

  function buildForecastDays() { return Model.buildForecastDays(report, dailyForecastReport, Qt.formatDate(new Date(), "yyyy-MM-dd")) }
  function formatTemp(value) { return Model.formatTemp(value, useImperial, Commons.I18n.formatNumber) }
  function dayName(dateString) {
    var locale = Qt.locale(Commons.I18n.formatLocale)
    return Model.dayName(dateString, function(date) { return locale.standaloneDayName(date.getDay(), Locale.LongFormat) })
  }
  function bareTempForDay(day, kind) { return Model.bareTempForDay(day, kind, useImperial, Commons.I18n.formatNumber) }

  function startForecast() {
    if (forecastProc.running) return
    forecastRequestQuery = locationQuery
    forecastProc.running = true
  }

  Process {
    id: forecastProc
    command: ["curl", "-fsS", "--max-time", "10", "https://wttr.in/" + root.forecastRequestQuery + "?format=j1"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (root.forecastRequestQuery !== root.locationQuery) { Qt.callLater(root.startForecast); return }
        var raw = String(text || "").trim()
        if (!raw) { root.scheduleForecastRetry(); return }
        try {
          var parsed = JSON.parse(raw)
          root.report = parsed
          root.reportQuery = root.forecastRequestQuery
          if (!root.hasConfiguredCoordinates)
            root.label = Model.provisionalCurrentIcon(parsed.current_condition && parsed.current_condition[0], root.label)
          root.forecastRetries = 0
          if (Model.weatherResponseCompletesSave(root.hasConfiguredCoordinates, "wttr")) root.finishSavingLocation()
          if (!root.hasCoordinates) root.refreshDailyForecast(parsed)
        } catch (e) { root.scheduleForecastRetry() }
      }
    }
  }

  function scheduleForecastRetry() { if (forecastRetries < 3) { forecastRetries++; forecastRetryTimer.restart() } }
  Timer { id: forecastRetryTimer; interval: 2500; onTriggered: root.startForecast() }

  function scheduleDailyForecastRetry() { if (dailyForecastRetries < 3) { dailyForecastRetries++; dailyForecastRetryTimer.restart() } }
  Timer { id: dailyForecastRetryTimer; interval: 2500; onTriggered: root.refreshDailyForecast(null) }

  Process {
    id: dailyForecastProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var raw = String(text || "").trim()
        if (!raw) { root.scheduleDailyForecastRetry(); return }
        try {
          var parsed = JSON.parse(raw)
          var parsedCurrent = Model.openMeteoCurrentCondition(parsed)
          root.dailyForecastReport = parsed
          root.label = Model.currentIcon(parsedCurrent, root.label)
          root.dailyForecastRetries = 0
          if (Model.weatherResponseCompletesSave(root.hasConfiguredCoordinates, "open-meteo")) root.finishSavingLocation()
        } catch (e) { root.scheduleDailyForecastRetry() }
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
        if (root.geocodePendingQuery !== root.geocodeActiveQuery) Qt.callLater(root.startGeocode)
      }
    }
  }

  Timer { id: geocodeDebounce; interval: 300; onTriggered: root.requestGeocode() }

  Process {
    id: locationSaveProc
    onExited: function(exitCode) {
      if (exitCode !== 0 || !root.savingLocation) return
      locationFile.reload()
      if (!root.savingLocationQueryStarted) {
        root.savingLocationQueryStarted = true
        root.forecastRetries = 0
        root.dailyForecastRetries = 0
        forecastProc.running = false
        dailyForecastProc.running = false
        Qt.callLater(root.refresh)
      }
    }
  }

  Process {
    id: locationProc
    command: ["curl", "-fsS", "--max-time", "4", "https://geo.omarchy.org/"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.detectingLocation = false
        var detected = Model.parseLocationFile(text)
        var query = Model.wttrLocationQuery(detected.name, detected.latitude, detected.longitude)
        if (query !== "" && query !== root.locationQuery) root.detectedLocationState = detected
        else if (root.locationQuery === "") root.refresh()
      }
    }
  }

  readonly property bool online: Networking.connectivity === NetworkConnectivity.Full
  onOnlineChanged: if (online) refreshTimer.restart()

  Timer {
    id: refreshTimer
    interval: root.refreshMinutes * 60 * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      if (root.autoLocation) root.detectLocation()
      root.refresh()
    }
  }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.openFromHotkey() }
    function close(): void { root.close() }
    function show(): void { root.openFromHotkey() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function edit(): void { root.openFromHotkey(); root.startEditingLocation() }
  }

  // ==================== REUSABLE APPLE LIQUID GLASS SURFACE ====================
  component LiquidGlassTile: Rectangle {
    id: tile
    property color tintColor: root.glassFill
    color: tintColor
    border.width: 0

    Rectangle {
      anchors.fill: parent
      radius: tile.radius
      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.13) }
        GradientStop { position: 0.30; color: Qt.rgba(1, 1, 1, 0.02) }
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
    property real iconSize: Style.space(16)
    implicitWidth: iconSize
    implicitHeight: iconSize
    width: implicitWidth
    height: implicitHeight
    Image {
      anchors.fill: parent
      source: sfWrap.icon !== "" ? (root.sfDir + sfWrap.icon + ".svg") : ""
      fillMode: Image.PreserveAspectFit
      sourceSize: Qt.size(96, 96)
      smooth: true
      mipmap: true
    }
  }

  // ==================== FLOATING MACOS 26 TAHOE WEATHER WIDGET ====================
  PanelWindow {
    id: popup
    readonly property var anchorWin: root.anchorItem ? root.anchorItem.QsWindow.window : root.QsWindow.window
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

    property real anchorCenterX: popup.width - Style.space(380)
    function refreshAnchor() {
      if (!root.anchorItem) return
      var pt = root.anchorItem.mapToItem(null, root.anchorItem.width / 2, 0)
      if (pt && isFinite(pt.x) && pt.x > 0) anchorCenterX = pt.x
    }

    MouseArea {
      id: dismissBackdrop
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      onClicked: root.close()
    }

    readonly property real barThick: root.bar ? root.bar.barSize : 28
    readonly property int cardWidth: Style.space(384)

    Item {
      id: container
      width: popup.cardWidth
      height: weatherColumn.implicitHeight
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
        blocked: root.editingLocation
        onReturnRequested: root.startEditingLocation()
        onCloseRequested: root.close()
        onTabRequested: function(direction) { root.switchPanel(direction) }

        Column {
          id: weatherColumn
          width: parent.width
          spacing: Style.space(10)

          // ==================== CARD 1: HERO ATMOSPHERIC WEATHER GLASS CARD ====================
          LiquidGlassTile {
            width: parent.width
            implicitHeight: heroInner.implicitHeight + Style.space(32)
            radius: Style.space(26)
            // Subtle Apple Weather sky-glass tint (midnight sapphire at night, cerulean blue by day)
            tintColor: root.isNight ? Qt.rgba(0.08, 0.13, 0.26, 0.68) : Qt.rgba(0.11, 0.25, 0.42, 0.64)

            Column {
              id: heroInner
              anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
              anchors.margins: Style.space(16)
              spacing: Style.space(12)

              // Location pill (clickable to search cities!) or inline city search bar
              Item {
                width: parent.width
                implicitHeight: root.editingLocation ? locationField.height : locPill.height

                Rectangle {
                  id: locPill
                  visible: !root.editingLocation
                  width: Math.min(parent.width, locRow.implicitWidth + Style.space(20))
                  height: Style.space(28)
                  radius: height / 2
                  color: locMa.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.11)
                  border.width: 1
                  border.color: Qt.rgba(1, 1, 1, 0.20)
                  Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

                  Row {
                    id: locRow
                    anchors.centerIn: parent
                    spacing: Style.space(6)
                    SfIcon { anchors.verticalCenter: parent.verticalCenter; iconSize: Style.space(12); icon: "location-fill" }
                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: root.reportLocation || "Detecting location…"
                      color: "#FFFFFF"
                      font.family: root.uiFont
                      font.pixelSize: Style.space(13)
                      font.weight: Font.DemiBold
                    }
                    SfIcon {
                      anchors.verticalCenter: parent.verticalCenter
                      visible: locMa.containsMouse
                      iconSize: Style.space(10)
                      icon: "pencil"
                      opacity: 0.72
                    }
                  }

                  MouseArea {
                    id: locMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.startEditingLocation()
                  }
                }

                // Sleek macOS Glass City Search Field
                Rectangle {
                  visible: root.editingLocation
                  width: parent.width
                  height: Style.space(34)
                  radius: height / 2
                  color: Qt.rgba(0, 0, 0, 0.30)
                  border.width: 1.5
                  border.color: locationField.activeFocus ? root.appleBlue : Qt.rgba(1, 1, 1, 0.26)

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
                    onTextChanged: if (root.editingLocation && !root.savingLocation) geocodeDebounce.restart()

                    Text {
                      anchors.fill: parent
                      verticalAlignment: Text.AlignVCenter
                      visible: locationField.text.length === 0
                      textFormat: Text.PlainText
                      text: Commons.I18n.t("weather.searchCity")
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
                      visible: !root.savingLocation && root.configuredLocation !== ""
                      width: Style.space(22); height: width; radius: width / 2
                      color: autoMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.12)
                      SfIcon { anchors.centerIn: parent; iconSize: Style.space(11); icon: "location-fill" }
                      MouseArea { id: autoMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clearLocation() }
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

                    Row {
                      anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                      anchors.leftMargin: Style.space(12); anchors.rightMargin: Style.space(12)
                      spacing: Style.space(6)
                      Text { textFormat: Text.PlainText; text: modelData.name; color: "#FFFFFF"; font.family: root.uiFont; font.pixelSize: Style.space(13); font.weight: Font.DemiBold }
                      Text { textFormat: Text.PlainText; visible: text !== ""; text: modelData.description; color: root.textSecondary; font.family: root.uiFont; font.pixelSize: Style.space(12); elide: Text.ElideRight }
                    }

                    MouseArea {
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onPositionChanged: root.suggestionIndex = index
                      onClicked: root.pickSuggestion(modelData)
                    }
                  }
                }
              }

              // Main Hero Weather Row: Multi-color Apple Weather Icon + 52px Temperature + Condition Summary
              Item {
                width: parent.width
                implicitHeight: Style.space(68)

                Row {
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(14)

                  SfIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: Style.space(58)
                    icon: "w-" + root.currentWeatherKind
                  }

                  Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(2)
                    LayoutMirroring.enabled: false

                    Text {
                      id: tempBig
                      textFormat: Text.PlainText
                      text: root.reportTempNum || "—"
                      color: "#FFFFFF"
                      font.family: root.uiFont
                      font.pixelSize: Style.space(52)
                      font.weight: Font.Light
                      font.letterSpacing: -1.5
                    }
                    Text {
                      textFormat: Text.PlainText
                      text: root.current ? root.tempUnit : ""
                      color: Qt.rgba(1, 1, 1, 0.85)
                      font.family: root.uiFont
                      font.pixelSize: Style.space(20)
                      font.weight: Font.Normal
                      anchors.top: tempBig.top
                      anchors.topMargin: Style.space(8)
                    }
                  }
                }

                // Right-aligned condition + Today's H / L summary
                Column {
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(3)

                  Text {
                    anchors.right: parent.right
                    textFormat: Text.PlainText
                    text: root.currentConditionText || Commons.I18n.t("weather.fetching")
                    color: "#FFFFFF"
                    font.family: root.uiFont
                    font.pixelSize: Style.space(14)
                    font.weight: Font.DemiBold
                  }

                  Text {
                    visible: root.forecastDays.length > 0
                    anchors.right: parent.right
                    textFormat: Text.PlainText
                    text: root.forecastDays.length > 0
                      ? ("H:" + root.bareTempForDay(root.forecastDays[0], "max") + "  L:" + root.bareTempForDay(root.forecastDays[0], "min"))
                      : ""
                    color: root.textSecondary
                    font.family: root.uiFont
                    font.pixelSize: Style.space(12.5)
                    font.weight: Font.Medium
                  }
                }
              }
            }
          }

          // ==================== ROW 2: 3 FLOATING GLASS STAT PILLS ====================
          Row {
            id: statRow
            visible: !!root.current
            width: parent.width
            spacing: Style.space(10)

            Repeater {
              model: [
                { label: "Feels Like", value: root.reportFeels, icon: "thermometer-amber", tint: Qt.rgba(1, 159 / 255, 10 / 255, 0.22) },
                { label: "Wind", value: root.reportWind, icon: "wind-cyan", tint: Qt.rgba(100 / 255, 210 / 255, 1, 0.22) },
                { label: "Humidity", value: root.reportHumidity, icon: "drop-fill-blue", tint: Qt.rgba(10 / 255, 132 / 255, 1, 0.22) }
              ]

              LiquidGlassTile {
                required property var modelData
                width: (statRow.width - statRow.spacing * 2) / 3
                height: Style.space(66)
                radius: Style.space(20)

                Column {
                  anchors.centerIn: parent
                  spacing: Style.space(4)

                  Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Style.space(5)
                    SfIcon { anchors.verticalCenter: parent.verticalCenter; iconSize: Style.space(13); icon: modelData.icon }
                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: modelData.label
                      color: root.textSecondary
                      font.family: root.uiFont
                      font.pixelSize: Style.space(11)
                      font.weight: Font.Medium
                    }
                  }

                  Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    textFormat: Text.PlainText
                    text: modelData.value || "—"
                    color: "#FFFFFF"
                    font.family: root.uiFont
                    font.pixelSize: Style.space(16)
                    font.weight: Font.DemiBold
                  }
                }
              }
            }
          }

          // ==================== CARD 3: APPLE WEATHER 3-DAY FORECAST ====================
          LiquidGlassTile {
            visible: root.forecastDays.length > 0
            width: parent.width
            implicitHeight: forecastCol.implicitHeight + Style.space(28)
            radius: Style.space(22)

            Column {
              id: forecastCol
              anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
              anchors.margins: Style.space(14)
              spacing: Style.space(10)

              Row {
                spacing: Style.space(6)
                SfIcon { anchors.verticalCenter: parent.verticalCenter; iconSize: Style.space(12); icon: "calendar"; opacity: 0.72 }
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: "3-Day Forecast"
                  color: root.textSecondary
                  font.family: root.uiFont
                  font.pixelSize: Style.space(12)
                  font.weight: Font.DemiBold
                }
              }

              Repeater {
                model: root.forecastDays

                Item {
                  id: dayRow
                  required property var modelData
                  required property int index
                  width: forecastCol.width
                  height: Style.space(34)

                  readonly property real dayLo: Number(root.useImperial ? modelData.mintempF : modelData.mintempC)
                  readonly property real dayHi: Number(root.useImperial ? modelData.maxtempF : modelData.maxtempC)
                  readonly property real span: Math.max(1, root.forecastRange.max - root.forecastRange.min)
                  readonly property real startFrac: Math.max(0, Math.min(1, (dayLo - root.forecastRange.min) / span))
                  readonly property real endFrac: Math.max(startFrac + 0.14, Math.min(1, (dayHi - root.forecastRange.min) / span))

                  // Hairline between forecast days
                  Rectangle {
                    visible: dayRow.index > 0
                    anchors.top: parent.top
                    width: parent.width
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.10)
                  }

                  Text {
                    id: dayTxt
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(96)
                    textFormat: Text.PlainText
                    text: root.dayName(modelData.date)
                    color: "#FFFFFF"
                    font.family: root.uiFont
                    font.pixelSize: Style.space(13.5)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                  }

                  SfIcon {
                    id: daySvg
                    anchors.left: dayTxt.right
                    anchors.leftMargin: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: Style.space(24)
                    icon: "w-" + root.weatherKindForDay(modelData)
                  }

                  Text {
                    id: loTxt
                    anchors.left: daySvg.right
                    anchors.leftMargin: Style.space(16)
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(30)
                    horizontalAlignment: Text.AlignRight
                    textFormat: Text.PlainText
                    text: root.bareTempForDay(modelData, "min")
                    color: root.textMuted
                    font.family: root.uiFont
                    font.pixelSize: Style.space(13)
                    font.weight: Font.Medium
                  }

                  // Iconic Apple Weather Gradient Temperature Range Pill Bar!
                  Rectangle {
                    id: rangeTrack
                    anchors.left: loTxt.right
                    anchors.leftMargin: Style.space(10)
                    anchors.right: hiTxt.left
                    anchors.rightMargin: Style.space(10)
                    anchors.verticalCenter: parent.verticalCenter
                    height: Style.space(5)
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.16)

                    Rectangle {
                      x: Math.round(parent.width * dayRow.startFrac)
                      width: Math.max(height * 2, Math.round(parent.width * (dayRow.endFrac - dayRow.startFrac)))
                      height: parent.height
                      radius: height / 2
                      gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#64D2FF" }
                        GradientStop { position: 0.52; color: "#FFD60A" }
                        GradientStop { position: 1.0; color: "#FF9F0A" }
                      }
                    }
                  }

                  Text {
                    id: hiTxt
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(30)
                    horizontalAlignment: Text.AlignRight
                    textFormat: Text.PlainText
                    text: root.bareTempForDay(modelData, "max")
                    color: "#FFFFFF"
                    font.family: root.uiFont
                    font.pixelSize: Style.space(13)
                    font.weight: Font.DemiBold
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
