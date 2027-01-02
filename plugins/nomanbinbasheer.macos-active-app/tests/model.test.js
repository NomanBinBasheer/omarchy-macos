// node plugins/nomanbinbasheer.macos-active-app/tests/model.test.js
const assert = require("assert")
const fs = require("fs")
const path = require("path")
const M = require("../MenuModel.js")

const stringsPath = path.join(__dirname, "..", "i18n", "en.json")
const strings = JSON.parse(fs.readFileSync(stringsPath, "utf8"))
const t = key => {
  assert(Object.prototype.hasOwnProperty.call(strings, key), "Missing i18n key: " + key)
  return strings[key]
}

const sfDir = path.join(__dirname, "..", "..", "..", "assets", "macos-sf")
const paths = { snapBin: "/tmp/test-bin/macos-window-snap" }

// 1. App name formatting (known apps, web apps, Electron, unknown, empty)
assert.equal(M.prettyAppName("com.t3tools.T3Code", "repo / chat", "Finder"), "T3 Code")
assert.equal(M.prettyAppName("google-chrome", "GitHub - Google Chrome", "Finder"), "Chrome")
assert.equal(M.prettyAppName("tahoe-finder", "Downloads", "Finder"), "Finder")
assert.equal(M.prettyAppName("org.omarchy.btop", "btop", "Finder"), "Activity Monitor")
assert.equal(M.prettyAppName("org.omarchy.nvim", "nvim", "Finder"), "Neovim")
assert.equal(M.prettyAppName("chrome-discord.com__channels-Default", "General - Discord", "Finder"), "Discord")
assert.equal(M.prettyAppName("chrome-linear.app__team-Default", "", "Finder"), "Linear")
assert.equal(M.prettyAppName("electron", "Doc - My App", "Finder"), "My App")
assert.equal(M.prettyAppName("", "", "Finder"), "Finder")

// 2. Security: address & pid sanitization + shell quoting
assert.equal(M.sanitizeAddress("0x560dc054b880"), "0x560dc054b880")
assert.equal(M.sanitizeAddress("address:0xABCDEF"), "0xabcdef")
assert.equal(M.sanitizeAddress("0x123; rm -rf /"), "")
assert.equal(M.sanitizeAddress("$(id)"), "")
assert.equal(M.sanitizePid(6159), 6159)
assert.equal(M.sanitizePid("6159; id"), 0)
assert.equal(M.sanitizePid(-5), 0)
assert.equal(M.shellQuote("a'b"), "'a'\\''b'")

// 3. Markup-shaped window titles stay literal plain text and get clamped cleanly
const evilWin = {
  address: "0xdeadbeef",
  class: "google-chrome",
  title: '<img src="https://example.invalid/x"> Very Long Title That Keeps Going And Going Forever',
  workspaceSlot: 2,
  minimized: false,
  focused: false
}
const evilLabel = M.windowRowLabel(evilWin, "Finder")
assert(evilLabel.length <= 38)
assert(evilLabel.startsWith("Chrome — <img"))

// 4. Full active desktop state across App, File, and Window menus
const activeCtx = {
  snapshotReady: true,
  hasFallbackActive: true,
  fallbackAppName: "T3 Code",
  active: {
    address: "0x560dc054b880",
    class: "com.t3tools.T3Code",
    title: "omarchy-macos",
    pid: 6159,
    workspaceId: 1,
    floating: true,
    fullscreen: false,
    pinned: true
  },
  activeWorkspaceId: 1,
  activeWorkspaceSlot: 1,
  nextSpaceSlot: 2,
  layout: "floating",
  recording: false,
  dockOff: false,
  hasMissionControl: true,
  workspaceVisibleCount: 2,
  appWindowCount: 2,
  otherVisibleCount: 1,
  minimizedCount: 1,
  minimizedForWorkspaceCount: 1,
  windows: [
    { address: "0x560dc054b880", class: "com.t3tools.T3Code", title: "omarchy-macos", workspaceSlot: 1, minimized: false, focused: true },
    { address: "0x560dc0554f30", class: "google-chrome", title: "Docs - Chrome", workspaceSlot: 2, minimized: false, focused: false },
    { address: "0x560dc0999999", class: "foot", title: "bash", workspaceSlot: 0, minimized: true, focused: false }
  ]
}

