import QtQuick
import qs.Commons

// Authentic macOS 26 Tahoe Liquid Glass surface for notification banners:
// translucent frosted glass fill (paired with Hyprland layer blur), subtle
// interior glass refraction gradient, and a crisp diagonal Fresnel specular
// catchlight rim that adapts cleanly to Dark Mode, Light Mode, Hover,
// Keyboard Selection, and Critical Urgency.
Rectangle {
  id: glass

  property bool isDark: true
  property bool hovered: false
  property bool selected: false
  property bool critical: false
  property bool behind: false

  color: {
    if (selected) return isDark ? Qt.rgba(0.11, 0.20, 0.34, 0.80) : Qt.rgba(0.84, 0.91, 0.99, 0.88)
    if (behind)   return isDark ? Qt.rgba(0.10, 0.11, 0.15, 0.62) : Qt.rgba(0.92, 0.93, 0.96, 0.72)
    if (hovered)  return isDark ? Qt.rgba(0.145, 0.158, 0.205, 0.78) : Qt.rgba(0.97, 0.98, 0.995, 0.88)
    return isDark ? Qt.rgba(0.115, 0.125, 0.168, 0.72) : Qt.rgba(0.955, 0.965, 0.985, 0.82)
  }
  border.width: 0

  Behavior on color {
    ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
  }

  // Interior vertical Liquid Glass sheen
  Rectangle {
    anchors.fill: parent
    radius: glass.radius
    gradient: Gradient {
      GradientStop { position: 0.00; color: glass.isDark ? Qt.rgba(1, 1, 1, glass.hovered ? 0.14 : 0.11) : Qt.rgba(1, 1, 1, 0.56) }
      GradientStop { position: 0.26; color: glass.isDark ? Qt.rgba(1, 1, 1, 0.025) : Qt.rgba(1, 1, 1, 0.12) }
      GradientStop { position: 0.78; color: glass.isDark ? Qt.rgba(0, 0, 0, 0.025) : Qt.rgba(0, 0, 0, 0.02) }
      GradientStop { position: 1.00; color: glass.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.22) }
    }
  }

  // Crisp outer shadow hairline + diagonal Fresnel specular rim
  Canvas {
    id: rimCanvas
    anchors.fill: parent
    antialiasing: true
    renderStrategy: Canvas.Cooperative

    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    Connections {
      target: glass
      function onRadiusChanged() { rimCanvas.requestPaint() }
      function onIsDarkChanged() { rimCanvas.requestPaint() }
      function onHoveredChanged() { rimCanvas.requestPaint() }
      function onSelectedChanged() { rimCanvas.requestPaint() }
      function onCriticalChanged() { rimCanvas.requestPaint() }
      function onBehindChanged() { rimCanvas.requestPaint() }
    }

    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      var w = width, h = height
      if (w <= 4 || h <= 4) return
      var r = Math.min(glass.radius, w / 2 - 1, h / 2 - 1)

      // 1. Subtle outer dark contour separating glass from any wallpaper/window
      ctx.beginPath()
      ctx.roundedRect(0.5, 0.5, w - 1, h - 1, r, r)
      ctx.strokeStyle = glass.isDark ? "rgba(0, 0, 0, 0.44)" : "rgba(0, 0, 0, 0.12)"
      ctx.lineWidth = 1.0
      ctx.stroke()

      // 2. Diagonal Fresnel Liquid Glass specular rim
      var grad = ctx.createLinearGradient(0, 0, w, h)
      if (glass.selected) {
        grad.addColorStop(0.00, "rgba(10, 132, 255, 0.92)")
        grad.addColorStop(0.50, "rgba(10, 132, 255, 0.46)")
        grad.addColorStop(1.00, "rgba(10, 132, 255, 0.82)")
      } else if (glass.critical) {
        grad.addColorStop(0.00, "rgba(255, 69, 58, 0.78)")
        grad.addColorStop(0.32, "rgba(255, 110, 102, 0.30)")
        grad.addColorStop(0.68, "rgba(255, 69, 58, 0.24)")
        grad.addColorStop(1.00, "rgba(255, 92, 84, 0.58)")
      } else if (glass.isDark) {
        var boost = glass.hovered ? 1.15 : (glass.behind ? 0.65 : 1.0)
        grad.addColorStop(0.00, "rgba(255, 255, 255, " + Math.min(0.75, 0.54 * boost) + ")")
        grad.addColorStop(0.26, "rgba(255, 255, 255, " + Math.min(0.35, 0.17 * boost) + ")")
        grad.addColorStop(0.50, "rgba(255, 255, 255, " + Math.min(0.22, 0.09 * boost) + ")")
        grad.addColorStop(0.76, "rgba(255, 255, 255, " + Math.min(0.34, 0.18 * boost) + ")")
        grad.addColorStop(1.00, "rgba(255, 255, 255, " + Math.min(0.62, 0.42 * boost) + ")")
      } else {
        grad.addColorStop(0.00, "rgba(255, 255, 255, 0.92)")
        grad.addColorStop(0.50, "rgba(255, 255, 255, 0.48)")
        grad.addColorStop(1.00, "rgba(255, 255, 255, 0.82)")
      }

      ctx.beginPath()
      ctx.roundedRect(1.15, 1.15, w - 2.3, h - 2.3, Math.max(2, r - 0.8), Math.max(2, r - 0.8))
      ctx.strokeStyle = grad
      ctx.lineWidth = (glass.selected || glass.critical) ? 1.35 : 1.15
      ctx.stroke()
    }
  }
}
