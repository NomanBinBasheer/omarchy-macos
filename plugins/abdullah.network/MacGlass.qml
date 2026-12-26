import QtQuick
import QtQuick.Effects
import qs.Commons

// Drop inside a KeyboardPanel's content to give its card the omarchy-macos
// "Liquid Glass" finish: rounder corners and a soft light sheen across the
// surface (the tint, blur and gradient rim come from shell.toml [popups] and
// the Hyprland layer blur rule). It finds the card by walking up from where it
// is placed, then lays the sheen on the card under the content.
// The same file is copied into each abdullah.* plugin that uses it.
Item {
  id: glass

  property real cornerRadius: Style.space(22)
  property Item card: null

  width: 0; height: 0

  function findCard() {
    var p = glass.parent
    while (p) {
      if (p.borderSpec !== undefined && p.radius !== undefined && p.padding !== undefined) return p
      p = p.parent
    }
    return null
  }

  Component.onCompleted: Qt.callLater(function() {
    var c = findCard()
    if (!c) return
    c.radius = glass.cornerRadius
    sheen.parent = c
    // The shadow sits beside the card, under it, in the same full-screen layer.
    if (c.parent) {
      shadow.parent = c.parent
      shadow.target = c
    }
    glass.card = c
  })

  // Soft macOS popover shadow. Kept faint so Hyprland's layer blur (which
  // ignores pixels under ~12% alpha) doesn't blur a halo around the card.
  RectangularShadow {
    id: shadow
    property Item target: null
    visible: target !== null
    x: target ? target.x : 0
    y: target ? target.y + Style.space(6) : 0
    width: target ? target.width : 0
    height: target ? target.height : 0
    z: -1
    opacity: target ? target.opacity : 0
    radius: glass.cornerRadius
    blur: Style.space(28)
    spread: 0
    color: Qt.rgba(0, 0, 0, 0.30)
  }

  Rectangle {
    id: sheen
    visible: glass.card !== null
    anchors.fill: parent
    anchors.margins: 1
    z: -1
    radius: Math.max(0, glass.cornerRadius - 1)
    gradient: Gradient {
      GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.13) }
      GradientStop { position: 0.30; color: Qt.rgba(1, 1, 1, 0.03) }
      GradientStop { position: 0.75; color: Qt.rgba(1, 1, 1, 0.0) }
      GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.06) }
    }
  }
}
