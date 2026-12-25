import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons as Commons
import "lib/Layout.js" as Layout
import "lib/Motion.js" as Motion

// One screen of the overview: its windows, spread out desktop by desktop, and the
// Spaces bar along the top.
PanelWindow {
  id: root

  property var mc: null
  readonly property string name: screen ? screen.name : ""
  property var mon: null
  property int cur: 1
  property var ids: [1]
  property var wmap: ({})
  property var spots: ({})
  readonly property bool fluid: mc.fluid
  readonly property int thumbsCount: thumbs.count
  function numberOf(ws) { return Layout.label(ws, mon ? mon.block : 0) }
  readonly property real p: mc.p
  readonly property real seen: Math.max(0, Math.min(1, p)) // for whatever fades in
  readonly property bool hovered: pointer.containsMouse

  readonly property bool mapped: mon !== null && (mc.shown || (mc.standby && !mon.full)) && !again.running
  visible: mapped
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Ignore
  color: "transparent"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.namespace: "omarchy-macos-mission-control"
  WlrLayershell.keyboardFocus: mc.target === 1 && mc.main === name ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
  // Until it is opening it is not there as far as the pointer is concerned.
  mask: Region { width: root.mc.target === 1 ? root.width : 0; height: root.mc.target === 1 ? scene.height : 0 }
  // Menus that opened after us lie on top of us. Coming back puts us above them.
  Timer { id: again; interval: 1 }

  readonly property real sw: mon ? mon.w : 1
  readonly property real sh: mon ? mon.h : 1
  readonly property var strip: Layout.spaces(ids.length, sw, sh)
  readonly property var room: {
    var top = strip.height + 22, side = 44, low = (mon ? mon.res.b : 0) + 26
    return { x: side, y: top, w: Math.max(1, sw - 2 * side), h: Math.max(1, sh - top - low) }
  }
  readonly property real page: sw + 60

  // ---- where everything goes
  function take(m) {
    if (!m) { mon = null; wmap = {}; spots = {}; return }
    var had = ids, was = cur, more = (mc.added[name] || []).filter(function(n) { return m.ids.indexOf(n) === -1 })
    var next = m.ids.concat(more).sort(function(a, b) { return a - b }), map = {}
    m.wins.forEach(function(w) { map[w.id] = w })
    // A desktop that appears or goes before this one moves its place along.
    var a = had.indexOf(was), b = next.indexOf(was)
    if (a !== -1 && b !== -1) { pos += b - a; from += b - a }
    mon = m; wmap = map
    if (JSON.stringify(next) !== JSON.stringify(had)) ids = next
    cur = m.cur
    if (!mc.shown || mc.p <= 0.001 && !mc.revealed) { pos = ids.indexOf(cur); posV = 0 }
    relay()
  }
  function shows(w) { return mc.gather ? mc.match(w) && (!w.min || mc.mode === "expose") : !w.min }
  function relay() {
    if (!mon) return
    var out = {}, A = room, l = mon.wins.filter(shows)
    if (mc.gather) out = Layout.spread(l, A)
    else ids.forEach(function(ws) { Object.assign(out, Layout.spread(l.filter(function(w) { return w.ws === ws }), A)) })
    spots = out
  }
  // Where the windows you can see are: id -> rect
  function rects() {
    var out = {}
    for (var id in spots) { var w = wmap[id], s = spots[id]; if (w && (mc.gather || w.ws === cur)) out[id] = { x: s.x, y: s.y, w: w.w * s.k, h: w.h * s.k } }
    return out
  }
  function cellOf(ws) { return strip.cells[ids.indexOf(ws)] || null }

  // ---- from desktop to desktop: which one is in the middle, 1.5 is halfway
  property real pos: 0
  property real posV: 0
  property bool pushed: false
  property real from: 0
  property real raw: 0
  function push(px, first) {
    if (first) { pushed = true; from = ids.indexOf(cur); raw = pos; posV = 0; return }
    raw += px / 300
    var lo = Math.max(0, from - 1), hi = Math.min(ids.length - 1, from + 1)
    pos = raw < lo ? lo - give(lo - raw) : raw > hi ? hi + give(raw - hi) : raw
  }
  function give(x) { return 0.12 * (1 - 1 / (x / 0.3 + 1)) }
  function release(speed) {
    if (!pushed) return
    pushed = false
    var v = Math.max(-7, Math.min(7, speed * 1000 / 300)), lo = Math.max(0, from - 1), hi = Math.min(ids.length - 1, from + 1)
    var to = Math.max(lo, Math.min(hi, Math.round(pos + v * 0.12)))
    posV = Motion.landing(v, to - pos, 20)
    if (ids[to] !== cur) mc.visit(name, ids[to])
    mc.wake()
  }
  function step(dt) {
    if (pushed) return false
    var to = Math.max(0, ids.indexOf(cur))
    if (pos === to && posV === 0) return false
    var s = mc.still ? [0, 0] : Motion.spring(pos - to, posV, 17, dt)
    if (Math.abs(s[0]) < 0.0004 && Math.abs(s[1]) < 0.004) { pos = to; posV = 0; return false }
    pos = to + s[0]; posV = s[1]
    return true
  }

  // ---- pictures
  function thumb(id) { for (var i = 0; i < thumbs.count; i++) { var t = thumbs.itemAt(i); if (t && t.modelData === id) return t } return null }
  function fresh() {
    if (mapped && mc.desktop.above > 0) again.restart()
    for (var i = 0; i < thumbs.count; i++) { var t = thumbs.itemAt(i); if (t && t.w) t.renew(t.w.ws === cur) }
  }
  function ready() {
    if (!mon) return true
    if (!backingWindowVisible || !backdrop.ok) return false
    var l = mc.on(mon, cur)
    if (thumbs.count < l.length) return false
    for (var i = 0; i < thumbs.count; i++) { var t = thumbs.itemAt(i); if (t && t.w && t.w.ws === cur && !t.w.min && !t.ready) return false }
    return true
  }
  onBackingWindowVisibleChanged: mc.maybeReveal()

  // ---- what is under the pointer
  function inside(r, x, y) { return r && x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h }
  function barHit(x, y) {
    if (y > strip.height) return null
    if (strip.plus && inside(strip.plus, x, y)) return { kind: "plus" }
    for (var i = 0; i < ids.length; i++) {
      var c = strip.cells[i]
      if (ids.length > 1 && inside({ x: c.x - 9, y: c.y - 9, w: 24, h: 24 }, x, y)) return { kind: "close", ws: ids[i] }
      if (inside({ x: c.x - 4, y: 0, w: c.w + 8, h: strip.height }, x, y)) return { kind: "cell", ws: ids[i] }
    }
    return { kind: "bar" }
  }
  function windowAt(x, y) {
    if (y <= strip.height) return ""
    var r = rects(), best = "", z = -1
    for (var id in r) {
      var t = thumb(id)
      // As drawn, which may still be on its way.
      if (t && inside({ x: t.dx, y: t.dy, w: t.w ? t.w.w * t.dk : 0, h: t.w ? t.w.h * t.dk : 0 }, x, y) && t.z > z) { best = id; z = t.z }
    }
    return best
  }

  Item {
    id: scene
    width: root.width
    // A dock that keeps its own room stays where it is.
    height: root.height - (root.mon ? root.mon.res.b : 0)
    clip: true
    // Standing by it is still drawn, once, too faint to change a single pixel:
    // that is what gets everything loaded.
    opacity: root.mc.revealed ? 1 : 0.0015
    focus: true
    Keys.onPressed: function(event) { root.mc.key(event) }

    // The wallpaper hides the real windows from the first frame. Over the menu
    // bar it comes in slowly.
    Item {
      id: backdrop
      readonly property bool ok: paper.status !== Image.Loading
      y: 0; width: parent.width; height: parent.height
      readonly property real menu: root.mon ? root.mon.res.t : 0
      Item {
        y: backdrop.menu; width: parent.width; height: parent.height - y; clip: true
        Rectangle { anchors.fill: parent; color: Commons.Color.background }
        Image {
          id: paper
          y: -parent.y; width: root.width; height: root.height
          source: root.mc.paper.source
          sourceSize: Qt.size(Math.ceil(root.width * root.devicePixelRatio), Math.ceil(root.height * root.devicePixelRatio))
          fillMode: Image.PreserveAspectCrop
          retainWhileLoading: true
          asynchronous: true
          onStatusChanged: root.mc.maybeReveal()
        }
      }
      Item {
        width: parent.width; height: backdrop.menu; clip: true
        opacity: Math.min(1, root.seen * 2.5)
        visible: opacity > 0
        Image { width: root.width; height: root.height; source: paper.source; sourceSize: paper.sourceSize; fillMode: Image.PreserveAspectCrop; asynchronous: true; retainWhileLoading: true }
      }
    }

    MouseArea {
      id: pointer
      anchors.fill: parent
      enabled: root.mc.target === 1
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton
      property point start: Qt.point(-1, -1)
      property string down: ""
      property var hit: null
      property bool dragging: false
      function see(x, y) {
        root.mc.at = Qt.point(root.mon.x + x, root.mon.y + y)
        if (pressed || dragging) return
        hit = root.barHit(x, y)
        root.mc.hover(hit ? "" : root.windowAt(x, y))
      }
      onEntered: if (!root.mc.moved) start = Qt.point(mouseX, mouseY)
      onExited: { if (!pressed) hit = null }
      onPositionChanged: function(e) {
        if (!root.mon) return
        // The overview opening under a pointer at rest is not pointing.
        if (!root.mc.moved) {
          if (start.x < 0) start = Qt.point(e.x, e.y)
          if (Math.hypot(e.x - start.x, e.y - start.y) < 3) return
          root.mc.moved = true
        }
        if (pressed && !dragging && down !== "" && Math.hypot(e.x - start.x, e.y - start.y) > 7) {
          var t = root.thumb(down)
          if (t && t.w && t.dk > 0) {
            dragging = true
            root.mc.at = Qt.point(root.mon.x + e.x, root.mon.y + e.y)
            root.mc.lift(down, root.name, Math.max(0, Math.min(1, (start.x - t.dx) / (t.w.w * t.dk))), Math.max(0, Math.min(1, (start.y - t.dy) / (t.w.h * t.dk))))
          }
        }
        see(e.x, e.y)
      }
      onPressed: function(e) {
        if (!root.mon) return
        root.mc.moved = true
        hit = root.barHit(e.x, e.y)
        down = hit ? "" : root.windowAt(e.x, e.y)
        start = Qt.point(e.x, e.y)
      }
      onCanceled: { if (dragging) { root.mc.carrying = false; root.mc.held = null } dragging = false; down = "" }
      onReleased: function(e) {
        if (!root.mon) return
        var was = down
        down = ""
        if (dragging) { dragging = false; root.mc.at = Qt.point(root.mon.x + e.x, root.mon.y + e.y); root.mc.drop(); return }
        var now = root.barHit(e.x, e.y)
        if (hit) {
          if (!now || now.kind !== hit.kind || now.ws !== hit.ws) return
          if (now.kind === "plus") root.mc.add(root.name)
          else if (now.kind === "close") root.mc.remove(root.name, now.ws)
          else if (now.kind === "cell") root.mc.goTo(root.name, now.ws)
        } else if (was !== "") { if (root.windowAt(e.x, e.y) === was) root.mc.pick(was) }
        else if (!now && root.windowAt(e.x, e.y) === "") root.mc.leave()
      }
      property real turned: 0
      onWheel: function(e) {
        // Two fingers sideways, or a wheel over the bar.
        var d = Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) ? -e.angleDelta.x : hit ? -e.angleDelta.y : 0
        if (!d || root.mc.gather || root.mc.held) return
        turned = turned * d < 0 ? d : turned + d
        if (Math.abs(turned) < 120 || wheelRest.running) return
        root.mc.beside(root.name, turned > 0 ? 1 : -1)
        turned = 0
        wheelRest.restart()
      }
      Timer { id: wheelRest; interval: 320; onTriggered: pointer.turned = 0 }
    }

    // ---- windows
    Item {
      anchors.fill: parent
      // A window that is carried goes over the bar, not under it.
      z: root.mc.held || root.mc.landing ? 40 : 0
      Repeater {
        id: thumbs
        model: ScriptModel { values: root.mon ? root.mon.wins.map(function(w) { return w.id }) : [] }
        onCountChanged: Qt.callLater(root.mc.maybeReveal)
        WindowThumb { required property string modelData; id: one; stage: root; mc: root.mc; windowId: modelData }
      }
    }

    // ---- nothing here
    Text {
      anchors.centerIn: parent
      anchors.verticalCenterOffset: root.strip.height / 2
      readonly property bool none: root.mc.gather && Object.keys(root.spots).length === 0
      property bool search: false
      onNoneChanged: if (none) search = root.mc.query !== ""
      opacity: none ? root.seen : 0
      visible: opacity > 0
      Behavior on opacity { enabled: root.fluid; NumberAnimation { duration: Commons.Style.duration(160) } }
      text: root.mc.strings.t(search ? "noMatches" : "noWindows")
      color: "white"
      style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.35)
      font { family: root.mc.uiFont; pixelSize: 26; weight: Font.DemiBold }
    }

    SpacesBar {
      stage: root; mc: root.mc
      width: root.width; height: root.strip.height
      y: -height * (1 - Math.min(1, root.p)) - (root.p <= 0 ? 4 : 0)
      hit: pointer.dragging ? null : pointer.hit
    }

    // A window from the other screen, held over this one.
    Loader {
      readonly property var w: root.mc.held && root.mc.held.from !== root.name ? root.mc.win(root.mc.held.id) : null
      active: w !== null && root.mon !== null
      z: 50
      sourceComponent: Item {
        id: ghost
        readonly property var w: parent.w
        readonly property real k: w ? Math.min(1, root.mc.dragWide / w.w) : 1
        x: root.mc.at.x - root.mon.x - (root.mc.held ? root.mc.held.fx * w.w * k : 0)
        y: root.mc.at.y - root.mon.y - (root.mc.held ? root.mc.held.fy * w.h * k : 0)
        width: w ? w.w * k : 0; height: w ? w.h * k : 0
        WindowPicture { anchors.fill: parent; mc: root.mc; w: ghost.w; k: ghost.k; live: true; shadow: 1 }
      }
    }

    // ---- search
    Rectangle {
      readonly property bool on: root.mc.query !== "" && root.mc.main === root.name
      property string text: ""
      Connections { target: root.mc; function onQueryChanged() { if (root.mc.query !== "") find.parent.text = root.mc.query } }
      anchors.horizontalCenter: parent.horizontalCenter
      y: parent.height - height - 34 + (on ? 0 : 12)
      opacity: on ? root.seen : 0
      visible: opacity > 0
      Behavior on opacity { NumberAnimation { duration: Commons.Style.duration(140) } }
      Behavior on y { NumberAnimation { duration: Commons.Style.duration(180); easing.type: Easing.OutCubic } }
      width: Math.min(parent.width * 0.6, Math.max(260, find.implicitWidth + 62)); height: 44; radius: 22
      color: root.mc.dark ? Qt.rgba(0.115, 0.125, 0.168, 0.9) : Qt.rgba(0.955, 0.965, 0.985, 0.92)
      border.width: 1
      border.color: root.mc.dark ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(0, 0, 0, 0.12)
      Image { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 17; height: 17; sourceSize: Qt.size(34, 34); source: Qt.resolvedUrl(root.mc.dark ? "assets/search-light.svg" : "assets/search-dark.svg") }
      Text {
        id: find
        x: 43; width: parent.width - 62; anchors.verticalCenter: parent.verticalCenter
        text: parent.text; textFormat: Text.PlainText; elide: Text.ElideLeft
        color: root.mc.dark ? "#f2f4fa" : "#1d1d1f"
        font { family: root.mc.uiFont; pixelSize: 17 }
      }
    }
  }
}
