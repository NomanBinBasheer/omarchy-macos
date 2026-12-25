import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "lib/Layout.js" as Layout

// Everything Mission Control knows about, and does to, the real desktop.
// Grown out of Liftoff's HyprDesktop (MIT, see LICENSE.liftoff).
Item {
  id: root

  // Set while the overview is up: only then is it worth following changes.
  property bool watching: false

  signal changed()
  signal rested()                          // windows changed a moment ago
  signal swipe(string kind, real a, real b)
  signal toggled(string mode)
  signal closeKey()                        // Super + W while the overview is up
  signal moveKey(int slot)                 // a key that moves a window to that one of the ten
  signal focused(string id)
  signal drew(string id)                   // a window has something new to show
  property bool told: false                // and we get to hear that

  // Quickshell only keeps these lists once something is bound to them.
  readonly property var hold: [Hyprland.focusedMonitor, Hyprland.monitors.values, Hyprland.workspaces.values, Hyprland.toplevels.values]

  function plain(address) { return String(address || "").replace(/^0x/, "").toLowerCase() }

  // ---- a live picture of one window, at whatever size it is given
  readonly property Component picture: Component {
    ScreencopyView {
      property string windowId: ""
      readonly property var toplevel: root.toplevelFor(windowId)
      readonly property bool ready: hasContent
      property bool dropped: false
      captureSource: toplevel && !dropped ? toplevel.wayland : null

      // Moving pictures, but not with Quickshell's own `live`. That asks for the next
      // one the instant one is in, changed or not, for every window, all the time.
      // And asking for a window that closed a moment ago makes Hyprland end the
      // connection, which takes the whole shell down. So ask only when the window
      // has drawn something, which the native plugin tells; without it, now and then.
      property bool flowing: false
      property bool stale: true
      live: false
      onFlowingChanged: stale = true
      Connections {
        target: flowing ? root : null
        function onDrew(id) { if (id === windowId) stale = true }
      }
      Timer {
        interval: root.told ? 33 : 300
        repeat: true
        running: parent.flowing && parent.toplevel !== null && parent.hasContent && (parent.stale || !root.told)
        onTriggered: { parent.stale = false; parent.captureFrame() }
      }
      paintCursor: false
      // `ready` again once there is a picture from after this call.
      function renew() { dropped = true; dropped = false }

      // Hyprland refuses a picture when the window is resized while it is being
      // taken, and then nothing asks for another. So ask again: at once when a
      // picture is lost, and now and then while one is overdue.
      property bool lost: false
      property int tries: 0
      onHasContentChanged: {
        lost = !hasContent && !dropped
        if (hasContent) tries = 0
      }
      onToplevelChanged: tries = 0
      Timer {
        interval: parent.lost ? 30 : 400
        repeat: true
        running: parent.toplevel !== null && !root.parting[parent.windowId] && !parent.hasContent && parent.tries < 10
        onTriggered: { parent.tries++; parent.lost = false; parent.renew() }
      }
    }
  }

  // An answer from Hyprland that was on its way while a window closed makes
  // Quickshell list that window again, for good. So keep count of what is gone:
  // as it closes, and by asking what there really is once things are quiet.
  property var gone: ({})
  function windows() { return Hyprland.toplevels.values.filter(function(t) { return !root.gone[plain(t.address)] }) }
  property var asked: []
  function sweep() {
    if (census.running) return
    asked = windows().map(function(t) { return plain(t.address) })
    census.running = true
  }
  Process {
    id: census
    command: ["hyprctl", "-j", "clients"]
    stdout: StdioCollector {
      onStreamFinished: {
        var there = {}, lost = false
        try { JSON.parse(text).forEach(function(c) { there[root.plain(c.address)] = true }) } catch (e) { return }
        // Only those known before asking: a newer one is not in the answer yet.
        root.asked.forEach(function(id) { if (!there[id]) { root.gone[id] = true; lost = true } })
        root.asked = []
        if (lost) { settle.restart(); if (!root.watching) root.rested() }
      }
    }
  }
  function toplevelFor(id) {
    var all = root.windows()
    for (var i = 0; i < all.length; i++) if (plain(all[i].address) === id) return all[i]
    return null
  }

  function refresh() {
    // Asking again before its own first answers are in loses those for good.
    if (!Hyprland.monitors.values.length) return
    Hyprland.refreshMonitors()
    Hyprland.refreshWorkspaces()
    Hyprland.refreshToplevels()
  }

  // ---- title bars, which are not in a window's picture
  readonly property var selfDrawn: ["tahoe-finder", "tahoe-finder-chooser"]
  readonly property var inlineLights: ["com.t3tools.T3Code"]
  readonly property var chromes: ["google-chrome", "chromium", "brave-browser"]
  property int barHeight: 0
  property var chromeSeen: ({})
  FileView {
    // What macos-inline-lights found out about each Chrome window.
    id: chromeFile
    path: "/tmp/omarchy-chrome-csd-cache-" + root.uid + ".json"
    printErrors: false
    onLoaded: { try { var v = JSON.parse(text()); root.chromeSeen = v && typeof v === "object" ? v : {} } catch (e) {} }
  }
  property string uid: String(Quickshell.env("XDG_RUNTIME_DIR") || "").replace(/^.*\//, "") || "1000"
  function tagged(o, tag) { return (o.tags || []).some(function(t) { return String(t).replace(/\*$/, "") === tag }) }
  // "bar": a title bar above it, "inline": lights inside its own top edge, "": neither.
  function chrome(o, id) {
    var cls = String(o["class"] || "")
    if (o.fullscreen > 0 && o.fullscreen !== 1) return ""
    if (selfDrawn.indexOf(cls) !== -1) return ""
    if (inlineLights.indexOf(cls) !== -1) return "inline"
    if (chromes.indexOf(cls) !== -1) {
      var seen = chromeSeen["0x" + id]
      if (!seen || seen.csd !== false) return "inline"
    }
    return barHeight > 0 && o.floating && tagged(o, "omarchy-titlebar") && !tagged(o, "pip") ? "bar" : ""
  }

  // ---- which ten workspaces are whose, as Omarchy keeps it
  property var blocks: ({})
  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitors/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var next = {}
      text().split("\n").forEach(function(l) { var f = l.split("\t"); if (f.length >= 2 && f[1] !== "") next[f[1]] = parseInt(f[0], 10) || 0 })
      root.blocks = next
    }
  }

  // ---- what we just asked for, until Hyprland says the same
  property var movedTo: ({})   // window -> { ws, until }
  property var wentTo: ({})    // monitor -> { ws, until }
  property var putAt: ({})     // window -> { x, y, w, h, until }, in layout coordinates

  // Every screen's desktops and windows. Rects are relative to the screen; windows
  // tucked away in a group are left out, and so are special workspaces but the
  // one minimized windows wait on.
  function snapshot() {
    var now = Date.now(), all = root.windows(), mons = {}, byId = {}, home = {}
    Hyprland.monitors.values.forEach(function(m) {
      var ipc = m.lastIpcObject || {}
      if (!m.name || !m.activeWorkspace || !(m.scale > 0) || ipc.disabled) return
      var turned = (ipc.transform || 0) % 2 === 1, r = ipc.reserved || [0, 0, 0, 0]
      var w = Math.round((turned ? m.height : m.width) / m.scale), h = Math.round((turned ? m.width : m.height) / m.scale)
      var cur = m.activeWorkspace.id, want = wentTo[m.name]
      if (want) { if (want.ws === cur || now > want.until) delete wentTo[m.name]; else cur = want.ws }
      if (!(cur > 0)) return
      var block = blocks[m.name] !== undefined ? blocks[m.name] : Math.floor((cur - 1) / 10)
      mons[m.name] = byId[m.id] = {
        name: m.name, id: m.id, x: m.x, y: m.y, w: w, h: h, res: { l: r[0], t: r[1], r: r[2], b: r[3] },
        area: { x: r[0], y: r[1], w: w - r[0] - r[2], h: h - r[1] - r[3] },
        cur: cur, ids: [cur], block: block, wins: [], full: m.activeWorkspace.hasFullscreen === true
      }
    })
    Hyprland.workspaces.values.forEach(function(w) { if (w.id > 0 && w.monitor) home[w.id] = w.monitor.id })
    all.forEach(function(t) {
      var o = t.lastIpcObject, ws = o && o.workspace, id = root.plain(t.address)
      if (!o || !o.size || !o.at || !ws || o.mapped === false || !(o.size[0] > 0) || !(o.size[1] > 0)) return
      var min = ws.name === "special:minimized", n = ws.id, want = movedTo[id], at = putAt[id]
      if (o.hidden && !min) return
      if (want) { if (want.ws === n || now > want.until) delete movedTo[id]; else { n = want.ws; min = false } }
      if (!min && !(n > 0)) return
      // A window belongs to the screen its desktop is on, wherever it hangs out.
      var real = byId[o.monitor], m = !min && home[n] !== undefined && byId[home[n]] || !min && root.owner(mons, n) || real
      if (!m) return
      var x = o.at[0], y = o.at[1], w = o.size[0], h = o.size[1]
      if (at) { if ((Math.abs(at.x - x) < 3 && Math.abs(at.y - y) < 3) || now > at.until) delete putAt[id]; else { x = at.x; y = at.y; w = at.w; h = at.h } }
      var kind = root.chrome(o, id), bar = kind === "bar" ? root.barHeight : 0
      if (!min && m.ids.indexOf(n) === -1) m.ids.push(n)
      m.wins.push({
        id: id, ws: min ? 0 : n, min: min, title: Layout.title(t.title, o["class"]), cls: String(o["class"] || o.initialClass || ""),
        x: x - m.x, y: y - m.y - bar, w: w, h: h + bar, bar: bar, lights: kind,
        // A terminal's title bar has the app's name, as its title is about what runs in it.
        barText: root.tagged(o, "terminal") ? String(o["class"]).replace(/^.*\./, "").replace(/^./, function(c) { return c.toUpperCase() }) : String(t.title || ""),
        // Chrome's own buttons are hidden behind a plate in its tab strip's colour.
        plate: kind === "inline" && chromes.indexOf(o["class"]) !== -1 ? (chromeSeen["0x" + id] || {}).bg || "#1a1b26" : "",
        floating: o.floating === true, full: o.fullscreen > 1, order: o.focusHistoryID === undefined || o.focusHistoryID < 0 ? 999 : o.focusHistoryID
      })
    })
    for (var k in mons) mons[k].ids.sort(function(a, b) { return a - b })
    var f = Hyprland.focusedMonitor
    return { focused: f && mons[f.name] ? f.name : Object.keys(mons)[0] || "", mons: mons }
  }
  // Whose a desktop is that is not there yet.
  function owner(mons, ws) {
    for (var k in mons) if (mons[k].cur === ws || mons[k].block === Math.floor((ws - 1) / 10)) return mons[k]
    return null
  }
  function used() {
    return Hyprland.workspaces.values.map(function(w) { return w.id }).concat(root.windows().map(function(t) { var o = t.lastIpcObject; return o && o.workspace ? o.workspace.id : 0 }))
  }

  // ---- doing things
  function sel(id) { return /^[0-9a-f]+$/.test(id) ? "window = \"address:0x" + id + "\"" : "" }
  // Going somewhere here must not take the pointer along: it stays where it is.
  function still(what) {
    Hyprland.dispatch("function() local at, no, ws = hl.get_cursor_pos(), hl.get_config(\"cursor.no_warps\"), hl.get_config(\"cursor.warp_on_change_workspace\") "
      + "local mr = hl.get_config(\"input.mouse_refocus\") hl.config({ input = { mouse_refocus = false }, cursor = { no_warps = true, warp_on_change_workspace = 0 } }) "
      + "pcall(function() " + what.map(function(w) { return "hl.dispatch(" + w + ") " }).join("") + "end) "
      + "hl.config({ input = { mouse_refocus = mr }, cursor = { no_warps = no, warp_on_change_workspace = ws } }) "
      + "local now = hl.get_cursor_pos() if at and now and (math.abs(at.x - now.x) > 1 or math.abs(at.y - now.y) > 1) then hl.dispatch(hl.dsp.cursor.move({ x = at.x, y = at.y })) end end")
  }
  // to: where it should be instead, if it is somewhere no screen shows.
  function focusWindow(id, to) {
    var s = sel(id), first = []
    if (!s) return
    if (to) first = ["hl.dsp.window.resize({ x = " + to.w + ", y = " + to.h + ", relative = false, " + s + " })", "hl.dsp.window.move({ x = " + to.x + ", y = " + to.y + ", relative = false, " + s + " })"]
    // Focus last: raising a window focuses whatever is under the pointer.
    still(first.concat(["hl.dsp.window.alter_zorder({ mode = \"top\", " + s + " })", "hl.dsp.focus({ " + s + " })"]))
  }
  function focusWorkspace(n, monitor) {
    if (!(n > 0)) return
    wentTo[monitor] = { ws: n, until: Date.now() + 700 }
    // On its own screen first: a desktop that is not there yet opens on that one.
    still(["hl.dsp.focus({ monitor = " + JSON.stringify(monitor) + " })", "hl.dsp.focus({ workspace = \"" + Math.round(n) + "\" })"])
  }
  // To a desktop, without going there. One that is not there yet has to be made on
  // the right screen, and Hyprland makes it where the window is.
  function moveWindow(id, n, monitor) {
    var s = sel(id)
    if (!s || !(n > 0)) return
    movedTo[id] = { ws: n, until: Date.now() + 900 }
    Hyprland.dispatch("function() hl.dispatch(hl.dsp.window.move({ workspace = \"" + Math.round(n) + "\", follow = false, " + s + " })) "
      + "local w = hl.get_workspace(" + Math.round(n) + ") if w and w.monitor and w.monitor.name ~= " + JSON.stringify(monitor) + " then "
      + "hl.dispatch(hl.dsp.workspace.move({ workspace = \"" + Math.round(n) + "\", monitor = " + JSON.stringify(monitor) + " })) end end")
  }
  function restore(id) {
    var bin = (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/omarchy/bin/macos-window-snap"
    Quickshell.execDetached(["python3", bin, "unminimize", "0x" + id])
  }
  // On an empty desktop no window has the keyboard, least of all a hidden one.
  function dropFocus() {
    Hyprland.dispatch("function() local p, w, a = hl.plugin and hl.plugin.missioncontrol, hl.get_active_window(), hl.get_active_workspace() "
      + "if p and p.no_focus and w and w.workspace and a and w.workspace.id > 0 and w.workspace.id ~= a.id then p.no_focus() end end")
  }

  // A window's picture stops before the window goes: a picture asked for as it
  // closes is an error at best.
  property var parting: ({})
  property var leaving: []
  function closeWindow(id) {
    var p = Object.assign({}, parting)
    p[id] = true
    parting = p
    leaving = leaving.concat([id])
    partNow.restart()
    partOver.restart()
  }
  Timer {
    id: partNow
    interval: 50
    onTriggered: {
      var ids = root.leaving
      root.leaving = []
      ids.forEach(function(id) { var s = root.sel(id); if (s) Hyprland.dispatch("hl.dsp.window.close({ " + s + " })") })
    }
  }
  Timer { id: partOver; interval: 3000; onTriggered: root.parting = ({}) }

  // Lets the native plugin claim swipes and Super + W while the overview is up. It
  // forgets after five seconds, so this is repeated for as long as that is true.
  function setOpen(open) {
    if (!open) told = false
    Hyprland.dispatch("function() local p = hl.plugin and hl.plugin.missioncontrol if p then p.set_open(" + (open === true) + ") end end")
  }

  // ---- menus and the like that opened after us, and so lie on top of us
  property int above: 0
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = String(event.name), data = String(event.data)
      if (name === "mcswipe") {
        var p = data.split(",")
        if (p[0] === "begin") root.swipe("begin-" + p[1], 0, 0)
        else root.swipe(p[0], Number(p[1]) || 0, Number(p[2]) || 0)
        return
      }
      if (name === "mcdrew") { root.drew(data); return }
      if (name === "mcwatching") { root.told = true; return }
      if (name === "mcclose") { root.closeKey(); return }
      if (name === "mcmove") { root.moveKey(Number(data) || 0); return }
      if (name === "openlayer" || name === "closelayer") {
        if (/^omarchy-(macos-popup|menu|dock-apps|popup|keyboard-panel|clipboard|emojis|image-selector)/.test(data)) root.above = Math.max(0, root.above + (name === "openlayer" ? 1 : -1))
        return
      }
      if (name === "openwindow") {
        // Quickshell can list a window before it is up, when Hyprland does not
        // yet: an answer still on its way must not count this one as gone.
        var id = root.plain(data.split(",")[0])
        delete root.gone[id]
        root.asked = root.asked.filter(function(a) { return a !== id })
      }
      if (name === "closewindow") { root.gone[root.plain(data)] = true; settle.restart() }
      if (name === "configreloaded") barSize.running = true
      if (name === "activewindowv2") root.focused(root.plain(data))
      if (/^(openwindow|closewindow|movewindowv2|changefloatingmode|fullscreen|workspacev2|focusedmonv2|changeworkspaceid|moveworkspacev2|monitoraddedv2|monitorremovedv2|configreloaded)$/.test(name)) { refreshSoon.restart(); rest.restart() }
    }
  }
  Timer { id: rest; interval: 500; onTriggered: { root.sweep(); chromeFile.reload(); root.rested() } }
  Timer { id: refreshSoon; interval: 8; onTriggered: root.refresh() }

  Instantiator {
    model: root.watching ? Hyprland.toplevels : null
    delegate: Connections {
      required property var modelData
      target: modelData
      function onLastIpcObjectChanged() { settle.restart() }
      function onWorkspaceChanged() { settle.restart() }
      function onTitleChanged() { settle.restart() }
    }
    onObjectAdded: settle.restart()
    onObjectRemoved: settle.restart()
  }
  Connections { target: root.watching ? Hyprland : null; function onFocusedMonitorChanged() { settle.restart() } }
  Timer { id: settle; interval: 0; onTriggered: if (root.watching) root.changed() }

  Process {
    id: barSize
    running: true
    command: ["sh", "-c", "hyprctl -j getoption plugin:hyprbars:enabled; hyprctl -j getoption plugin:hyprbars:bar_height"]
    stdout: StdioCollector {
      onStreamFinished: {
        var on = /"bool":\s*true/.test(text) || /"int":\s*1\b/.test(text.split("}")[0]), h = /"int":\s*(\d+)/.exec(text.split("}")[1] || "")
        root.barHeight = on && h ? Math.min(80, Number(h[1])) : 0
      }
    }
  }

  // hl.dsp.global("missioncontrol:toggle"), for a key or a plain gesture.
  GlobalShortcut { appid: "missioncontrol"; name: "toggle"; description: "Mission Control"; onPressed: root.toggled("mission") }
  GlobalShortcut { appid: "missioncontrol"; name: "expose"; description: "App Exposé"; onPressed: root.toggled("expose") }

  Component.onCompleted: rest.start()
}
