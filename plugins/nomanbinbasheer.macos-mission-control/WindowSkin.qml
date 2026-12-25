import QtQuick

// Draws a window's picture with its title bar strip and rounded corners.
ShaderEffect {
  property var w: null
  property var source: null
  property bool ready: true
  property vector2d size: Qt.vector2d(w ? w.w : 1, w ? w.h : 1)
  property real bar: w ? w.bar : 0
  property real radius: w && w.full ? 0 : Math.min(14, size.x / 2, size.y / 2)
  property real power: 3
  property color barColor: Qt.rgba(0.0863, 0.0902, 0.1137, 1)
  property color backing: Qt.rgba(0.09, 0.094, 0.118, 1)
  property color line: Qt.rgba(1, 1, 1, 0.13)
  fragmentShader: Qt.resolvedUrl("shaders/window.frag.qsb")
}
