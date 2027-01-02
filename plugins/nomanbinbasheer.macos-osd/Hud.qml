import QtQuick
import qs.Commons
import qs.Commons as Commons
import "OsdModel.js" as OsdModel

// The capsule: an icon and a 16-step bar for a level, or an icon and a line of
// text for a message. Sizes are measured from macOS 27.2, in points.
Item {
  id: hud

  property bool isDark: true
  property string symbol: "speaker"
  property string glyph: ""
  property int waves: 0
  property bool hasProgress: true
  property real fraction: 0
  property string message: ""
  property bool wide: false
  property string fontFamily: ""
  property real pixelRatio: 1
  // Off while closed, so a fresh overlay opens at its level.
  property bool animated: true

  readonly property color ink: isDark ? "#FFFFFF" : Qt.rgba(0, 0, 0, 0.84)
  readonly property bool hasIcon: symbol !== "" || glyph !== ""

  // Edges on whole device pixels, or the gaps blur at fractional scales.
  function snap(value) { return Math.round(value * pixelRatio) / pixelRatio }

  readonly property real textWidth: Math.min(Math.ceil(label.implicitWidth), wide ? 320 : 240)
  readonly property real textLeft: !hasIcon ? 24 : symbol === "speaker" ? 56 : 51

  width: snap(hasProgress ? 310 : textLeft + textWidth + 24)
  height: snap(hasProgress ? 66 : 50)

  Glass { bodyWidth: hud.width; bodyHeight: hud.height; isDark: hud.isDark }

  Item {
    id: iconBox
    readonly property bool speaker: hud.symbol === "speaker"
    readonly property real side: hud.hasProgress ? 30.8 : 25
    // The speaker hangs from its left edge so growing waves don't move it, and
    // its muted twin lines up with it; all other icons center on one line.
    readonly property real middle: hud.hasProgress ? (hud.symbol === "speaker-slash" ? 31.3 : 35.3) : 29.5
    x: {
      var left = speaker ? (hud.hasProgress ? 20.4 : 17) : middle - side / 2
      return hud.snap(LayoutMirroring.enabled ? hud.width - left - width : left)
    }
    y: hud.snap((hud.height - height) / 2)
    width: picture.implicitWidth * picture.scale
    height: picture.implicitHeight * picture.scale

    Symbol {
      id: picture
      visible: hud.symbol !== ""
      name: hud.symbol
      waves: hud.waves
      ink: hud.ink
      size: iconBox.side
      // Beside a line of text the speaker is a size smaller.
      scale: iconBox.speaker && !hud.hasProgress ? 0.78 : 1
      transformOrigin: Item.TopLeft
    }
    Text {
      visible: hud.symbol === ""
      textFormat: Text.PlainText
      anchors.centerIn: parent
      width: iconBox.side
      horizontalAlignment: Text.AlignHCenter
      text: hud.glyph
      color: hud.ink
      font.family: Style.font.family
      font.pixelSize: iconBox.side * 0.8
      elide: Text.ElideRight
    }
  }

  Item {
    id: track
    visible: hud.hasProgress
    readonly property real pitch: width / OsdModel.SEGMENTS
    readonly property real gap: Math.max(1, Math.round(hud.pixelRatio * 0.9)) / hud.pixelRatio
    property real shown: hud.fraction
    Behavior on shown {
      enabled: hud.animated
      NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
    }

    anchors.left: parent.left
    anchors.leftMargin: hud.snap(62.7)
    y: hud.snap((hud.height - height) / 2)
    width: 215.6
    height: hud.snap(4.3)

    Repeater {
      model: OsdModel.SEGMENTS
      Item {
        id: segment
        required property int index
        readonly property real from: hud.snap(index * track.pitch)
        readonly property real until: hud.snap((index + 1) * track.pitch) - (last ? 0 : track.gap)
        readonly property bool first: index === 0
        readonly property bool last: index === OsdModel.SEGMENTS - 1
        readonly property real cap: height / 2
        readonly property bool mirrored: LayoutMirroring.enabled

        x: mirrored ? track.width - until : from
        width: until - from
        height: track.height

        component Piece: Rectangle {
          height: parent.height
          readonly property real head: segment.first ? segment.cap : 0
          readonly property real tail: segment.last && width > segment.width - 0.5 ? segment.cap : 0
          topLeftRadius: segment.mirrored ? tail : head
          bottomLeftRadius: topLeftRadius
          topRightRadius: segment.mirrored ? head : tail
          bottomRightRadius: topRightRadius
        }

        Piece {
          width: segment.width
          color: hud.isDark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.16)
        }
        Piece {
          anchors.left: parent.left
          width: segment.width * OsdModel.segmentFill(track.shown, segment.index)
          visible: width > 0
          color: hud.ink
        }
      }
    }
  }

  Text {
    id: label
    visible: !hud.hasProgress
    textFormat: Text.PlainText
    anchors.left: parent.left
    anchors.leftMargin: hud.textLeft
    anchors.verticalCenter: parent.verticalCenter
    width: hud.textWidth
    text: hud.message
    color: hud.ink
    font.family: hud.fontFamily
    font.pixelSize: 13
    font.weight: Font.DemiBold
    elide: Text.ElideRight
    maximumLineCount: 1
  }
}
