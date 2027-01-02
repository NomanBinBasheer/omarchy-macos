// node tests/model.test.js
const assert = require("assert")
const m = require("../OsdModel.js")
const s = require("../Symbols.js")
const show = (icon, msg = "", value = "", max = "100", dur = "", hp = false) => m.stateForShow(icon, msg, value, max, dur, hp)

// Every 5% press moves the bar, and the ends are exact.
const filled = f => Array.from({ length: m.SEGMENTS }, (_, i) => m.segmentFill(f, i)).reduce((a, b) => a + b)
for (let v = 5; v <= 100; v += 5) assert(filled(v / 100) > filled((v - 5) / 100))
assert.equal(filled(0), 0)
assert.equal(filled(1), 16)
assert.equal(m.segmentFill(0.5, 7), 1)
assert.equal(m.segmentFill(0.5, 8), 0)

// Levels
assert.deepEqual([0, 5, 33, 34, 66, 67, 100].map(v => show("volume-high", "", v).waves), [0, 1, 1, 2, 2, 3, 3])
assert.equal(show("volume-high", "", "65").symbol, "speaker")
assert.equal(show("volume-high", "", "65", "100", "", true).symbol, "headphones")
assert.equal(show("volume-muted", "", "65").symbol, "speaker-slash")
assert.equal(show("volume-muted", "", "65").fraction, 0)
assert.equal(show("volume-muted", "", "65", "100", "", true).symbol, "speaker-slash")
assert.equal(show("brightness", "", "150").fraction, 1)
assert.equal(show("brightness", "", "-5").fraction, 0)
assert.equal(show("keyboard", "", "1", "3").fraction, 1 / 3)
assert.equal(show("brightness", "", "40", "0").fraction, 0.4)
assert.equal(show("brightness", "", "40", "x").fraction, 0.4)

// Messages
const mic = show("microphone-muted", "Muted", "50")
assert.equal(mic.hasProgress, false)
assert.equal(mic.message, "Muted")
assert.equal(show("volume-low", "Speakers").waves, 1)
assert.equal(show("", "Hello").symbol + show("", "Hello").glyph, "")
assert.equal(show("\u{F14DE}", "Launching").symbol, "launch")
assert.equal(show("X", "Hi").glyph, "X")

// Where it hangs and how long
assert.equal(show("volume-high", "", "5").role, "sound")
assert.equal(show("media-next", "Song").role, "sound")
assert.equal(show("brightness", "", "5").role, "control-center")
assert.equal(show("a", "b", "", "", "0").duration, 0)
assert.equal(show("a", "b", "", "", "nope").duration, 1200)
assert.equal(show("a", "b").duration, 1200)
assert.equal(m.capsuleX(1000, 310, 1536, 12), 845)
assert.equal(m.capsuleX(1500, 310, 1536, 12), 1214)
assert.equal(m.capsuleX(0, 310, 1536, 12), 1214)
assert.equal(m.capsuleX(20, 310, 1536, 12), 12)

for (const name of Object.values(m.symbols).concat("speaker-slash", "headphones")) assert(s.paths[name], name)
console.log("ok")
