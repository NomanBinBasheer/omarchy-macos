.pragma library

// Apple macOS 26 Tahoe System Settings semantic badge colors & exact SF Symbols map
// Every entry maps an Omarchy menu item ID to { svg: "<name>", color: "<hex>" }.

var BLUE   = "#0A84FF"
var GREEN  = "#30D158"
var AMBER  = "#FF9F0A"
var ORANGE = "#FF6B35"
var RED    = "#FF453A"
var PINK   = "#FF375F"
var PURPLE = "#AF52DE"
var INDIGO = "#5E5CE6"
var CYAN   = "#32ADE6"
var TEAL   = "#40C8E0"
var SLATE  = "#636B78"
var GRAPH  = "#525866"

var exactMap = {
  // Root Menu
  "apps":        { svg: "square-grid-2x2-fill", color: BLUE },
  "appearance":  { svg: "paintbrush-fill",      color: PINK },
  "trigger":     { svg: "bolt-fill",            color: AMBER },
  "setup":       { svg: "gear-alt-fill",        color: SLATE },
  "install":     { svg: "bag-fill",             color: BLUE },
  "remove":      { svg: "trash-fill",           color: RED },
  "update":      { svg: "arrow-2-circlepath",   color: GREEN },
  "learn":       { svg: "book-fill",            color: INDIGO },
  "system":      { svg: "power",                color: RED },

  // Setup / System Settings (matches Apple System Settings HIG)
  "setup.default":               { svg: "star-fill",                    color: AMBER },
  "setup.default.browser":       { svg: "compass-fill",                 color: BLUE },
  "setup.default.dictation":     { svg: "mic-fill",                     color: PINK },
  "setup.default.terminal":      { svg: "chevron-left-slash-chevron-right", color: GRAPH },
  "setup.default.editor":        { svg: "doc-text-fill",                color: INDIGO },

  "setup.plugin":                { svg: "puzzlepiece-fill",             color: PURPLE },
  "setup.plugin.enable":         { svg: "checkmark-circle-fill",        color: GREEN },
  "setup.plugin.disable":        { svg: "minus-circle-fill",            color: AMBER },
  "setup.plugin.add":            { svg: "plus-circle-fill",             color: BLUE },
  "setup.plugin.clone":          { svg: "doc-on-doc",                   color: INDIGO },
  "setup.plugin.remove":         { svg: "trash-fill",                   color: RED },

  "setup.security":              { svg: "lock-shield-fill",             color: BLUE },
  "setup.security.fingerprint":  { svg: "hand-raised-fill",             color: PINK },
  "setup.security.fido2":        { svg: "key-fill",                     color: AMBER },
  "setup.security.sshd":         { svg: "lock-fill",                    color: INDIGO },
  "setup.security.ssh-agent":    { svg: "key-fill",                     color: CYAN },
  "setup.security.sudoless-docker":    { svg: "cube-box-fill",          color: BLUE },
  "setup.security.passwordless-sudo":  { svg: "shield-fill",            color: AMBER },
  "setup.security.passwordless-login": { svg: "lock-fill",              color: GREEN },
  "setup.security.secure-boot":        { svg: "checkmark-shield-fill",  color: GREEN },

  "setup.git":                   { svg: "arrow-branch",                 color: ORANGE },

  "setup.config":                { svg: "slider-horizontal-3",          color: SLATE },
  "setup.config.hyprland":       { svg: "macwindow",                    color: CYAN },
  "setup.config.hyprsunset":     { svg: "moon-stars-fill",              color: AMBER },
  "setup.config.xcompose":       { svg: "textformat",                   color: INDIGO },

  "setup.keyboard":              { svg: "keyboard",                     color: GRAPH },
  "setup.keyboard.keybindings":  { svg: "command",                      color: INDIGO },
  "setup.keyboard.inputs":       { svg: "keyboard",                     color: BLUE },
  "setup.keyboard.input-methods":{ svg: "globe",                        color: PURPLE },

  "setup.input":                 { svg: "computermouse-fill",           color: CYAN },

  "setup.region":                { svg: "globe",                        color: BLUE },
  "setup.region.language":       { svg: "globe",                        color: BLUE },
  "setup.region.formats":        { svg: "calendar",                     color: RED },
  "setup.region.timezone":       { svg: "clock-fill",                   color: CYAN },
  "setup.region.edition":        { svg: "omarchy-apple-bar",            color: GREEN },

  "setup.network":               { svg: "antenna-radiowaves-left-right",color: BLUE },
  "setup.network.dns":           { svg: "globe",                        color: INDIGO },
  "setup.network.hostname":      { svg: "tag-fill",                     color: CYAN },
  "setup.network.qr":            { svg: "qrcode",                       color: GRAPH },

  // Appearance
  "appearance.theme":            { svg: "paintbrush-fill",              color: PINK },
  "appearance.background":       { svg: "photo-fill",                   color: CYAN },
  "appearance.font":             { svg: "textformat",                   color: GRAPH },
  "appearance.icons":            { svg: "app-badge-fill",               color: PURPLE },
  "appearance.top-bar":          { svg: "macwindow",                    color: BLUE },
  "appearance.dock":             { svg: "rectangle-dock",               color: INDIGO },
  "appearance.windows":          { svg: "rectangle-on-rectangle",       color: CYAN },
  "appearance.branding":         { svg: "omarchy-apple-bar",            color: GREEN },
  "appearance.workspace-layout": { svg: "square-grid-2x2-fill",         color: PURPLE },
  "appearance.animations-on":    { svg: "wand-stars",                   color: AMBER },
  "appearance.animations-off":   { svg: "wand-stars",                   color: SLATE },

  // Trigger
  "trigger.toggle":              { svg: "slider-horizontal-3",          color: BLUE },
  "trigger.emoji":               { svg: "smiley-fill",                  color: AMBER },
  "trigger.clipboard-history":   { svg: "doc-on-clipboard-fill",        color: INDIGO },
  "trigger.reminder":            { svg: "bell-fill",                    color: RED },
  "trigger.capture":             { svg: "camera-fill",                  color: PINK },
  "trigger.capture.screenshot":  { svg: "camera-fill",                  color: BLUE },
  "trigger.capture.screenrecord":{ svg: "videocam-fill",                color: RED },
  "trigger.capture.text":        { svg: "doc-text-fill",                color: CYAN },
  "trigger.capture.qr":          { svg: "qrcode",                       color: GRAPH },
  "trigger.capture.color":       { svg: "paintbrush-fill",              color: PURPLE },
  "trigger.transcode":           { svg: "arrow-2-circlepath",           color: ORANGE },
  "trigger.share":               { svg: "square-arrow-up-fill",         color: BLUE },
  "trigger.hardware":            { svg: "cpu",                          color: SLATE },
  "trigger.tests":               { svg: "gauge",                        color: GREEN },

  // Install
  "install.package":             { svg: "cube-box-fill",                color: ORANGE },
  "install.ai":                  { svg: "sparkles",                     color: INDIGO },
  "install.cli":                 { svg: "chevron-left-slash-chevron-right", color: GRAPH },
  "install.service":             { svg: "cloud-fill",                   color: CYAN },
  "install.development":         { svg: "hammer-fill",                  color: BLUE },
  "install.editor":              { svg: "doc-text-fill",                color: PURPLE },
  "install.style":               { svg: "paintbrush-fill",              color: PINK },
  "install.gaming":              { svg: "gamecontroller-fill",          color: PURPLE },
  "install.browser":             { svg: "compass-fill",                 color: BLUE },
  "install.webapp":              { svg: "globe",                        color: CYAN },
  "install.terminal":            { svg: "chevron-left-slash-chevron-right", color: GRAPH },
  "install.tui":                 { svg: "chevron-left-slash-chevron-right", color: SLATE },
  "install.windows":             { svg: "macwindow",                    color: BLUE },
  "install.aur":                 { svg: "archivebox-fill",              color: CYAN },
  "install.preinstalls":         { svg: "star-fill",                    color: AMBER },

  // Remove
  "remove.package":              { svg: "cube-box-fill",                color: RED },
  "remove.webapp":               { svg: "globe",                        color: RED },
  "remove.tui":                  { svg: "chevron-left-slash-chevron-right", color: RED },
  "remove.theme":                { svg: "paintbrush-fill",              color: PINK },
  "remove.icons":                { svg: "app-badge-fill",               color: RED },
  "remove.gaming":               { svg: "gamecontroller-fill",          color: RED },
  "remove.browser":              { svg: "compass-fill",                 color: RED },
  "remove.development":          { svg: "hammer-fill",                  color: RED },
  "remove.security":             { svg: "lock-shield-fill",             color: RED },
  "remove.preinstalls":          { svg: "trash-fill",                   color: RED },
  "remove.factory-reset":        { svg: "xmark-octagon",                color: RED },

  // Update
  "update.omarchy":              { svg: "omarchy-apple-bar",            color: GREEN },
  "update.channel":              { svg: "arrow-branch",                 color: INDIGO },
  "update.kernel":               { svg: "cpu",                          color: BLUE },
  "update.config":               { svg: "slider-horizontal-3",          color: SLATE },
  "update.themes":               { svg: "paintbrush-fill",              color: PINK },
  "update.icons":                { svg: "app-badge-fill",               color: PURPLE },
  "update.games":                { svg: "gamecontroller-fill",          color: PURPLE },
  "update.process":              { svg: "arrow-2-circlepath",           color: CYAN },
  "update.hardware":             { svg: "wrench-fill",                  color: AMBER },
  "update.firmware":             { svg: "memorychip",                   color: ORANGE },
  "update.password":             { svg: "key-fill",                     color: AMBER },
  "update.time":                 { svg: "clock-fill",                   color: BLUE },

  // Learn
  "learn.keybindings":           { svg: "command",                      color: INDIGO },
  "learn.omarchy":               { svg: "omarchy-apple-bar",            color: GREEN },
  "learn.hyprland":              { svg: "macwindow",                    color: CYAN },
  "learn.herdr-keybindings":     { svg: "keyboard",                     color: PURPLE },
  "learn.community":             { svg: "sparkles",                     color: BLUE },

  // System
  "system.about":                { svg: "omarchy-apple-bar",            color: GREEN },
  "system.screensaver":          { svg: "sparkles",                     color: PURPLE },
  "system.lock":                 { svg: "lock-fill",                    color: BLUE },
  "system.suspend":              { svg: "moon",                         color: INDIGO },
  "system.hibernate":            { svg: "zzz",                          color: PURPLE },
  "system.logout":               { svg: "arrow-right-square-fill",      color: AMBER },
  "system.snapshots":            { svg: "clock-fill",                   color: CYAN },
  "system.snapshots.restore":    { svg: "arrow-counterclockwise",       color: GREEN },
  "system.reboot":               { svg: "arrow-counterclockwise",       color: AMBER },
  "system.firmware":             { svg: "cpu",                          color: ORANGE },
  "system.shutdown":             { svg: "power",                        color: RED }
}

function lookup(itemId) {
  if (!itemId) return null
  var id = String(itemId)
  if (exactMap[id]) return exactMap[id]

  // Walk parent prefixes (e.g. appearance.dock.position.top -> appearance.dock)
  var parts = id.split(".")
  while (parts.length > 1) {
    parts.pop()
    var prefix = parts.join(".")
    if (exactMap[prefix]) return exactMap[prefix]
  }
  return null
}

function titleFor(activeMenu, itemObj, dmenuActive, dmenuPrompt) {
  if (dmenuActive) return dmenuPrompt || "Select"
  if (activeMenu === "root") return "Omarchy"
  if (activeMenu === "setup") return "System Settings"
  if (itemObj) return itemObj.title || itemObj.label || "Omarchy"
  return "Omarchy"
}