const byId = list => Object.fromEntries(list.filter(x => x.id).map(x => [x.id, x]))

// App menu
const appItems = M.buildItems("app", activeCtx, t, paths)
const appMap = byId(appItems)
assert.equal(appMap.appExpose.enabled, true)
assert.equal(appMap.appExpose.badge, "2")
assert.equal(appMap.appExpose.delayMode, "overlay")
assert.equal(appMap.hideApp.label, "Hide T3 Code")
assert.equal(appMap.hideApp.enabled, true)
assert(appMap.hideApp.cmd.includes("'hide-app' '0x560dc054b880'"))
assert.equal(appMap.hideOthers.enabled, true)
assert.equal(appMap.showAll.enabled, true)
assert.equal(appMap.showAll.badge, "1")
assert.equal(appMap.quitApp.label, "Quit T3 Code")
assert(appMap.quitApp.cmd.includes("'quit-app' '0x560dc054b880'"))
assert.equal(appMap.forceQuitApp.destructive, true)
assert(appMap.forceQuitApp.cmd.includes("'force-quit' '0x560dc054b880'"))

// File menu
const fileItems = M.buildItems("file", activeCtx, t, paths)
const fileMap = byId(fileItems)
assert.equal(fileMap.newTerminal.cmd, "omarchy-launch-terminal --pid=6159")
assert.equal(fileMap.newBrowser.cmd, "omarchy-launch-browser")
assert.equal(fileMap.newPrivateBrowser.cmd, "omarchy-launch-browser --private")
assert(fileMap.openFiles.cmd.includes("tahoe-finder"))
assert(fileMap.openFiles.cmd.includes("omarchy-launch-files"))
assert.equal(fileMap.openEditor.cmd, "omarchy-launch-editor")
assert.equal(fileMap.screenshot.delayMode, "capture")
assert.equal(fileMap.screenshot.cmd, "omarchy-capture-screenshot")
assert.equal(fileMap.captureText.delayMode, "capture")
assert.equal(fileMap.captureText.cmd, "omarchy-capture-text")
assert.equal(fileMap.colorPicker.delayMode, "capture")
assert.equal(fileMap.recordScreen.delayMode, "overlay")
assert(fileMap.recordScreen.cmd.includes("trigger.capture.screenrecord"))
assert.equal(fileMap.clipboard.delayMode, "overlay")
assert.equal(fileMap.clipboard.cmd, "omarchy-shell -q shell summon omarchy.clipboard '{}'")
assert.equal(fileMap.emojis.delayMode, "overlay")
assert.equal(fileMap.emojis.cmd, "omarchy-shell -q shell summon omarchy.emojis '{}'")
assert.equal(fileMap.closeWindow.enabled, true)
assert(fileMap.closeWindow.cmd.includes("'close' '0x560dc054b880'"))

// File menu while recording
const recFileMap = byId(M.buildItems("file", { ...activeCtx, recording: true }, t, paths))
assert(recFileMap.stopRecording, "stopRecording row should replace recordScreen while recording")
assert.equal(recFileMap.stopRecording.recordingDot, true)
assert.equal(recFileMap.stopRecording.cmd, "omarchy-capture-screenrecording --stop-recording")
assert(!recFileMap.recordScreen)

// Window menu
const winItems = M.buildItems("window", activeCtx, t, paths)
const winMap = byId(winItems)
assert.equal(winMap.minimize.enabled, true)
assert(winMap.minimize.cmd.includes("'minimize' '0x560dc054b880'"))
assert.equal(winMap.tileRight.iconFlipX, true)
assert.equal(winMap.tileTop.iconFlipY, true)
assert.equal(winMap.fullscreen.label, "Enter Fullscreen")
assert.equal(winMap.fullscreen.checked, false)
assert.equal(winMap.toggleFloat.checked, true)
assert.equal(winMap.keepOnTop.checked, true)
assert.equal(winMap.moveNextSpace.label, "Move to Space 2")
assert(winMap.moveNextSpace.cmd.includes("'move-space' 'next' '0x560dc054b880'"))
assert.equal(winMap.cycleLayout.label, "Layout: Floating")
assert.equal(winMap["win-0x560dc054b880"].windowFocused, true)
assert.equal(winMap["win-0x560dc0554f30"].shortcut, "Space 2")
assert.equal(winMap["win-0x560dc0999999"].windowMinimized, true)
assert.equal(winMap["win-0x560dc0999999"].shortcut, "Minimized")

