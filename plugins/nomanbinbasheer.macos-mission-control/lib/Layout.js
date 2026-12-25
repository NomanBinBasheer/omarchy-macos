.pragma library

// Where everything goes. Pure geometry: no QML, no Hyprland.
// Rects are in one screen's own coordinates. A window's rect is the outer one,
// with its title bar.

function clamp(x, a, b) { return Math.min(b, Math.max(a, x)) }
function lerp(a, b, t) { return a + (b - a) * t }

// Equal travel gives equal relative zoom, so pulling back has an even speed.
function zoom(p, s) { return Math.abs(s - 1) < 0.001 ? p : (Math.pow(s, p) - 1) / (s - 1) }

var GAP = 30
var LABEL = 34   // room under each window for its name
var MOST = 0.86  // even one window alone steps back a little
var SPACES = 10  // Omarchy gives each monitor ten workspaces

// Every window in view, none over another, each about where it was: rows from top
// to bottom, and left to right in a row. wins: [{ id, x, y, w, h }], A: the area.
// Returns id -> { x, y, k }.
function spread(wins, A) {
  var out = {}, n = wins.length
  if (!n || !(A.w > 0) || !(A.h > 0)) return out
  var tall = Math.max.apply(null, wins.map(function(w) { return w.h }))
  var items = wins.map(function(w) {
    // A small window is not shrunk as far as a large one, or it would be a dot.
    var b = Math.max(1, Math.min(2.2, 0.5 * tall / w.h))
    return { id: String(w.id), cx: w.x + w.w / 2, cy: w.y + w.h / 2, w: w.w * b, h: w.h * b, b: b }
  })
  // Windows stacked in one spot keep one order, whichever was used last.
  var byId = function(a, b) { return a.id < b.id ? -1 : a.id > b.id ? 1 : 0 }
  var near = 40
  items.sort(function(a, b) { return Math.round(a.cy / near) - Math.round(b.cy / near) || Math.round(a.cx / near) - Math.round(b.cx / near) || byId(a, b) })
  var total = items.reduce(function(s, i) { return s + i.w }, 0), best = null
  for (var r = 1; r <= n; r++) {
    var rows = [], i = 0, rem = total
    for (var q = 0; q < r && i < n; q++) {
      var goal = rem / (r - q), row = [], z = 0
      while (i < n && (!row.length || q === r - 1 || (z + items[i].w / 2 <= goal && n - i > r - q - 1))) { z += items[i].w; row.push(items[i++]) }
      rows.push({ row: row, w: z, h: Math.max.apply(null, row.map(function(t) { return t.h })) })
      rem -= z
    }
    var s = (A.h - GAP * (rows.length - 1) - LABEL * rows.length) / rows.reduce(function(a, x) { return a + x.h }, 0)
    rows.forEach(function(x) { s = Math.min(s, (A.w - GAP * (x.row.length - 1)) / x.w) })
    if (!best || s > best.s * 1.001) best = { s: s, rows: rows }
  }
  // Very many windows on a small screen: closer together rather than gone.
  var g = GAP
  var sc = Math.min(best.s, MOST)
  if (sc < 0.02) { sc = 0.02; g = 4 }
  var k = function(t) { return Math.min(1, sc * t.b) }
  var high = best.rows.map(function(x) { return Math.max.apply(null, x.row.map(function(t) { return t.h / t.b * k(t) })) })
  var y = A.y + (A.h - high.reduce(function(a, b) { return a + b }, 0) - best.rows.length * LABEL - g * (best.rows.length - 1)) / 2
  best.rows.forEach(function(x, j) {
    var row = x.row.slice().sort(function(a, b) { return Math.round(a.cx / near) - Math.round(b.cx / near) || byId(a, b) })
    var wide = row.reduce(function(a, t) { return a + t.w / t.b * k(t) }, 0) + g * (row.length - 1), at = A.x + (A.w - wide) / 2
    row.forEach(function(t) {
      var kk = k(t), h = t.h / t.b * kk
      out[t.id] = { x: at, y: y + (high[j] - h) / 2, k: kk }
      at += t.w / t.b * kk + g
    })
    y += high[j] + LABEL + g
  })
  return out
}

// The bar along the top: a picture of each desktop, and a + while there is room for
// another. W x H is the screen.
function spaces(n, W, H) {
  var more = n < SPACES, pad = 24, gap = 22, plus = 44
  var h = clamp(H * 0.105, 60, 128), w = h * W / H
  var fit = (W - 2 * pad - (more ? 2 * (plus + gap) : 0) - gap * (n - 1)) / n
  if (w > fit) { w = fit; h = w * H / W }
  var x = (W - n * w - (n - 1) * gap) / 2, out = [], top = 16
  for (var i = 0; i < n; i++) out.push({ x: x + i * (w + gap), y: top, w: w, h: h })
  return { cells: out, w: w, h: h, height: top + h + 32, plus: more ? { x: W - pad - plus, y: top + (h - plus) / 2, w: plus, h: plus } : null }
}

// Which number a desktop shows: its place among its monitor's ten. One that is a
// guest from another monitor's ten keeps its full number.
function label(id, block) { return Math.floor((id - 1) / SPACES) === block ? (id - 1) % SPACES + 1 : id }
function free(used, block) {
  for (var n = block * SPACES + 1; n <= (block + 1) * SPACES; n++) if (used.indexOf(n) === -1) return n
  return 0
}

// Is enough of this window on the screen to see and take hold of it? If not, where
// should it go: the middle, no larger than there is room for.
function rescue(w, A) {
  var seen = Math.min(w.x + w.w, A.x + A.w) - Math.max(w.x, A.x), low = Math.min(w.y + w.h, A.y + A.h) - Math.max(w.y, A.y)
  if (seen >= Math.min(80, w.w) && low >= Math.min(60, w.h)) return null
  var nw = Math.min(w.w, A.w), nh = Math.min(w.h, A.h)
  return { x: Math.round(A.x + (A.w - nw) / 2), y: Math.round(A.y + (A.h - nh) / 2), w: Math.round(nw), h: Math.round(nh) }
}

// The nearest item in a direction, for the arrow keys. rects: id -> { x, y, w, h }
function nearest(rects, from, dx, dy) {
  var c = rects[from], best = null, bd = Infinity
  if (!c) return null
  var mx = c.x + c.w / 2, my = c.y + c.h / 2
  for (var id in rects) {
    if (id === from) continue
    var r = rects[id], x = r.x + r.w / 2 - mx, y = r.y + r.h / 2 - my
    var along = x * dx + y * dy, across = Math.abs(x * dy) + Math.abs(y * dx)
    if (along < 8 || (dx && across > along)) continue
    if (along + across * 2 < bd) { bd = along + across * 2; best = id }
  }
  return best
}

// What a window is called: a browser's own name adds nothing next to its icon.
function title(t, cls) {
  t = String(t || "").replace(/ [—–-] (Google Chrome|Chromium|Brave|Mozilla Firefox|Firefox|Vivaldi|Microsoft Edge)$/, "").trim()
  return t || String(cls || "")
}
