import QtQuick
import Quickshell
import Quickshell.Io
import Qt.labs.folderlistmodel

// Which wallpaper is up. Omarchy keeps a link to it and points that at another
// picture; the link's folder tells when, and `source` is new for every change, also
// when a theme brings another picture under the same name.
Item {
  id: root
  property string folder: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/current"
  property url source
  function look() { soon.restart() }
  function link(path) { return "file://" + encodeURI(path).replace(/[?#]/g, encodeURIComponent) }
  onFolderChanged: look()
  Component.onCompleted: look()

  FolderListModel {
    folder: root.link(root.folder)
    showDirs: true
    onStatusChanged: root.look()
  }
  Timer {
    id: soon
    interval: 20
    onTriggered: if (ask.running) ask.again = true; else ask.running = true
  }
  Process {
    id: ask
    property bool again: false
    command: ["sh", "-c", 'f=$(readlink -f -- "$1") && stat -c %Y.%s.%i -- "$f" && printf "%s" "$f"', "sh", root.folder + "/background"]
    stdout: StdioCollector { id: said }
    onExited: function(code) {
      var at = said.text.indexOf("\n")
      if (code === 0 && at > 0) root.source = root.link(said.text.slice(at + 1)) + "?liftoff=" + said.text.slice(0, at)
      if (again) { again = false; Qt.callLater(function() { ask.running = true }) }
    }
  }
}
