import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "lib/Layout.js" as Layout
import "lib/Motion.js" as Motion

// Mission Control and App Exposé. p runs from 0, the desktop, to 1, the overview;
// fingers or a spring move it, on every screen at once. Each Stage draws one screen.
// How p follows fingers and lets go is Liftoff's (MIT, see LICENSE.liftoff).
Item {
  id: root

  property var shell: null
  property var manifest: null
  readonly property bool opened: target === 1

  // ---- state
  property var snap: ({ focused: "", mons: ({}) })
  property string mode: "mission"  // or "expose": only the windows of one app
  property string app: ""          // its class
  property string main: ""         // the screen that has the keyboard
  property bool shown: false
  property bool standby: false     // mapped and drawn once, but not to be seen
  property bool revealed: false    // the first pictures are in
  property bool fluid: false       // changes glide instead of jump
  property bool extras: false      // pictures of windows on other desktops too
  property real p: 0
  property real vel: 0
  property int target: 0
  property string query: ""
  property string sel: ""          // the window under the pointer or the arrow keys
  property string front: ""        // the one just picked: on top while landing
  property var added: ({})         // screen -> desktops made with +, still empty
  property bool touched: false     // something moved or switched: say where we land
  readonly property bool gather: mode === "expose" || query !== ""
  readonly property bool still: Commons.Style.duration(100) === 0
  readonly property bool dark: Commons.Color.popups.background.hslLightness < 0.5
  readonly property color accent: "#0A84FF"
  readonly property string uiFont: "Adwaita Sans"

  readonly property alias desktop: desktop
  readonly property alias icons: icons
  readonly property alias paper: paper
  readonly property alias strings: strings
  Desktop {
    id: desktop
    onChanged: root.follow()
    onRested: if (root.shown) root.follow(); else root.prepare()
    onToggled: function(mode) { root.toggle(mode) }
    onCloseKey: root.closeOne(root.sel)
    onMoveKey: function(slot) { root.moveOne(root.sel, slot) }
    onFocused: function(id) { root.keep(id) }
    onSwipe: function(kind, a, b) { root.swipe(kind, a, b) }
  }
  Icons { id: icons }
  Wallpaper { id: paper }
  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Variants {
    id: stages
    model: Quickshell.screens
    Stage { required property var modelData; screen: modelData; mc: root }
  }
  function all() { return stages.instances }
  function stageOf(name) { return all().find(function(s) { return s.name === name }) || null }
  function stageAt(gx, gy) { return all().find(function(s) { var m = s.mon; return m && gx >= m.x && gx < m.x + m.w && gy >= m.y && gy < m.y + m.h }) || null }
  function win(id) {
    if (id) for (var k in snap.mons) { var w = snap.mons[k].wins.find(function(x) { return x.id === id }); if (w) return w }
    return null
  }
  function monOf(id) { for (var k in snap.mons) if (snap.mons[k].wins.some(function(w) { return w.id === id })) return snap.mons[k]; return null }
  function wins(m) { return m ? m.wins : [] }
  function on(m, ws) { return wins(m).filter(function(w) { return w.ws === ws && !w.min }) }
  // The one used last.
  function favourite(m, ws) { return on(m, ws).reduce(function(a, w) { return !a || w.order < a.order ? w : a }, null) }
  function match(w) {
    if (mode === "expose" && w.cls !== app) return false
    return query === "" || (w.title + " " + w.cls).toLowerCase().indexOf(query.toLowerCase()) !== -1
  }

  // ---- what the desktop looks like
  function take(s) {
    snap = s
    if (!s.mons[main]) main = s.focused
    all().forEach(function(st) { st.take(s.mons[st.name] || null) })
    if (sel && !win(sel)) sel = ""
  }
  function follow() { if (shown) { take(desktop.snapshot()); wake() } }
  // Making the windows, picturing every app and drawing it all for the first time
  // takes far longer than a flick. So it is kept standing by, unseen.
  function prepare() {
    if (shown) return
    take(desktop.snapshot())
    standby = true
  }
  Timer { id: linger; interval: 60000; onTriggered: if (!root.shown) root.extras = false }
  Timer { id: extrasSoon; interval: 60; onTriggered: root.extras = root.shown }

  // ---- opening and closing
  function begin(kind) {
    if (shown && (p > 0.02 || target === 1)) return true
    var s = desktop.snapshot(), m = s.mons[s.focused]
    if (!m) return false
    var last = favourite(m, m.cur)
    fluid = false; revealed = false; drawn = 0
    vel = 0; lag = 0; lagVel = 0
    mode = kind; app = kind === "expose" && last ? last.cls : ""
    query = ""; sel = ""; front = ""; added = ({}); touched = false; moved = false
    held = null; carrying = false; going = null; chosen = null; landing = null
    again.stop(); linger.stop()
    main = s.focused
    take(s)
    shown = true
    desktop.watching = true
    all().forEach(function(st) { st.fresh() })
    desktop.refresh()
    revealLate.restart()
    wake()
    maybeReveal()
    return true
  }
  function maybeReveal() {
    if (!shown || revealed || !all().every(function(st) { return st.ready() })) return
    show()
  }
  function show() { revealed = true; extrasSoon.restart(); wake() }
  // Never wait long: a flash of nothing is still better than a dead trackpad.
  Timer { id: revealLate; interval: 150; onTriggered: if (root.shown && !root.revealed) root.show() }
  function hide() {
    shown = false; revealed = false; fluid = false
    revealLate.stop(); extrasSoon.stop()
    if (chosen && !chosen.id && target === 0) desktop.dropFocus()
    desktop.watching = false
    query = ""; sel = ""; added = ({}); mode = "mission"; front = ""
    linger.restart()
    prepare()
  }
  property real openW: 29
  property real closeW: 32
  function aim(to, speed, pace) {
    target = to
    swiping = false // a key or a click takes over from fingers
    closeW = pace || 32
    // A slow swipe settles gently, a flick or a key wants to be there.
    var flick = to && speed !== undefined ? Math.max(0, Math.min(1, (speed - 1.2) / 2.2)) : 0
    if (to) openW = speed === undefined ? 22 : 17 + 25 * flick
    vel = Motion.landing(speed === undefined ? vel : speed * (1 + 0.6 * flick), to - p, to ? openW : closeW)
    if (to === 0 && p <= 0 && vel < 0) vel = 0
    if (to) going = null
    desktop.setOpen(to === 1)
    wake()
  }
  function open(payload) {
    var kind = "mission"
    try { if (JSON.parse(payload || "{}").mode === "expose") kind = "expose" } catch (e) {}
    if (target === 1 && kind !== mode) { swap(kind); return }
    if (begin(kind)) aim(1)
  }
  function close() { if (shown && target === 1) leave() }
  function toggle(kind) {
    if (target !== 1) open(JSON.stringify({ mode: kind }))
    else if (kind !== mode) swap(kind)
    else leave()
  }
  // From one to the other without going back to the desktop.
  function swap(kind) {
    var m = snap.mons[snap.focused], w = win(sel) || (m ? favourite(m, m.cur) : null)
    app = kind === "expose" && w ? w.cls : ""
    query = ""; sel = ""
    mode = kind
    relay()
  }
  function relay() { all().forEach(function(st) { st.relay() }) }
  onQueryChanged: { if (shown) { sel = ""; relay(); if (query !== "") sel = firstMatch() } }
  function firstMatch() {
    var best = null
    for (var k in snap.mons) snap.mons[k].wins.forEach(function(w) { if (root.match(w) && (!w.min || mode === "expose") && (!best || w.order < best.order)) best = w })
    return best ? best.id : ""
  }
  // Back to where we are.
  function leave(speed) {
    flush(); held = null; carrying = false
    var m = snap.mons[snap.focused], w = m ? favourite(m, m.cur) : null
    query = ""
    if (m) {
      if (touched) commit({ ws: m.cur, mon: m.name, id: w ? w.id : "", to: null })
      else chosen = { id: w ? w.id : "", until: Date.now() + 700, tries: 0 }
    }
    aim(0, speed)
  }
  // Go to a window. One that hangs somewhere no screen shows comes back onto it.
  function pick(id) {
    var w = win(id), m = monOf(id), to = null
    if (!w || !m) return
    flush()
    front = id
    if (w.min) {
      desktop.restore(id)
      chosen = null
      query = ""
      aim(0, -6, 38)
      return
    }
    if (w.floating && !w.full) {
      var r = Layout.rescue(w, m.area)
      if (r) {
        to = { x: m.x + r.x, y: m.y + r.y + w.bar, w: r.w, h: r.h - w.bar }
        desktop.putAt[id] = Object.assign({ until: Date.now() + 1000 }, to)
      }
    }
    if (w.ws !== m.cur) desktop.wentTo[m.name] = { ws: w.ws, until: Date.now() + 700 }
    commit({ ws: w.ws, mon: m.name, id: id, to: to })
    query = ""
    follow()
    aim(0, -6, 38)
  }
  function goTo(name, ws) {
    var m = snap.mons[name]
    if (!m || !(ws > 0)) return
    flush()
    var w = favourite(m, ws)
    query = ""
    if (ws !== m.cur) desktop.wentTo[name] = { ws: ws, until: Date.now() + 700 }
    commit({ ws: ws, mon: name, id: w ? w.id : "", to: null })
    follow()
    aim(0, -6, 38)
  }
  // Letting go of the keyboard can make Hyprland focus the window we came from, or
  // the one under the pointer, and take its desktop back with it. So say where we
  // land again once the keyboard is free, and once more if it happens anyway.
  property var going: null
  property var chosen: null
  function commit(g) {
    touched = true
    going = g
    send()
    chosen = { id: g.id, until: Date.now() + 700, tries: 0 }
    again.restart()
  }
  function send() {
    if (going.id) desktop.focusWindow(going.id, going.to)
    else desktop.focusWorkspace(going.ws, going.mon)
  }
  Timer {
    id: again
    interval: 60
    onTriggered: {
      if (!root.going || root.target !== 0 || root.swiping) return
      root.going.to = null
      root.send()
      if (!root.going.id) desktop.dropFocus()
    }
  }
  function keep(id) {
    if (!chosen || !id || id === chosen.id) return
    if (target === 1 || swiping || Date.now() > chosen.until || chosen.tries++ > 5) { chosen = null; return }
    var c = chosen
    Qt.callLater(function() { if (root.chosen === c) { if (c.id) desktop.focusWindow(c.id, null); else desktop.dropFocus() } })
  }
  Timer {
    // The native plugin has to keep hearing that the overview is up.
    interval: 2000; repeat: true
    running: root.shown && root.target === 1
    onTriggered: desktop.setOpen(true)
  }

  // ---- desktops
  // Another one, with the overview still up.
  function visit(name, ws) {
    var m = snap.mons[name]
    if (!m || ws === m.cur) return
    touched = true
    sel = ""
    desktop.focusWorkspace(ws, name)
    follow()
  }
  function beside(name, by) {
    var st = stageOf(name)
    if (!st) return
    var i = st.ids.indexOf(st.cur) + by
    if (i >= 0 && i < st.ids.length) visit(name, st.ids[i])
  }
  function add(name) {
    var m = snap.mons[name], st = stageOf(name)
    if (!m || !st) return 0
    var n = Layout.free(desktop.used().concat(st.ids), m.block)
    if (!n) return 0
    var next = Object.assign({}, added)
    next[name] = (next[name] || []).concat([n])
    added = next
    st.take(m)
    return n
  }
  // Takes a desktop away; its windows go to the one next to it.
  function remove(name, ws) {
    var m = snap.mons[name], st = stageOf(name)
    if (!m || !st || st.ids.length < 2) return
    var i = st.ids.indexOf(ws), to = st.ids[i > 0 ? i - 1 : 1]
    touched = true
    on(m, ws).forEach(function(w) { desktop.moveWindow(w.id, to, name) })
    var next = Object.assign({}, added)
    next[name] = (next[name] || []).filter(function(n) { return n !== ws })
    // Hyprland drops an empty desktop only once it is out of sight, and one we
    // now stand on may be empty itself.
    if (m.cur === ws) desktop.focusWorkspace(to, name)
    added = next
    follow()
  }
  function closeOne(id) { if (target === 1 && id && win(id) && !desktop.parting[id]) desktop.closeWindow(id) }
  function moveOne(id, slot) {
    var m = monOf(id)
    if (target !== 1 || !m || !(slot > 0)) return
    var ws = m.block * 10 + slot
    if (win(id).ws === ws) return
    sel = ""; touched = true
    desktop.moveWindow(id, ws, m.name)
    follow()
  }

  // ---- dragging a window
  property var held: null          // { id, from, fx, fy } and where in it the pointer has hold
  property bool carrying: false    // it follows the pointer
  property point at: Qt.point(0, 0) // the pointer, in layout coordinates
  readonly property var over: held && carrying ? dropAt(at.x, at.y) : null
  readonly property real dragWide: 260
  property var landing: null       // { id, stage, x, y, k, ws, mon }: on its way into a desktop
  function dropAt(gx, gy) {
    var st = stageAt(gx, gy)
    if (!st) return null
    var hit = st.barHit(gx - st.mon.x, gy - st.mon.y), w = win(held.id)
    if (hit && (hit.kind === "cell" || hit.kind === "close")) return w && w.ws === hit.ws ? null : { mon: st.name, ws: hit.ws, cell: true }
    if (hit && hit.kind === "plus") return { mon: st.name, ws: -1, cell: true }
    return st.name === held.from ? null : { mon: st.name, ws: st.cur, cell: false }
  }
  function lift(id, from, fx, fy) { held = { id: id, from: from, fx: fx, fy: fy }; carrying = true; sel = "" }
  function drop() {
    var h = held, o = over
    if (!h) return
    if (o) {
      var ws = o.ws > 0 ? o.ws : add(o.mon), st = stageOf(o.mon), src = stageOf(h.from), w = win(h.id)
      if (ws && st && src && w) {
        var c = o.cell ? st.cellOf(ws) : null, k = c ? c.w / st.mon.w : 0.25
        // Into its place in the small picture of that desktop.
        var x = c ? c.x + w.x * k : at.x - st.mon.x - h.fx * w.w * k, y = c ? c.y + w.y * k : at.y - st.mon.y - h.fy * w.h * k
        landing = { id: h.id, x: x + st.mon.x - src.mon.x, y: y + st.mon.y - src.mon.y, k: k, ws: ws, mon: o.mon }
        landed.restart()
        touched = true
      }
    }
    carrying = false
    held = null
  }
  function flush() {
    if (!landing) return
    landed.stop()
    var l = landing
    desktop.moveWindow(l.id, l.ws, l.mon)
    take(desktop.snapshot())
    landing = null
  }
  Timer { id: landed; interval: root.still ? 1 : 190; onTriggered: root.flush() }

  // ---- the swipe
  property bool swiping: false
  property bool coasted: false // let go already, though the trackpad has not said so
  property real pull: 0
  property real speed: 0       // trackpad px per ms, towards opening is positive
  property real stamp: 0
  property real back: 0
  property var side: null      // the stage being pushed sideways
  readonly property int way: mode === "expose" ? -1 : 1 // App Exposé opens downwards
  readonly property real travel: Motion.TRAVEL.medium

  function swipe(kind, a, b) {
    if (kind.indexOf("begin-") === 0) {
      var k = kind.slice(6)
      flick.stop(); coasted = false; speed = 0; stamp = 0; back = 0; side = null
      if (held) return
      if (k === "h") {
        if (target === 1 && !gather) { side = all().find(function(s) { return s.hovered }) || stageOf(main); if (side) side.push(0, true) }
        return
      }
      if (!begin(k === "d" ? "expose" : "mission")) return
      grab()
    } else if (kind === "update") {
      if (side) sideways(a, b); else swipeMove(a * way, b)
    } else if (kind === "end") {
      flick.stop(); coasted = false
      if (side) { side.release(a ? 0 : speed); side = null }
      else if (swiping) { if (a) speed = 0; release() }
    }
  }
  function sideways(px, ms) {
    var dt = stamp ? Math.max(4, Math.min(40, ms - stamp)) : 8
    stamp = ms
    speed += (px / dt - speed) * 0.45
    side.push(px, false)
    wake()
  }
  property real lag: 0         // how far the drawing is behind the fingers
  property real lagVel: 0
  function grab() { pull = Motion.unrubber(p); lag = 0; lagVel = 0; vel = 0; swiping = true; coasted = false }
  function swipeMove(up, ms) {
    var dt = stamp ? Math.max(4, Math.min(40, ms - stamp)) : 8
    stamp = ms
    if (coasted) {
      // Fingers lift one by one and drag a few px doing it. Only a clear turn
      // back means they are still in charge.
      back += up * (target ? -1 : 1)
      if (back < 14) return
      back = 0
      grab()
    }
    if (!swiping) return
    speed += (up / dt - speed) * 0.45
    pull = Math.max(0, Math.min(1.6, pull + up / travel))
    if (drawn >= 2) p = Math.max(0, Motion.rubber(pull) + lag)
    if (Math.abs(speed) > 1) flick.restart(); else flick.stop()
    wake()
  }
  // A quick swipe that goes quiet has been let go: carry it on rather than hang for
  // the 20 to 70 ms the trackpad takes to be sure.
  Timer { id: flick; interval: 20; onTriggered: if (root.swiping) { root.release(); root.coasted = true; root.back = 0 } }
  function release() {
    swiping = false
    var v = Motion.clampSpeed(speed * 1000 / travel), late = drawn < 2
    lag = 0; lagVel = 0
    if (Motion.releaseOpens(Motion.rubber(pull), v)) { aim(1, p > 1 ? 0 : v); if (late) vel = Math.min(vel, 9) }
    else leave(late ? 0 : v)
  }

  // ---- every frame, while something moves
  property int drawn: 0
  function wake() { if (shown) tick.running = true }
  FrameAnimation { id: tick; running: false; onTriggered: root.step(Math.min(0.05, frameTime)) }
  function step(dt) {
    var busy = false, s
    if (drawn < 2) {
      if (revealed) drawn++
      if (drawn < 2 && (swiping || target === 1)) return
      if (swiping) { lag = p - Motion.rubber(pull); lagVel = 0 }
      fluid = !still
    }
    if (swiping) {
      if (lag !== 0) {
        s = still ? [0, 0] : Motion.spring(lag, lagVel, 22, dt)
        lag = s[0]; lagVel = s[1]
        if (Math.abs(lag) > 0.0005 || Math.abs(lagVel) > 0.005) busy = true; else lag = lagVel = 0
        p = Math.max(0, Motion.rubber(pull) + lag)
      }
    } else {
      s = still ? [0, 0] : Motion.spring(p - target, vel, target ? openW : closeW, dt)
      if (Math.abs(s[0]) > 0.0004 || Math.abs(s[1]) > 0.004) { p = target + s[0]; vel = s[1]; busy = true }
      else { p = target; vel = 0 }
    }
    all().forEach(function(st) { if (st.step(dt)) busy = true })
    if (busy) return
    tick.running = false
    if (p === 0 && target === 0 && !swiping) hide()
  }

  // ---- keys and pointer
  property bool moved: false       // the pointer did something since we opened
  function hover(id) { if (id !== sel) sel = id }
  function arrow(dx, dy) {
    var m = monOf(sel) || snap.mons[main], st = m ? stageOf(m.name) : null
    if (!st) return
    var rects = st.rects()
    if (!sel || !rects[sel]) {
      var f = m && !gather ? favourite(m, m.cur) : null
      sel = f && rects[f.id] ? f.id : Object.keys(rects)[0] || ""
      return
    }
    var to = Layout.nearest(rects, sel, dx, dy)
    if (to) sel = to
    else if (dx && !gather) beside(st.name, dx)
  }
  function cycle(by) {
    if (mode === "expose") {
      var seen = [], list = []
      for (var k in snap.mons) list = list.concat(snap.mons[k].wins)
      list.sort(function(a, b) { return a.order - b.order }).forEach(function(w) { if (w.cls && seen.indexOf(w.cls) === -1) seen.push(w.cls) })
      if (!seen.length) return
      // By name, or stepping through them would shuffle the order underneath.
      seen.sort()
      app = seen[(seen.indexOf(app) + by + seen.length) % seen.length]
      sel = ""; query = ""
      relay()
      return
    }
    var st = stageOf(main), ids = st ? Object.keys(st.rects()) : []
    if (ids.length) sel = ids[(ids.indexOf(sel) + (sel ? by : by > 0 ? 1 : 0) + ids.length) % ids.length]
  }
  function key(event) {
    var k = event.key, m = snap.mons[main]
    event.accepted = true
    if (target !== 1) return
    var plain = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
    if (k === Qt.Key_Escape) {
      if (held) { carrying = false; held = null } else if (query !== "") query = ""; else leave()
    } else if (k === Qt.Key_Left) arrow(-1, 0)
    else if (k === Qt.Key_Right) arrow(1, 0)
    else if (k === Qt.Key_Up) arrow(0, -1)
    else if (k === Qt.Key_Down) arrow(0, 1)
    else if (k === Qt.Key_Tab) cycle(1)
    else if (k === Qt.Key_Backtab) cycle(-1)
    else if (k === Qt.Key_Return || k === Qt.Key_Enter) { if (sel) pick(sel); else if (query === "") leave() }
    else if (k === Qt.Key_Backspace) query = event.modifiers & Qt.ControlModifier ? "" : query.slice(0, -1)
    else if (plain && query === "" && k >= Qt.Key_0 && k <= Qt.Key_9 && m) goTo(main, m.block * 10 + (k === Qt.Key_0 ? 10 : k - Qt.Key_0))
    else if (plain && event.text.length === 1 && event.text >= " " && event.text !== "\x7f" && (query !== "" || event.text !== " ")) query += event.text
    else event.accepted = false
  }
}