// Fullscreen active window swaps label to Exit Fullscreen
const fsWinMap = byId(M.buildItems("window", { ...activeCtx, active: { ...activeCtx.active, fullscreen: true } }, t, paths))
assert.equal(fsWinMap.fullscreen.label, "Exit Fullscreen")
assert.equal(fsWinMap.fullscreen.checked, true)

// 5. Empty desktop state disables window-dependent items cleanly
const emptyCtx = {
  snapshotReady: true,
  hasFallbackActive: false,
  fallbackAppName: "Finder",
  active: null,
  activeWorkspaceSlot: 1,
  nextSpaceSlot: 2,
  layout: "dwindle",
  recording: false,
  dockOff: false,
  hasMissionControl: true,
  workspaceVisibleCount: 0,
  appWindowCount: 0,
  otherVisibleCount: 0,
  minimizedCount: 0,
  windows: []
}
const emptyApp = byId(M.buildItems("app", emptyCtx, t, paths))
assert(emptyApp.missionControl && emptyApp.missionControl.enabled)
assert.equal(emptyApp.hideApp.enabled, false)
assert.equal(emptyApp.hideOthers.enabled, false)
assert.equal(emptyApp.showAll.enabled, false)
assert.equal(emptyApp.quitApp.enabled, false)
assert.equal(emptyApp.forceQuitApp.enabled, false)

const emptyFile = byId(M.buildItems("file", emptyCtx, t, paths))
assert.equal(emptyFile.newTerminal.cmd, "omarchy-launch-terminal")
assert.equal(emptyFile.closeWindow.enabled, false)

const emptyWin = byId(M.buildItems("window", emptyCtx, t, paths))
assert.equal(emptyWin.minimize.enabled, false)
assert.equal(emptyWin.zoomWindow.enabled, false)
assert.equal(emptyWin.cycleLayout.label, "Layout: Tiling")
assert.equal(emptyWin.cycleLayout.enabled, true)

// 6. Pre-snapshot fallback keeps active window items enabled with address-free commands
const coldCtx = {
  snapshotReady: false,
  hasFallbackActive: true,
  fallbackAppName: "Chrome",
  active: null
}
const coldWin = byId(M.buildItems("window", coldCtx, t, paths))
assert.equal(coldWin.zoomWindow.enabled, true)
assert.equal(coldWin.zoomWindow.cmd, "python3 '/tmp/test-bin/macos-window-snap' 'zoom'")

// 7. Verify EVERY referenced SF Symbol icon exists on disk
for (const list of [appItems, fileItems, winItems, M.buildItems("file", { ...activeCtx, recording: true }, t, paths)]) {
  for (const item of list) {
    if (item.icon) {
      const svgPath = path.join(sfDir, item.icon + ".svg")
      assert(fs.existsSync(svgPath), "Missing SF Symbol SVG: " + svgPath)
    }
  }
}

// 8. Keyboard navigation skips separators, headers, and disabled rows
const navItems = [
  { kind: "item", enabled: false },
  { kind: "sep" },
  { kind: "header", label: "Group" },
  { kind: "item", enabled: true },
  { kind: "sep" },
  { kind: "item", enabled: true }
]
assert.equal(M.nextSelectableIndex(navItems, -1, 1), 3)
assert.equal(M.nextSelectableIndex(navItems, 3, 1), 5)
assert.equal(M.nextSelectableIndex(navItems, 5, 1), 3)
assert.equal(M.nextSelectableIndex(navItems, -1, -1), 5)
assert.equal(M.nextSelectableIndex(navItems, 3, -1), 5)
assert.equal(M.nextSelectableIndex([{ kind: "item", enabled: false }], -1, 1), -1)

console.log("MenuModel.js tests passed (" + (appItems.length + fileItems.length + winItems.length) + " menu entries verified)")
