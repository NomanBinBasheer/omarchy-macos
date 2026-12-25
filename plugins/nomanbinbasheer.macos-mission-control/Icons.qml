import QtQuick
import Quickshell
import Quickshell.Io

// An app's icon from its window class: the same MacTahoe picture as in the dock when
// that icon theme is there, otherwise whatever the system has.
Item {
  id: root
  property var index: ({})
  readonly property var aliases: ({
    "org.gnome.nautilus": "system-file-manager", "tahoe-finder": "system-file-manager", "tahoe-finder-chooser": "system-file-manager",
    "folio": "system-file-manager", "omacalc": "calculator", "omawrite": "notes", "plain": "text-editor", "omaview": "image-viewer",
    "foot": "terminal", "com.mitchellh.ghostty": "com.mitchellh.ghostty", "claude-desktop": "claude"
  })
  function known(name) {
    var n = String(name || "").toLowerCase(), f = index[aliases[n] || n] || index[n]
    return f ? "file://" + encodeURI(f) : ""
  }
  function find(cls) {
    if (!cls) return ""
    var entry = DesktopEntries.heuristicLookup(cls), names = []
    if (!entry) {
      // A web app's window is called after its address.
      var all = DesktopEntries.applications.values
      for (var i = 0; i < all.length && !entry; i++) if (String(all[i].startupClass || "").toLowerCase() === cls.toLowerCase()) entry = all[i]
    }
    if (entry && entry.icon) names.push(entry.icon)
    names.push(cls, cls.split(".").pop())
    for (i = 0; i < names.length; i++) { var k = known(names[i]); if (k) return k }
    for (i = 0; i < names.length; i++) {
      if (names[i].charAt(0) === "/") return "file://" + encodeURI(names[i])
      var f = Quickshell.iconPath(names[i], true)
      if (f) return f
    }
    return Quickshell.iconPath("application-x-executable", true)
  }
  Process {
    running: true
    command: ["sh", "-c", 'd="${XDG_DATA_HOME:-$HOME/.local/share}/icons/MacTahoe"; find -L "$d/apps/scalable" "$d/categories/scalable" -maxdepth 1 -name "*.svg" 2>/dev/null']
    stdout: StdioCollector {
      onStreamFinished: {
        var next = {}
        text.split("\n").forEach(function(f) { var n = f.replace(/^.*\//, "").replace(/\.svg$/, "").toLowerCase(); if (n && !next[n]) next[n] = f })
        root.index = next
      }
    }
  }
}
