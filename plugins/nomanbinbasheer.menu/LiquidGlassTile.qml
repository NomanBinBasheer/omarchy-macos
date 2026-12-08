import QtQuick
import qs.Commons

// Reusable macOS 26 Tahoe Liquid Glass surface with diagonal Fresnel specular catchlight rim
Rectangle {
  id: tile
  property color fillTint: Qt.rgba(0.085, 0.125, 0.185, 0.74)
  property bool focused: false

  color: fillTint
  border.width: 0
  Behavior on color { ColorAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic } }

  Rectangle {
    anchors.fill: parent
    radius: tile.radius
    gradient: Gradient {
      GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.12) }
      GradientStop { position: 0.26; color: Qt.rgba(1, 1, 1, 0.025) }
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
    Connections {
      target: tile
      function onRadiusChanged() { rimCanvas.requestPaint() }
      function onFocusedChanged() { rimCanvas.requestPaint() }
    }
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      var w = width, h = height
      if (w <= 4 || h <= 4) return
      var r = Math.min(tile.radius, w / 2 - 1, h / 2 - 1)
      ctx.beginPath()
      ctx.roundedRect(0.5, 0.5, w - 1, h - 1, r, r)
      ctx.strokeStyle = "rgba(0, 0, 0, 0.30)"
      ctx.lineWidth = 1.0
      ctx.stroke()

      var grad = ctx.createLinearGradient(0, 0, w, h)
      if (tile.focused) {
        grad.addColorStop(0.00, "rgba(10, 132, 255, 0.90)")
        grad.addColorStop(0.50, "rgba(10, 132, 255, 0.50)")
        grad.addColorStop(1.00, "rgba(10, 132, 255, 0.84)")
      } else {
        grad.addColorStop(0.00, "rgba(255, 255, 255, 0.68)")
        grad.addColorStop(0.26, "rgba(255, 255, 255, 0.22)")
        grad.addColorStop(0.50, "rgba(255, 255, 255, 0.11)")
        grad.addColorStop(0.76, "rgba(255, 255, 255, 0.24)")
        grad.addColorStop(1.00, "rgba(255, 255, 255, 0.56)")
      }
      ctx.beginPath()
      ctx.roundedRect(1.0, 1.0, w - 2.0, h - 2.0, Math.max(1, r - 0.5), Math.max(1, r - 0.5))
      ctx.strokeStyle = grad
      ctx.lineWidth = tile.focused ? 1.5 : 1.25
      ctx.stroke()
    }
  }
}
