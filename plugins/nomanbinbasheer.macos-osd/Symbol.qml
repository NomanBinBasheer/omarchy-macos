import QtQuick
import QtQuick.Shapes
import qs.Commons
import "Symbols.js" as Symbols

// One outline symbol. `size` is the side of the grid it is drawn on; the
// speaker keeps its measured size and its left edge at 0.
Item {
  id: symbol

  property string name: ""
  property int waves: 0
  property color ink: "#FFFFFF"
  property real size: 28
  readonly property bool speaker: name === "speaker"

  implicitWidth: speaker ? 34.5 : size
  implicitHeight: speaker ? 22.7 : size

  Shape {
    visible: !symbol.speaker
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeWidth: -1
      fillColor: symbol.ink
      fillRule: ShapePath.WindingFill
      scale: Qt.size(symbol.size / 56, symbol.size / 56)
      PathSvg { path: Symbols.paths[symbol.name] || "" }
    }
  }

  component Stroke: Shape {
    id: stroke
    property string path: ""
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeWidth: 1.9
      strokeColor: symbol.ink
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin
      PathSvg { path: stroke.path }
    }
  }

  Stroke { visible: symbol.speaker; path: Symbols.speakerBody }
  Repeater {
    model: symbol.speaker ? Symbols.speakerWaves : []
    Stroke {
      required property int index
      required property string modelData
      path: modelData
      opacity: index < symbol.waves ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    }
  }
}
