import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.Commons as Commons

// The glass band along the top with a live picture of every desktop.
Item {
  id: root
  property var stage: null
  property var mc: null
  property var hit: null
  readonly property var over: mc.over && mc.over.mon === stage.name && mc.over.cell ? mc.over : null
  clip: true

  // Frosted: a tiny copy of the wallpaper, stretched, is already a blur.
  Image {
    width: root.stage.width; height: root.stage.height
    source: root.mc.paper.source
    sourceSize: Qt.size(48, 30)
    fillMode: Image.PreserveAspectCrop
    smooth: true; asynchronous: true; retainWhileLoading: true
  }
  Rectangle {
    anchors.fill: parent
    gradient: Gradient {
      GradientStop { position: 0; color: root.mc.dark ? Qt.rgba(0.115, 0.125, 0.168, 0.5) : Qt.rgba(1, 1, 1, 0.5) }
      GradientStop { position: 1; color: root.mc.dark ? Qt.rgba(0.075, 0.08, 0.11, 0.62) : Qt.rgba(0.95, 0.96, 0.985, 0.62) }
    }
  }
  Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.mc.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.1) }

  Repeater {
    model: ScriptModel { values: root.stage.ids }
    Item {
      id: cell
      required property int modelData
      readonly property int ws: modelData
      readonly property var c: root.stage.cellOf(ws) || { x: 0, y: 0, w: 1, h: 1 }
      readonly property bool here: ws === root.stage.cur
      readonly property bool hot: root.hit !== null && root.hit.ws === ws
      readonly property bool target: root.over !== null && root.over.ws === ws
      readonly property real k: c.w / root.stage.sw
      property real born: 0
      Component.onCompleted: born = 1
      Behavior on born { enabled: root.stage.fluid; NumberAnimation { duration: Commons.Style.duration(260); easing.type: Easing.OutCubic } }
      x: c.x; y: c.y; width: c.w; height: c.h
      Behavior on x { enabled: root.stage.fluid; NumberAnimation { duration: Commons.Style.duration(260); easing.type: Easing.OutCubic } }
      opacity: born
      scale: (0.7 + 0.3 * born) * (target ? 1.06 : 1)
      Behavior on scale { enabled: root.stage.fluid && cell.born === 1; NumberAnimation { duration: Commons.Style.duration(120); easing.type: Easing.OutCubic } }

      ClippingRectangle {
        anchors.fill: parent
        radius: 9
        color: Commons.Color.background
        Image {
          anchors.fill: parent
          source: root.mc.paper.source
          sourceSize: Qt.size(480, 300)
          fillMode: Image.PreserveAspectCrop
          asynchronous: true; retainWhileLoading: true; mipmap: true
        }
        Repeater {
          model: ScriptModel { values: root.stage.mon ? root.stage.mon.wins.filter(function(w) { return w.ws === cell.ws && !w.min }).map(function(w) { return w.id }) : [] }
          WindowSkin {
            required property string modelData
            readonly property var big: { var n = root.stage.thumbsCount; return root.stage.thumb(modelData) }
            w: root.stage.wmap[modelData] || null
            source: big ? big.skin : null
            visible: w !== null && source !== null
            z: w ? 1000 - Math.min(900, w.order) : 0
            x: w ? w.x * cell.k : 0; y: w ? w.y * cell.k : 0
            width: w ? w.w * cell.k : 0; height: w ? w.h * cell.k : 0
            opacity: root.mc.held && root.mc.held.id === modelData ? 0.35 : 1
          }
        }
      }
      Rectangle {
        anchors.fill: parent; anchors.margins: -3
        radius: 12
        color: "transparent"
        border.width: cell.here || cell.target || cell.hot ? 2.5 : 0
        border.color: cell.target || cell.hot ? root.mc.accent : root.mc.dark ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(0, 0, 0, 0.55)
      }
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height + 8
        text: root.mc.strings.t("desktop").arg(root.stage.numberOf(cell.ws))
        textFormat: Text.PlainText
        color: root.mc.dark ? "white" : "#1d1d1f"
        opacity: cell.here || cell.hot || cell.target ? 1 : 0.72
        font { family: root.mc.uiFont; pixelSize: 12; weight: cell.here ? Font.Bold : Font.Medium }
      }
      Rectangle {
        // Take this desktop away.
        x: -9; y: -9; width: 22; height: 22; radius: 11
        property real o: cell.hot && root.stage.ids.length > 1 ? 1 : 0
        Behavior on o { NumberAnimation { duration: Commons.Style.duration(120) } }
        opacity: o; visible: o > 0
        color: root.hit && root.hit.kind === "close" ? "#5a5d68" : "#3a3c46"
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
        Repeater { model: [45, -45]; Rectangle { required property int modelData; anchors.centerIn: parent; width: 10; height: 1.6; radius: 0.8; rotation: modelData; color: "white"; antialiasing: true } }
      }
    }
  }

  Rectangle {
    readonly property var b: root.stage.strip.plus
    readonly property bool hot: (root.hit !== null && root.hit.kind === "plus") || (root.over !== null && root.over.ws === -1)
    visible: b !== null
    x: b ? b.x : 0; y: b ? b.y : 0; width: b ? b.w : 0; height: b ? b.h : 0
    radius: 14
    scale: hot ? 1.06 : 1
    Behavior on scale { NumberAnimation { duration: Commons.Style.duration(120) } }
    color: root.over && root.over.ws === -1 ? root.mc.accent : root.mc.dark ? Qt.rgba(1, 1, 1, hot ? 0.24 : 0.12) : Qt.rgba(0, 0, 0, hot ? 0.16 : 0.07)
    border.width: 1
    border.color: root.mc.dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.12)
    Repeater { model: [0, 90]; Rectangle { required property int modelData; anchors.centerIn: parent; width: 17; height: 2; radius: 1; rotation: modelData; color: root.mc.dark ? "white" : "#1d1d1f" } }
  }
}
