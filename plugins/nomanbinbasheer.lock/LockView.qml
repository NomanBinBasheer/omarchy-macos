import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property string backgroundPath: ""
  property string videoPosterPath: ""
  property int backgroundVersion: 0
  property string backgroundVersionPrefix: "v"
  property size wallpaperDecodeSize: Qt.size(0, 0)

  property string displayName: ""
  property string avatarPath: ""
  property string keyboardLayout: "ABC"
  property bool wifiEnabled: true
  property bool wifiConnected: false
  property int wifiSignal: 0
  property string powerProfile: "balanced"

  property bool fingerprintConfigured: false
  property bool fingerprintUnavailable: false
  property bool fingerprintReady: false
  property string fingerprintFeedback: ""
  property int fingerprintShakeCount: 0
  property bool authenticatingPassword: false
  property string failureMessage: ""
  property int failedAttempts: 0
  property bool inputEnabled: true
  property bool loadBackground: true
  property string passwordText: ""
  property bool syncingPasswordText: false
  property bool viewReady: false
  property bool forceShowPill: false

  property bool passwordRevealed: false
  property real fpMismatchFlash: 0.0

  // ------------------------------------------------------------------ fonts
  readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
  readonly property string lockFontPath: dataHome + "/macos-lock/fonts/"
  readonly property string lockFontDir: "file://" + lockFontPath
  readonly property string airpodsFontPath: dataHome + "/macos-airpods/fonts/"
  readonly property string airpodsFontDir: "file://" + airpodsFontPath
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"

  property bool lockFontsPresent: false
  property bool airpodsFontsPresent: false

  Process {
    command: ["test", "-r", root.lockFontPath + "SF-Pro-Display-Bold.otf", "-a", "-r", root.lockFontPath + "SF-Pro-Text-Semibold.otf"]
    running: true
    onExited: function(code) { root.lockFontsPresent = code === 0 }
  }
  Process {
    command: ["test", "-r", root.airpodsFontPath + "SF-Pro-Text-Regular.otf", "-a", "-r", root.airpodsFontPath + "SF-Pro-Text-Semibold.otf"]
    running: true
    onExited: function(code) { root.airpodsFontsPresent = code === 0 }
  }

  FontLoader { id: sfDisplayBold; source: root.lockFontsPresent ? root.lockFontDir + "SF-Pro-Display-Bold.otf" : "" }
  FontLoader { id: sfDisplaySemibold; source: root.lockFontsPresent ? root.lockFontDir + "SF-Pro-Display-Semibold.otf" : "" }
  FontLoader { id: sfTextRegular; source: root.lockFontsPresent ? root.lockFontDir + "SF-Pro-Text-Regular.otf" : (root.airpodsFontsPresent ? root.airpodsFontDir + "SF-Pro-Text-Regular.otf" : "") }
  FontLoader { id: sfTextMedium; source: root.lockFontsPresent ? root.lockFontDir + "SF-Pro-Text-Medium.otf" : "" }
  FontLoader { id: sfTextSemibold; source: root.lockFontsPresent ? root.lockFontDir + "SF-Pro-Text-Semibold.otf" : (root.airpodsFontsPresent ? root.airpodsFontDir + "SF-Pro-Text-Semibold.otf" : "") }

  readonly property bool displayFontReady: sfDisplayBold.status === FontLoader.Ready
  readonly property bool textFontReady: sfTextSemibold.status === FontLoader.Ready
  readonly property bool textMediumReady: sfTextMedium.status === FontLoader.Ready
  readonly property string displayFont: displayFontReady ? sfDisplayBold.name : (textFontReady ? sfTextSemibold.name : "Adwaita Sans")
  readonly property string uiFont: textFontReady ? sfTextSemibold.name : (Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans")

  // ------------------------------------------------------------------ state
  readonly property bool video: Util.isVideoPath(root.backgroundPath)
  readonly property bool errorState: failureMessage.length > 0
  readonly property bool canUseIdlePrompt: fingerprintConfigured && !fingerprintUnavailable
  readonly property bool showPasswordPill: forceShowPill
    || passwordRevealed
    || passwordText.length > 0
    || authenticatingPassword
    || errorState
    || !canUseIdlePrompt

  readonly property string resolvedName: {
    var n = String(displayName || "").trim()
    if (n.length > 0) return n
    var u = String(Quickshell.env("USER") || Quickshell.env("LOGNAME") || "User")
    return u.charAt(0).toUpperCase() + u.slice(1)
  }

  readonly property string initials: {
    var parts = resolvedName.trim().split(/\s+/)
    if (parts.length >= 2) return (parts[0].charAt(0) + parts[parts.length - 1].charAt(0)).toUpperCase()
    if (parts.length === 1 && parts[0].length > 0) return parts[0].slice(0, 2).toUpperCase()
    return "U"
  }

  // Live battery (UPower) for top-right macOS lock status bar
  readonly property var batteryDevice: UPower.displayDevice
  readonly property bool batteryPresent: !!(batteryDevice && batteryDevice.isPresent)
  readonly property int batteryPercent: {
    if (!batteryDevice || !batteryDevice.isPresent) return 100
    var p = batteryDevice.percentage
    if (p <= 1.0) p = p * 100
    return Math.max(0, Math.min(100, Math.round(p)))
  }
  readonly property bool batteryCharging: !!(batteryDevice && batteryDevice.isPresent && batteryDevice.state === UPowerDeviceState.Charging)
  readonly property bool batteryOnBattery: !!(batteryDevice && batteryDevice.isPresent && UPower.onBattery)
  readonly property bool batteryPlugged: batteryPresent && !batteryOnBattery
  readonly property bool batteryLowPower: batteryOnBattery && powerProfile === "power-saver"
  readonly property bool batteryLow: batteryOnBattery && batteryPercent <= 20

  readonly property int wifiLevel: !wifiEnabled ? -1 : (!wifiConnected ? 0 : (wifiSignal >= 67 ? 3 : (wifiSignal >= 34 ? 2 : 1)))
  readonly property string wifiSvgSource: wifiLevel < 0 ? (sfDir + "wifi-slash.svg") : (sfDir + "wifi-" + wifiLevel + ".svg")

  // Clock typography scaled cleanly to screen height (matches macOS 26 Tahoe proportions)
  readonly property int dateFontSize: Math.round(Math.max(20, Math.min(30, root.height * 0.0265)))
  readonly property int clockFontSize: Math.round(Math.max(92, Math.min(156, root.height * 0.136)))
  readonly property var formatLocale: Qt.locale(Commons.I18n.formatLocale)

  SystemClock {
    id: lockClock
    enabled: root.loadBackground
    precision: SystemClock.Minutes
  }

  readonly property date currentTime: lockClock.date
  readonly property string formattedDate: currentTime.toLocaleString(formatLocale, "ddd d MMM")
  readonly property string formattedHour: {
    var h = currentTime.getHours() % 12
    return String(h === 0 ? 12 : h)
  }
  readonly property string formattedMinute: {
    var m = currentTime.getMinutes()
    return m < 10 ? ("0" + m) : String(m)
  }

  readonly property real passwordDotScale: dotMetrics.advanceWidth > 0
    ? Math.min(1, (passwordInput.width - 6) / dotMetrics.advanceWidth)
    : 1

  signal submitPassword(string password)
  signal passwordTextEdited(string password)
  signal clearFailureRequested()
  signal wakeRequested()

  function forcePasswordFocus() {
    passwordInput.forceActiveFocus()
  }

  function clearPassword() {
    passwordTextEdited("")
  }

  function dropsAutoRepeat(key) {
    return key !== Qt.Key_Backspace && key !== Qt.Key_Delete
  }

  function syncPasswordText() {
    if (passwordInput.text === passwordText) return
    syncingPasswordText = true
    passwordInput.text = passwordText
    syncingPasswordText = false
  }

  function restorePasswordFocus() {
    if (inputEnabled && passwordInput.enabled && !passwordInput.activeFocus) forcePasswordFocus()
  }

  function triggerShake() {
    if (!Style.reduceMotion) shakeAnimation.restart()
  }

  onPasswordTextChanged: syncPasswordText()

  onFailedAttemptsChanged: {
    if (!viewReady) return
    if (failedAttempts > 0) {
      passwordRevealed = true
      triggerShake()
    } else {
      shakeAnimation.stop()
      shakeTransform.x = 0
    }
  }

  onFingerprintShakeCountChanged: {
    if (!viewReady || fingerprintShakeCount <= 0) return
    triggerShake()
    fpMismatchFlash = 1.0
    fpFlashDecay.restart()
  }

  onLoadBackgroundChanged: {
    if (!loadBackground) {
      passwordRevealed = false
      fpMismatchFlash = 0.0
    }
  }

  onInputEnabledChanged: {
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
  }

  Window.onActiveFocusItemChanged: Qt.callLater(restorePasswordFocus)
  Component.onCompleted: {
    viewReady = true
    syncPasswordText()
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
  }

  NumberAnimation {
    id: fpFlashDecay
    target: root
    property: "fpMismatchFlash"
    from: 1.0
    to: 0.0
    duration: Style.duration(480)
    easing.type: Easing.OutCubic
  }

  TextMetrics {
    id: dotMetrics
    font.family: root.uiFont
    font.pixelSize: 11
    font.letterSpacing: 2.2
    text: "●".repeat(passwordInput.text.length)
  }

  // --------------------------------------------------------------- surface
  Rectangle {
    anchors.fill: parent
    color: "#0C0E14"

    // Full-bleed crisp unblurred wallpaper (exact macOS Sonoma/Sequoia/Tahoe Lock Screen)
    BackgroundMedia {
      id: wallpaper
      objectName: "lockWallpaper"
      anchors.fill: parent
      path: root.loadBackground ? (root.video ? root.videoPosterPath : root.backgroundPath) : ""
      version: root.backgroundVersion
      versionPrefix: root.backgroundVersionPrefix
      cached: true
      constrainDecode: true
      decodeSize: root.wallpaperDecodeSize.width > 0 && root.wallpaperDecodeSize.height > 0
        ? root.wallpaperDecodeSize
        : Qt.size(width, height)
    }

    // Whisper-soft top & bottom edge legibility gradients (keeps wallpaper bright & vivid)
    Rectangle {
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      height: Math.round(parent.height * 0.08)
      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.16) }
        GradientStop { position: 1.0; color: "transparent" }
      }
    }

    Rectangle {
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      height: Math.round(parent.height * 0.22)
      gradient: Gradient {
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.24) }
      }
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      onClicked: {
        root.wakeRequested()
        if (root.passwordRevealed && root.passwordText.length === 0 && root.canUseIdlePrompt && !root.errorState) {
          root.passwordRevealed = false
        }
        root.forcePasswordFocus()
      }
      onPositionChanged: root.wakeRequested()
    }

    // ==================== TOP-RIGHT MACOS LOCK STATUS BAR ====================
    Item {
      id: topRightStatus
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.topMargin: 12
      anchors.rightMargin: 18
      implicitWidth: statusRow.implicitWidth
      implicitHeight: statusRow.implicitHeight
      width: implicitWidth
      height: implicitHeight
      layer.enabled: true
      layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: Qt.rgba(0, 0, 0, 0.42)
        shadowBlur: 0.28
        shadowVerticalOffset: 1
      }

      Row {
        id: statusRow
        spacing: 12

        // Keyboard layout ("ABC" + miniature macOS keyboard keycap icon)
        Row {
          anchors.verticalCenter: parent.verticalCenter
          spacing: 5

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.keyboardLayout
            color: "#FFFFFF"
            font.family: root.uiFont
            font.pixelSize: 12
            font.weight: root.textFontReady ? Font.DemiBold : Font.Medium
            renderType: Text.NativeRendering
          }

          Canvas {
            id: kbdCanvas
            anchors.verticalCenter: parent.verticalCenter
            width: 15
            height: 11
            antialiasing: true
            renderStrategy: Canvas.Cooperative
            onPaint: {
              var ctx = getContext("2d")
              ctx.clearRect(0, 0, width, height)
              // Outer rounded keycap shell
              var x = 0.7, y = 0.7, w = width - 1.4, h = height - 1.4, r = 2.0
              ctx.beginPath()
              ctx.moveTo(x + r, y)
              ctx.lineTo(x + w - r, y); ctx.arcTo(x + w, y, x + w, y + r, r)
              ctx.lineTo(x + w, y + h - r); ctx.arcTo(x + w, y + h, x + w - r, y + h, r)
              ctx.lineTo(x + r, y + h); ctx.arcTo(x, y + h, x, y + h - r, r)
              ctx.lineTo(x, y + r); ctx.arcTo(x, y, x + r, y, r)
              ctx.closePath()
              ctx.strokeStyle = "rgba(255, 255, 255, 0.88)"
              ctx.lineWidth = 1.15
              ctx.stroke()

              // Miniature keyboard dots + spacebar
              ctx.fillStyle = "rgba(255, 255, 255, 0.90)"
              var cols = [3.0, 5.4, 7.8, 10.2]
              for (var i = 0; i < cols.length; i++) {
                ctx.fillRect(cols[i], 2.7, 1.4, 1.4)
                ctx.fillRect(cols[i], 5.1, 1.4, 1.4)
              }
              ctx.fillRect(4.3, 7.5, 6.4, 1.2)
            }
          }
        }

        // Battery percentage + exact macOS vector battery icon
        Row {
          visible: root.batteryPresent
          anchors.verticalCenter: parent.verticalCenter
          spacing: 5

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: Commons.I18n.formatNumber(root.batteryPercent) + "%"
            color: "#FFFFFF"
            font.family: root.uiFont
            font.pixelSize: 12
            font.weight: root.textFontReady ? Font.DemiBold : Font.Medium
            font.features: ({ "tnum": 1 })
            renderType: Text.NativeRendering
          }

          Canvas {
            id: lockBatteryCanvas
            anchors.verticalCenter: parent.verticalCenter
            width: 25.5
            height: 15.5
            antialiasing: true
            renderStrategy: Canvas.Cooperative

            property int pct: root.batteryPercent
            property bool chg: root.batteryCharging
            property bool plug: root.batteryPlugged
            property bool lpm: root.batteryLowPower
            property bool low: root.batteryLow

            onPctChanged: requestPaint()
            onChgChanged: requestPaint()
            onPlugChanged: requestPaint()
            onLpmChanged: requestPaint()
            onLowChanged: requestPaint()

            function traceRoundedRect(ctx, x, y, w, h, r) {
              var rad = Math.max(0, Math.min(r, w / 2, h / 2))
              ctx.beginPath()
              ctx.moveTo(x + rad, y)
              ctx.lineTo(x + w - rad, y); ctx.arcTo(x + w, y, x + w, y + rad, rad)
              ctx.lineTo(x + w, y + h - rad); ctx.arcTo(x + w, y + h, x + w - rad, y + h, rad)
              ctx.lineTo(x + rad, y + h); ctx.arcTo(x, y + h, x, y + h - rad, rad)
              ctx.lineTo(x, y + rad); ctx.arcTo(x, y, x + rad, y, rad)
              ctx.closePath()
            }

            function traceBolt(ctx, cx, cy, bh) {
              ctx.beginPath()
              ctx.moveTo(cx + 0.145 * bh, cy - 0.50 * bh)
              ctx.lineTo(cx - 0.305 * bh, cy + 0.055 * bh)
              ctx.lineTo(cx - 0.025 * bh, cy + 0.055 * bh)
              ctx.lineTo(cx - 0.145 * bh, cy + 0.50 * bh)
              ctx.lineTo(cx + 0.305 * bh, cy - 0.055 * bh)
              ctx.lineTo(cx + 0.025 * bh, cy - 0.055 * bh)
              ctx.closePath()
            }

            onPaint: {
              var ctx = getContext("2d")
              ctx.clearRect(0, 0, width, height)
              var u = width / 26.0
              var bodyW = 23.0 * u
              var bodyH = 11.5 * u
              var bodyX = 0.0
              var bodyY = (height - bodyH) / 2.0
              var outerR = 3.2 * u
              var sw = 1.05 * u
              var outline = "rgba(255, 255, 255, 0.62)"

              traceRoundedRect(ctx, bodyX + sw / 2.0, bodyY + sw / 2.0, bodyW - sw, bodyH - sw, outerR - sw / 2.0)
              ctx.strokeStyle = outline
              ctx.lineWidth = sw
              ctx.stroke()

              // D-shaped positive terminal nub
              var nx = bodyW + 0.95 * u
              var nw = 1.55 * u
              var nh = 4.2 * u
              var ny = bodyY + (bodyH - nh) / 2.0
              ctx.beginPath()
              ctx.moveTo(nx, ny)
              ctx.lineTo(nx + nw * 0.22, ny)
              ctx.bezierCurveTo(nx + nw * 1.06, ny, nx + nw * 1.06, ny + nh, nx + nw * 0.22, ny + nh)
              ctx.lineTo(nx, ny + nh)
              ctx.closePath()
              ctx.fillStyle = outline
              ctx.fill()

              // Charge fill
              var inset = 2.0 * u
              var fx = bodyX + inset
              var fy = bodyY + inset
              var maxFW = bodyW - 2.0 * inset
              var fh = bodyH - 2.0 * inset
              var innerR = 1.45 * u
              var frac = Math.max(0, Math.min(1, pct / 100.0))
              var fillStyle = lpm ? "#FFD60A" : (low ? "#FF453A" : "#FFFFFF")

              if (frac > 0) {
                ctx.save()
                traceRoundedRect(ctx, fx, fy, maxFW, fh, innerR)
                ctx.clip()
                var fw = Math.max(Math.min(maxFW, 2.0 * u), maxFW * frac)
                traceRoundedRect(ctx, fx, fy, fw, fh, Math.min(innerR, fw / 2.0))
                ctx.fillStyle = fillStyle
                ctx.fill()
                ctx.restore()
              }

              var cx = bodyX + bodyW / 2.0
              var cy = height / 2.0
              if (chg) {
                var bh = 13.6 * u
                ctx.save()
                ctx.globalCompositeOperation = "destination-out"
                traceBolt(ctx, cx, cy, bh)
                ctx.lineWidth = 2.5 * u
                ctx.lineJoin = "round"
                ctx.lineCap = "round"
                ctx.strokeStyle = "#000000"
                ctx.fillStyle = "#000000"
                ctx.stroke()
                ctx.fill()
                ctx.restore()

                ctx.save()
                traceBolt(ctx, cx, cy, bh)
                ctx.fillStyle = "#FFFFFF"
                ctx.fill()
                ctx.restore()
              } else if (plug) {
                var py = 1.45 * u
                var bodyLeft = cx - 2.1 * u
                var bodyRight = cx + 2.0 * u
                var bodyHalfH = 2.65 * u
                var prongLeft = cx - 4.7 * u
                var cordRight = cx + 4.6 * u
                ctx.save()
                ctx.globalCompositeOperation = "destination-out"
                ctx.strokeStyle = "#000000"; ctx.fillStyle = "#000000"
                ctx.lineCap = "round"; ctx.lineJoin = "round"
                ctx.lineWidth = 3.25 * u
                ctx.beginPath()
                ctx.moveTo(prongLeft, cy - py); ctx.lineTo(bodyLeft + 0.4 * u, cy - py)
                ctx.moveTo(prongLeft, cy + py); ctx.lineTo(bodyLeft + 0.4 * u, cy + py)
                ctx.moveTo(bodyRight - 0.5 * u, cy); ctx.lineTo(cordRight, cy)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(bodyLeft, cy - bodyHalfH)
                ctx.lineTo(cx - 0.2 * u, cy - bodyHalfH)
                ctx.arc(cx - 0.2 * u, cy, bodyHalfH, -Math.PI / 2, Math.PI / 2, false)
                ctx.lineTo(bodyLeft, cy + bodyHalfH)
                ctx.closePath()
                ctx.lineWidth = 2.2 * u; ctx.stroke(); ctx.fill()
                ctx.restore()

                ctx.save()
                ctx.strokeStyle = "#FFFFFF"; ctx.fillStyle = "#FFFFFF"
                ctx.lineCap = "round"; ctx.lineJoin = "round"
                ctx.lineWidth = 1.05 * u
                ctx.beginPath()
                ctx.moveTo(prongLeft, cy - py); ctx.lineTo(bodyLeft + 0.3 * u, cy - py)
                ctx.moveTo(prongLeft, cy + py); ctx.lineTo(bodyLeft + 0.3 * u, cy + py)
                ctx.stroke()
                ctx.lineWidth = 1.2 * u
                ctx.beginPath()
                ctx.moveTo(bodyRight - 0.4 * u, cy); ctx.lineTo(cordRight, cy)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(bodyLeft, cy - bodyHalfH)
                ctx.lineTo(cx - 0.2 * u, cy - bodyHalfH)
                ctx.arc(cx - 0.2 * u, cy, bodyHalfH, -Math.PI / 2, Math.PI / 2, false)
                ctx.lineTo(bodyLeft, cy + bodyHalfH)
                ctx.closePath()
                ctx.fill()
                ctx.restore()
              }
            }
          }
        }

        // Wi-Fi SF Symbol
        Image {
          anchors.verticalCenter: parent.verticalCenter
          width: 17
          height: 15
          source: root.wifiSvgSource
          sourceSize: Qt.size(48, 48)
          fillMode: Image.PreserveAspectFit
          smooth: true
          mipmap: true
        }
      }
    }

    // ==================== TOP-CENTER MACOS 26 TAHOE CLOCK ====================
    Item {
      id: clockCluster
      anchors.horizontalCenter: parent.horizontalCenter
      y: Math.round(root.height * 0.10)
      implicitWidth: clockCol.implicitWidth
      implicitHeight: clockCol.implicitHeight
      width: implicitWidth
      height: implicitHeight
      layer.enabled: true
      layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: Qt.rgba(0, 0, 0, 0.24)
        shadowBlur: 0.42
        shadowVerticalOffset: 2
      }

      Column {
        id: clockCol
        anchors.centerIn: parent
        spacing: -Math.round(root.clockFontSize * 0.12)

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          textFormat: Text.PlainText
          text: root.formattedDate
          color: Qt.rgba(1, 1, 1, 0.90)
          font.family: root.displayFont
          font.pixelSize: root.dateFontSize
          font.weight: Font.DemiBold
          font.letterSpacing: -0.2
          renderType: Text.QtRendering
        }

        // Split hour / optical-centered colon / minute for authentic macOS clock lockup
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: -Math.round(root.clockFontSize * 0.025)

          Text {
            textFormat: Text.PlainText
            text: root.formattedHour
            color: Qt.rgba(1, 1, 1, 0.86)
            font.family: root.displayFont
            font.pixelSize: root.clockFontSize
            font.weight: Font.Bold
            font.letterSpacing: -2.0
            renderType: Text.QtRendering
          }

          Text {
            textFormat: Text.PlainText
            text: ":"
            color: Qt.rgba(1, 1, 1, 0.86)
            font.family: root.displayFont
            font.pixelSize: root.clockFontSize
            font.weight: Font.Bold
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -Math.round(root.clockFontSize * 0.085)
            renderType: Text.QtRendering
          }

          Text {
            textFormat: Text.PlainText
            text: root.formattedMinute
            color: Qt.rgba(1, 1, 1, 0.86)
            font.family: root.displayFont
            font.pixelSize: root.clockFontSize
            font.weight: Font.Bold
            font.letterSpacing: -2.0
            renderType: Text.QtRendering
          }
        }
      }
    }

    // ==================== BOTTOM-CENTER USER + TOUCH ID / PASSWORD ====================
    Column {
      id: userArea
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Math.round(Math.max(52, root.height * 0.068))
      spacing: 7

      // Circular macOS user avatar (photo if ~/.face exists, else sleek macOS monogram)
      Item {
        id: avatarWrap
        anchors.horizontalCenter: parent.horizontalCenter
        width: 48
        height: 48

        // Soft drop shadow behind avatar
        Rectangle {
          anchors.centerIn: parent
          anchors.verticalCenterOffset: 2
          width: 46
          height: 46
          radius: 23
          color: Qt.rgba(0, 0, 0, 0.22)
          layer.enabled: true
          layer.effect: MultiEffect {
            blurEnabled: true
            blur: 0.5
            blurMax: 14
          }
        }

        // Circular avatar surface
        Item {
          id: avatarClip
          anchors.fill: parent

          // Fallback macOS frosted monogram badge when no avatar photo is present
          Rectangle {
            anchors.fill: parent
            radius: width / 2
            visible: avatarImage.status !== Image.Ready
            gradient: Gradient {
              GradientStop { position: 0.0; color: Qt.rgba(0.62, 0.65, 0.72, 0.88) }
              GradientStop { position: 1.0; color: Qt.rgba(0.42, 0.45, 0.52, 0.92) }
            }

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: root.initials
              color: "#FFFFFF"
              font.family: root.displayFont
              font.pixelSize: 19
              font.weight: Font.DemiBold
              renderType: Text.QtRendering
            }
          }

          // Real user headshot clipped cleanly to a circle
          Image {
            id: avatarImage
            anchors.fill: parent
            source: root.avatarPath !== "" ? Util.fileUrl(root.avatarPath) : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(144, 144)
            smooth: true
            mipmap: true
            visible: false
          }

          Item {
            id: avatarMask
            anchors.fill: parent
            layer.enabled: true
            visible: false
            Rectangle {
              anchors.fill: parent
              radius: width / 2
              color: "#FFFFFF"
            }
          }

          MultiEffect {
            anchors.fill: parent
            source: avatarImage
            maskEnabled: true
            maskSource: avatarMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
            visible: avatarImage.status === Image.Ready
          }

          // Subtle glass rim (flashes soft Apple Red briefly on fingerprint mismatch)
          Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: root.fpMismatchFlash > 0.05 ? 1.8 : 1.0
            border.color: root.fpMismatchFlash > 0.05
              ? Qt.rgba(1.0, 0.27, 0.23, 0.45 + 0.55 * root.fpMismatchFlash)
              : Qt.rgba(1, 1, 1, 0.28)
          }
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.wakeRequested()
            root.passwordRevealed = true
            root.forcePasswordFocus()
          }
        }
      }

      // Full user name (pure crisp white SF Pro Text Semibold with drop shadow)
      Item {
        anchors.horizontalCenter: parent.horizontalCenter
        implicitWidth: userNameText.implicitWidth
        implicitHeight: userNameText.implicitHeight
        width: implicitWidth
        height: implicitHeight
        layer.enabled: true
        layer.effect: MultiEffect {
          shadowEnabled: true
          shadowColor: Qt.rgba(0, 0, 0, 0.55)
          shadowBlur: 0.35
          shadowVerticalOffset: 1
        }

        Text {
          id: userNameText
          textFormat: Text.PlainText
          text: root.resolvedName
          color: "#FFFFFF"
          font.family: root.uiFont
          font.pixelSize: 15
          font.weight: root.textFontReady ? Font.DemiBold : Font.Medium
          renderType: Text.NativeRendering
        }
      }

      // Fixed-height interaction slot so avatar & name never shift when pill reveals
      Item {
        id: authSlot
        anchors.horizontalCenter: parent.horizontalCenter
        width: 280
        height: 54

        transform: Translate {
          id: shakeTransform

          SequentialAnimation on x {
            id: shakeAnimation
            running: false
            NumberAnimation { to: -12; duration: Style.duration(42); easing.type: Easing.OutQuad }
            NumberAnimation { to: 11; duration: Style.duration(58); easing.type: Easing.InOutSine }
            NumberAnimation { to: -7; duration: Style.duration(52); easing.type: Easing.InOutSine }
            NumberAnimation { to: 4; duration: Style.duration(44); easing.type: Easing.InOutSine }
            NumberAnimation { to: 0; duration: Style.duration(38); easing.type: Easing.OutQuad }
          }
        }

        // ---- State A: Idle macOS "Touch ID or Enter Password" prompt ----
        Item {
          id: idlePromptWrap
          anchors.horizontalCenter: parent.horizontalCenter
          y: 4
          implicitWidth: idlePromptText.implicitWidth + 12
          implicitHeight: idlePromptText.implicitHeight + 6
          width: implicitWidth
          height: implicitHeight
          opacity: root.showPasswordPill ? 0.0 : 1.0
          visible: opacity > 0.01
          Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

          layer.enabled: true
          layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.55)
            shadowBlur: 0.35
            shadowVerticalOffset: 1
          }

          Text {
            id: idlePromptText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.fingerprintFeedback.length > 0
              ? root.fingerprintFeedback
              : "Touch ID or Enter Password"
            color: root.fingerprintFeedback.length > 0
              ? "#FFFFFF"
              : Qt.rgba(1, 1, 1, 0.90)
            font.family: root.uiFont
            font.pixelSize: 12
            font.weight: root.textMediumReady ? Font.Medium : (root.textFontReady ? Font.DemiBold : Font.Medium)
            renderType: Text.NativeRendering
          }

          MouseArea {
            anchors.fill: parent
            enabled: !root.showPasswordPill
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.wakeRequested()
              root.passwordRevealed = true
              root.forcePasswordFocus()
            }
          }
        }

        // ---- State B: macOS Liquid Glass frosted password capsule ----
        // TextInput stays mounted & focused even while collapsed (opacity 0),
        // so keystroke #1 immediately opens the pill with zero lost characters.
        Rectangle {
          id: inputField
          anchors.horizontalCenter: parent.horizontalCenter
          y: 0
          width: 192
          height: 30
          radius: 15
          color: Qt.rgba(0.14, 0.16, 0.22, 0.42)
          border.width: 1
          border.color: root.errorState
            ? Qt.rgba(1.0, 0.35, 0.30, 0.72)
            : Qt.rgba(1, 1, 1, 0.34)
          clip: true
          opacity: root.showPasswordPill ? 1.0 : 0.0
          scale: root.showPasswordPill ? 1.0 : 0.95
          Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
          Behavior on scale { NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

          // Frosted bright glass tint layer (keeps pill luminous on dark & bright wallpapers)
          Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: Math.max(2, parent.radius - 1)
            gradient: Gradient {
              GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.22) }
              GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.13) }
              GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.17) }
            }
          }

          TextInput {
            id: passwordInput
            anchors.fill: parent
            anchors.leftMargin: 13
            anchors.rightMargin: 32
            verticalAlignment: TextInput.AlignVCenter
            horizontalAlignment: TextInput.AlignLeft
            activeFocusOnPress: true
            clip: true
            enabled: root.inputEnabled && !root.authenticatingPassword
            readOnly: root.authenticatingPassword
            echoMode: TextInput.Password
            passwordCharacter: "\u25CF"
            passwordMaskDelay: 0
            color: "#FFFFFF"
            selectionColor: Qt.rgba(0.04, 0.52, 1.0, 0.55)
            selectedTextColor: "#FFFFFF"
            font.family: root.uiFont
            font.pixelSize: text.length > 0 ? Math.max(7, Math.floor(11 * root.passwordDotScale)) : 12
            font.letterSpacing: text.length > 0 ? 2.2 * root.passwordDotScale : 0
            cursorVisible: activeFocus && root.showPasswordPill && !root.authenticatingPassword && text.length > 0
            cursorDelegate: Rectangle {
              width: 1.5
              color: "#FFFFFF"
              visible: passwordInput.cursorVisible
            }

            onTextChanged: {
              if (!root.syncingPasswordText) root.passwordTextEdited(text)
              if (text.length > 0) {
                root.passwordRevealed = true
                root.wakeRequested()
              }
              if (text.length > 0 && root.failureMessage.length > 0) root.clearFailureRequested()
            }

            onAccepted: {
              var submitted = root.passwordText
              root.passwordTextEdited("")
              if (submitted.length > 0) root.submitPassword(submitted)
            }

            Keys.onPressed: function(event) {
              root.wakeRequested()
              if (event.isAutoRepeat && root.dropsAutoRepeat(event.key)) {
                event.accepted = true
                return
              }
              if (event.key === Qt.Key_Escape) {
                root.passwordTextEdited("")
                if (root.canUseIdlePrompt && !root.errorState) root.passwordRevealed = false
                event.accepted = true
              } else if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_U) {
                root.passwordTextEdited("")
                event.accepted = true
              }
            }
          }

          // Placeholder text inside pill
          Text {
            textFormat: Text.PlainText
            anchors.fill: passwordInput
            text: root.authenticatingPassword ? Commons.I18n.t("lock.checking") : "Enter Password"
            visible: passwordInput.text.length === 0
            color: Qt.rgba(1, 1, 1, 0.68)
            font.family: root.uiFont
            font.pixelSize: 12
            font.weight: Font.Normal
            horizontalAlignment: Text.AlignLeft
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            renderType: Text.NativeRendering
          }

          // macOS circular submit arrow button inside right edge of pill
          Rectangle {
            id: submitBtn
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 11
            visible: passwordInput.text.length > 0 || root.authenticatingPassword
            color: submitMa.pressed
              ? Qt.rgba(1, 1, 1, 0.42)
              : (submitMa.containsMouse ? Qt.rgba(1, 1, 1, 0.32) : Qt.rgba(1, 1, 1, 0.22))
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.35)
            Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }

            // Crisp vector right arrow when ready to submit
            Canvas {
              visible: !root.authenticatingPassword
              anchors.centerIn: parent
              width: 12
              height: 12
              antialiasing: true
              renderStrategy: Canvas.Cooperative
              onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = "#FFFFFF"
                ctx.lineWidth = 1.6
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.beginPath()
                ctx.moveTo(2.4, 6.0)
                ctx.lineTo(9.4, 6.0)
                ctx.moveTo(6.4, 3.0)
                ctx.lineTo(9.4, 6.0)
                ctx.lineTo(6.4, 9.0)
                ctx.stroke()
              }
            }

            // Smooth spinner ring while authenticating password
            Canvas {
              id: authSpinner
              visible: root.authenticatingPassword
              anchors.centerIn: parent
              width: 14
              height: 14
              antialiasing: true
              renderStrategy: Canvas.Cooperative
              RotationAnimation on rotation {
                running: authSpinner.visible && !Style.reduceMotion
                from: 0
                to: 360
                duration: 850
                loops: Animation.Infinite
              }
              onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = "rgba(255, 255, 255, 0.90)"
                ctx.lineWidth = 1.6
                ctx.lineCap = "round"
                ctx.beginPath()
                ctx.arc(7, 7, 5, -Math.PI / 2, Math.PI * 0.85)
                ctx.stroke()
              }
            }

            MouseArea {
              id: submitMa
              anchors.fill: parent
              hoverEnabled: true
              enabled: !root.authenticatingPassword && root.passwordText.length > 0
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                var submitted = root.passwordText
                root.passwordTextEdited("")
                if (submitted.length > 0) root.submitPassword(submitted)
              }
            }
          }
        }

        // Subtle helper / error caption below password pill
        Item {
          anchors.horizontalCenter: parent.horizontalCenter
          y: 36
          implicitWidth: subHintText.implicitWidth
          implicitHeight: subHintText.implicitHeight
          width: implicitWidth
          height: implicitHeight
          visible: root.showPasswordPill && subHintText.text.length > 0
          layer.enabled: true
          layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.55)
            shadowBlur: 0.35
            shadowVerticalOffset: 1
          }

          Text {
            id: subHintText
            textFormat: Text.PlainText
            text: {
              if (root.failureMessage.length > 0) return root.failureMessage
              if (root.fingerprintFeedback.length > 0) return root.fingerprintFeedback
              if (root.fingerprintConfigured && root.fingerprintUnavailable) return Commons.I18n.t("lock.fingerprintUnavailable")
              if (root.fingerprintConfigured && !root.fingerprintUnavailable) return "Touch ID or Enter Password"
              return ""
            }
            color: (root.failureMessage.length > 0 || (root.fingerprintConfigured && root.fingerprintUnavailable))
              ? "#FF8A80"
              : Qt.rgba(1, 1, 1, 0.78)
            font.family: root.uiFont
            font.pixelSize: 11
            font.weight: root.textMediumReady ? Font.Medium : Font.Normal
            renderType: Text.NativeRendering
          }
        }
      }
    }
  }
}
