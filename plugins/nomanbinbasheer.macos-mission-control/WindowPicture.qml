import QtQuick
import QtQuick.Effects
import qs.Commons as Commons

// A window as it looks: picture, title bar, lights, corners and shadow. Drawn at full
// size and scaled by k; `skin` can be shown again elsewhere on the same screen.
Item {
  id: root
  property var mc: null
  property var w: null
  property real k: 1
  property bool live: false
  property bool loaded: true
  property real shadow: 0          // 0 as on the desktop, 1 lifted off it
  readonly property bool ready: view.item ? view.item.ready === true : false
  readonly property alias skin: skin
  readonly property real corner: w && w.full ? 0 : 14
  function renew(now) { if (view.item) { if (now) view.item.renew(); else if (view.item.ready) view.item.captureFrame() } }

  Item {
    width: root.w ? root.w.w : 0; height: root.w ? root.w.h : 0
    transformOrigin: Item.TopLeft
    scale: root.k

    RectangularShadow {
      anchors.fill: parent
      visible: root.w !== null && !root.w.full
      radius: root.corner
      blur: 28 + 40 * root.shadow
      offset.y: 8 + 14 * root.shadow
      color: Qt.rgba(0, 0, 0, 0.35 + 0.1 * root.shadow)
    }
    Item {
      id: content
      width: parent.width; height: Math.max(1, parent.height - (root.w ? root.w.bar : 0))
      Loader {
        id: view
        anchors.fill: parent
        active: root.loaded && root.w !== null
        sourceComponent: root.mc.desktop.picture
        onLoaded: {
          item.windowId = Qt.binding(function() { return root.w ? root.w.id : "" })
          item.flowing = Qt.binding(function() { return root.live && root.w !== null && !root.mc.desktop.parting[root.w.id] })
        }
      }
    }
    // Shrunk to a quarter, text needs mipmaps or it shimmers.
    ShaderEffectSource { id: skin; sourceItem: content; hideSource: true; mipmap: true; smooth: true; visible: false; width: 1; height: 1 }
    WindowSkin { anchors.fill: parent; w: root.w; source: skin; ready: root.ready }
    Text {
      visible: root.w !== null && root.w.lights === "bar"
      height: root.w ? root.w.bar : 0; width: Math.max(0, parent.width - 160)
      anchors.horizontalCenter: parent.horizontalCenter
      horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
      text: root.w ? root.w.barText : ""; textFormat: Text.PlainText; elide: Text.ElideRight
      color: Qt.rgba(0.949, 0.957, 0.98, 0.92)
      font { family: root.mc.uiFont; pixelSize: 12; weight: Font.DemiBold }
    }
    Rectangle { visible: root.w !== null && root.w.plate !== ""; x: 7; y: 9; width: 62; height: 24; radius: 6; color: root.w && root.w.plate || "transparent" }
    Lights {
      active: root.w !== null && root.w.order === 0
      readonly property bool inbar: root.w !== null && root.w.lights === "bar"
      visible: root.w !== null && root.w.lights !== ""
      x: inbar ? 12 : 15; y: inbar ? 8 : 16
    }
  }
}
