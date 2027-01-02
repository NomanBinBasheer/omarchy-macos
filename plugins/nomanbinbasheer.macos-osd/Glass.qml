import QtQuick

// A Liquid Glass capsule and the shadow around it.
ShaderEffect {
  id: glass

  property bool isDark: true
  required property real bodyWidth
  required property real bodyHeight

  // Room for the shadow.
  readonly property real margin: 32
  x: -margin
  y: -margin
  width: bodyWidth + 2 * margin
  height: bodyHeight + 2 * margin

  readonly property vector2d size: Qt.vector2d(bodyWidth, bodyHeight)
  readonly property real radius: bodyHeight / 2
  readonly property real rim: isDark ? 0.50 : 0.95
  readonly property real glow: isDark ? 0.13 : 0.40
  readonly property real contour: isDark ? 0.34 : 0.16
  readonly property real shadow: 0.11
  readonly property color tint: isDark ? Qt.rgba(0.20, 0.205, 0.22, 0.46) : Qt.rgba(0.95, 0.96, 0.975, 0.62)
  fragmentShader: Qt.resolvedUrl("shaders/glass.frag.qsb")
}
