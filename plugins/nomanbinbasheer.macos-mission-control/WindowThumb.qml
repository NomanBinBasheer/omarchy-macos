import QtQuick
import qs.Commons as Commons
import "lib/Layout.js" as Layout

// One window on its way between where it is and its place in the overview.
Item {
  id: root
  property var stage: null
  property var mc: null
  property string windowId: ""
  readonly property var w: stage.wmap[windowId] || null
  readonly property var spot: stage.spots[windowId] || null
  readonly property bool held: mc.held !== null && mc.held.id === windowId
  readonly property bool carried: held && mc.carrying
  readonly property var landing: mc.landing && mc.landing.id === windowId ? mc.landing : null
  readonly property bool chosen: mc.sel === windowId
  readonly property bool ready: body.ready
  readonly property alias skin: body.skin
  function renew(now) { body.renew(now) }

  // Its place: the last one it had, if it has none right now.
  property var last: null
  onSpotChanged: if (spot) last = spot
  readonly property var goal: spot || last || { x: w ? w.x : 0, y: w ? w.y : 0, k: 1 }
  readonly property real grip: w ? Math.min(goal.k, mc.dragWide / w.w) : 1

  property real vk: landing ? landing.k : held ? grip : goal.k
  property real vx: landing ? landing.x : carried ? mc.at.x - stage.mon.x - mc.held.fx * w.w * vk : goal.x
  property real vy: landing ? landing.y : carried ? mc.at.y - stage.mon.y - mc.held.fy * w.h * vk : goal.y
  // Together with the others, or on its own page.
  property real pg: mc.gather || held || landing ? 0 : 1
  property real there: spot || held || landing ? 1 : 0
  readonly property int glide: Commons.Style.duration(landing ? 190 : 300)
  Behavior on vk { enabled: root.stage.fluid; NumberAnimation { duration: root.held ? Commons.Style.duration(180) : root.glide; easing.type: Easing.OutCubic } }
  Behavior on vx { enabled: root.stage.fluid && !root.mc.carrying; NumberAnimation { duration: root.glide; easing.type: Easing.OutCubic } }
  Behavior on vy { enabled: root.stage.fluid && !root.mc.carrying; NumberAnimation { duration: root.glide; easing.type: Easing.OutCubic } }
  Behavior on pg { enabled: root.stage.fluid; NumberAnimation { duration: root.glide; easing.type: Easing.OutCubic } }
  Behavior on there { enabled: root.stage.fluid; NumberAnimation { duration: Commons.Style.duration(180) } }

  readonly property real off: w && !w.min ? pg * (stage.ids.indexOf(w.ws) - stage.pos) * stage.page : 0
  readonly property real t: Layout.zoom(mc.p, vk)
  // On the desktop only the windows of the current one are there. The others come out
  // of nowhere, a little smaller, when the overview gathers them.
  readonly property bool home: w !== null && !w.min && w.ws === stage.cur
  readonly property real dk: home || !mc.gather ? Layout.lerp(1, vk, t) : vk * (0.85 + 0.15 * stage.seen)
  readonly property real dx: (home || !mc.gather ? Layout.lerp(w ? w.x : 0, vx, t) : vx + (w ? w.w : 0) * (vk - dk) / 2) + off
  readonly property real dy: home || !mc.gather ? Layout.lerp(w ? w.y : 0, vy, t) : vy + (w ? w.h : 0) * (vk - dk) / 2
  readonly property bool inView: w !== null && dx < stage.sw + 40 && dx + w.w * dk > -40

  z: held || landing ? 2000 : mc.front === windowId ? 1500 : w ? 1000 - Math.min(900, w.order) + (w.full ? 0 : w.floating ? 40 : 0) : 0
  // Off the desktop: there as far as it has a place. On it: there if it is on it.
  opacity: w === null ? 0 : home ? Layout.lerp(1, there, stage.seen) : mc.gather || pg < 1 || w.min ? there * stage.seen : there
  visible: inView && opacity > 0

  WindowPicture {
    id: body
    x: root.dx; y: root.dy
    mc: root.mc; w: root.w; k: root.dk
    live: root.mc.shown && root.mc.revealed && root.visible
    loaded: root.w !== null && (root.w.ws === root.stage.cur && !root.w.min || root.mc.extras)
    shadow: root.held ? 1 : 0
    // Later: `ready` out here follows a moment after.
    onReadyChanged: if (ready) Qt.callLater(root.mc.maybeReveal)
  }

  // ---- pointing at it
  readonly property real bw: w ? w.w * dk : 0
  readonly property real bh: w ? w.h * dk : 0
  Rectangle {
    property real o: root.chosen && !root.held && root.mc.target === 1 ? 1 : 0
    x: root.dx - 5; y: root.dy - 5; width: root.bw + 10; height: root.bh + 10
    radius: 14 * root.dk + 5
    color: "transparent"
    border.width: 4; border.color: root.mc.accent
    opacity: o * root.stage.seen
    visible: opacity > 0
    Behavior on o { NumberAnimation { duration: Commons.Style.duration(90) } }
  }
  Item {
    // Its icon on the lower edge and its name under it.
    readonly property bool on: root.w !== null && !root.held && !root.landing && root.spot !== null && (root.chosen || root.mc.mode === "expose") && root.mc.target === 1
    property real o: on ? 1 : 0
    Behavior on o { NumberAnimation { duration: Commons.Style.duration(110) } }
    x: root.dx + root.bw / 2; y: root.dy + root.bh
    opacity: o * Math.max(0, root.stage.seen * 2 - 1)
    visible: opacity > 0
    readonly property real side: Math.max(24, Math.min(48, root.bh * 0.4))
    Image {
      x: -width / 2; y: 8 - height
      width: parent.side; height: width
      sourceSize: Qt.size(96, 96)
      source: parent.visible || root.mc.shown ? root.mc.icons.find(root.w ? root.w.cls : "") : ""
      asynchronous: true
      scale: 0.9 + 0.1 * parent.o
    }
    Rectangle {
      x: Math.round(-width / 2); y: 12
      width: Math.min(name.implicitWidth, name.widest) + 18; height: 22; radius: 11
      color: root.mc.dark ? Qt.rgba(0.08, 0.085, 0.115, 0.82) : Qt.rgba(0.97, 0.975, 0.99, 0.9)
      border.width: 0.5
      border.color: root.mc.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.1)
      Text {
        id: name
        readonly property real widest: Math.max(110, root.mc.mode === "expose" ? root.bw : Math.min(420, root.bw + 60))
        anchors.centerIn: parent
        width: Math.min(implicitWidth, widest)
        text: root.w ? root.w.title : ""; textFormat: Text.PlainText; elide: Text.ElideRight
        color: root.mc.dark ? "#f2f4fa" : "#1d1d1f"
        font { family: root.mc.uiFont; pixelSize: 12; weight: Font.DemiBold }
      }
    }
  }
}
