// node --test tests/lib.test.mjs
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
const load = (f, names) => new Function(readFileSync(new URL(`../lib/${f}`, import.meta.url), 'utf8').replace('.pragma library', '') + `;return {${names}}`)()
const L = load('Layout.js', 'spread,spaces,label,free,rescue,nearest,title,zoom,GAP,LABEL,MOST')
const M = load('Motion.js', 'spring,rubber,unrubber,releaseOpens,landing')

const A = { x: 40, y: 190, w: 1456, h: 720 }
const check = (wins, area = A) => {
  const S = L.spread(wins, area), r = wins.map(w => ({ id: w.id, x: S[w.id].x, y: S[w.id].y, w: w.w * S[w.id].k, h: w.h * S[w.id].k, k: S[w.id].k }))
  assert.equal(Object.keys(S).length, wins.length)
  r.forEach((a, i) => {
    assert.ok([a.x, a.y, a.k].every(Number.isFinite))
    assert.ok(a.k > 0 && a.k <= 1)
    assert.ok(a.x >= area.x - 0.5 && a.x + a.w <= area.x + area.w + 0.5, 'inside, across')
    assert.ok(a.y >= area.y - 0.5 && a.y + a.h <= area.y + area.h + 0.5, 'inside, down')
    r.slice(i + 1).forEach(b => assert.ok(a.x + a.w <= b.x + 0.5 || b.x + b.w <= a.x + 0.5 || a.y + a.h <= b.y + 0.5 || b.y + b.h <= a.y + 0.5, 'no overlap'))
  })
  return S
}
const full = id => ({ id, x: 1, y: 29, w: 1534, h: 930 })

test('nothing to spread', () => assert.deepEqual(L.spread([], A), {}))
test('one window steps back', () => { const S = check([full('a')]); assert.ok(S.a.k <= L.MOST) })
test('full-size windows on top of each other all come into view', () => { for (let n = 2; n <= 30; n++) check(Array.from({ length: n }, (_, i) => full('w' + String(i).padStart(2, '0')))) })
test('random windows never overlap, on any screen', () => {
  let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647
  for (let t = 0; t < 400; t++) {
    const n = 1 + Math.floor(rnd() * 20), area = [A, { x: 40, y: 190, w: 1968, h: 900 }, { x: 40, y: 200, w: 700, h: 1500 }][t % 3]
    check(Array.from({ length: n }, (_, i) => ({ id: 'w' + i, x: rnd() * 1400 - 200, y: rnd() * 800 - 300, w: 200 + rnd() * 1300, h: 120 + rnd() * 900 })), area)
  }
})
test('side by side stays side by side, above stays above', () => {
  let S = check([{ id: 'r', x: 768, y: 29, w: 766, h: 930 }, { id: 'l', x: 1, y: 29, w: 766, h: 930 }])
  assert.ok(S.l.x < S.r.x)
  S = check([{ id: 'b', x: 1, y: 500, w: 1534, h: 400 }, { id: 't', x: 1, y: 29, w: 1534, h: 400 }])
  assert.ok(S.t.y < S.b.y)
})
test('the order does not depend on what was used last', () => assert.deepEqual(L.spread([full('a'), full('b'), full('c')], A), L.spread([full('c'), full('a'), full('b')], A)))
test('a small window is still readable next to a large one', () => { const S = check([full('a'), { id: 's', x: 500, y: 300, w: 300, h: 200 }]); assert.ok(S.s.k > S.a.k) })
test('desktops fit along the top, one to ten', () => {
  for (const [W, H] of [[1536, 960], [2048, 1152], [1080, 1920]]) for (let n = 1; n <= 10; n++) {
    const s = L.spaces(n, W, H)
    assert.equal(s.cells.length, n); assert.equal(!!s.plus, n < 10)
    s.cells.forEach((c, i) => { assert.ok(c.x >= 0 && c.x + c.w <= W + 0.5); if (i) assert.ok(c.x >= s.cells[i - 1].x + s.w) })
    if (s.plus) assert.ok(s.cells[n - 1].x + s.w <= s.plus.x)
  }
})
test('desktop numbers', () => { assert.equal(L.label(1, 0), 1); assert.equal(L.label(11, 1), 1); assert.equal(L.label(20, 1), 10); assert.equal(L.label(3, 1), 3); assert.equal(L.free([1, 2, 4], 0), 3); assert.equal(L.free([11], 1), 12); assert.equal(L.free([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 0), 0) })
test('off-screen windows come back, the others stay', () => {
  const S = { x: 0, y: 28, w: 1536, h: 932 }
  assert.equal(L.rescue(full('a'), S), null)
  assert.equal(L.rescue({ x: 1400, y: 500, w: 800, h: 600 }, S), null)
  const r = L.rescue({ x: 1, y: -1123, w: 1534, h: 930 }, S); assert.ok(r.y >= 28 && r.x >= 0)
  const big = L.rescue({ x: -5000, y: 0, w: 3000, h: 2000 }, S); assert.ok(big.w <= 1536 && big.h <= 932)
})
test('arrow keys', () => { const R = { a: { x: 0, y: 0, w: 10, h: 10 }, b: { x: 50, y: 0, w: 10, h: 10 }, c: { x: 0, y: 50, w: 10, h: 10 } }; assert.equal(L.nearest(R, 'a', 1, 0), 'b'); assert.equal(L.nearest(R, 'a', 0, 1), 'c'); assert.equal(L.nearest(R, 'a', -1, 0), null); assert.equal(L.nearest(R, 'zz', 1, 0), null) })
test('titles', () => { assert.equal(L.title('Inbox - Google Chrome', 'google-chrome'), 'Inbox'); assert.equal(L.title('', 'foot'), 'foot') })
test('springs settle without overshoot, at any frame rate', () => { for (const dt of [1 / 30, 1 / 60, 1 / 144]) { let x = 1, v = 0; for (let t = 0; t < 1; t += dt) { [x, v] = M.spring(x, v, 17, dt); assert.ok(x > -0.001) } assert.ok(Math.abs(x) < 0.001) } })
test('letting go', () => { assert.ok(M.releaseOpens(0.3, 5)); assert.ok(!M.releaseOpens(0.3, 0)); assert.ok(M.releaseOpens(0.7, 0)); assert.ok(!M.releaseOpens(0.7, -4)) })
