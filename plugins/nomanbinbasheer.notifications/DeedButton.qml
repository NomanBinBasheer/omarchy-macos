// One macOS 26 Tahoe Liquid Glass action pill button inside a notification card.
// Renders clean Adwaita Sans typography on a frosted glass capsule — never
// monospace text or grid table borders.

import QtQuick
import qs.Commons

Item {
  id: button

  property var deed: ({})
  // Not "card": the toast's id is `card`, so a property of that name would
  // bind to itself and stay null.
  property var toast: null
  property string hint: ""              // the number key, in keyboard mode
  property bool isDark: true
  property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  property string sfDir: ""

  readonly property bool isCode: deed && deed.kind === "code"
  // Matched on the value: a card with two codes has two Copy buttons.
  readonly property bool taken: toast && isCode && toast.copiedCode === String(deed.value)

  // The deck's hover region sits above every card, so hover is worked out
  // from the pointer position the deck hands down.
  readonly property bool hot: toast ? toast.pointerOver(button) : false
  readonly property string labelText: taken ? "Copied" : String(deed.label || "")

  Rectangle {
    id: pill
    anchors.fill: parent
    radius: Style.space(11)
    scale: pressArea.pressed ? 0.97 : 1.0
    Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }

    color: {
      if (button.taken) return Qt.rgba(0.19, 0.82, 0.35, button.isDark ? 0.28 : 0.20)
      if (button.isCode) {
        if (button.hot) return Qt.rgba(0.04, 0.52, 1.0, button.isDark ? 0.36 : 0.22)
        return Qt.rgba(0.04, 0.52, 1.0, button.isDark ? 0.22 : 0.13)
      }
      if (button.hot) return button.isDark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.11)
      return button.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.055)
    }
    border.width: 1
    border.color: {
      if (button.taken) return Qt.rgba(0.28, 0.88, 0.44, 0.48)
      if (button.isCode) return Qt.rgba(0.32, 0.68, 1.0, button.hot ? 0.55 : 0.34)
      return button.isDark
        ? Qt.rgba(1, 1, 1, button.hot ? 0.26 : 0.14)
        : Qt.rgba(0, 0, 0, button.hot ? 0.14 : 0.08)
    }

    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    // Subtle top specular highlight inside the glass pill
    Rectangle {
      anchors.fill: parent
      anchors.margins: 1
      radius: Math.max(2, pill.radius - 1)
      gradient: Gradient {
        GradientStop { position: 0.0; color: button.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.45) }
        GradientStop { position: 0.45; color: "transparent" }
      }
    }
  }

  Row {
    id: content
    anchors.centerIn: parent
    spacing: Style.space(5)

    // Keyboard shortcut badge (1..9) when navigating by keyboard
    Rectangle {
      id: hintBadge
      visible: button.hint !== ""
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(16)
      height: Style.space(16)
      radius: Style.space(5)
      color: Qt.rgba(0.04, 0.52, 1.0, 0.28)
      border.width: 1
      border.color: Qt.rgba(0.35, 0.70, 1.0, 0.45)

      Text {
        anchors.centerIn: parent
        text: button.hint
        textFormat: Text.PlainText
        color: button.isDark ? "#FFFFFF" : "#0A84FF"
        font.family: button.uiFont
        font.pixelSize: Style.space(10)
        font.weight: Font.DemiBold
        renderType: Text.NativeRendering
      }
    }

    // Crisp SF checkmark when a verification code was copied
    Image {
      id: checkIcon
      visible: button.taken && button.sfDir !== ""
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(11)
      height: Style.space(11)
      source: visible ? button.sfDir + "checkmark.svg" : ""
      sourceSize: Qt.size(28, 28)
      smooth: true
      mipmap: true
    }

    Text {
      id: label
      anchors.verticalCenter: parent.verticalCenter
      readonly property real room: Math.max(12, button.width - Style.space(16)
                                   - (hintBadge.visible ? hintBadge.width + content.spacing : 0)
                                   - (checkIcon.visible ? checkIcon.width + content.spacing : 0))
      readonly property bool tooLong: labelMetrics.advanceWidth > room
      width: tooLong ? room : Math.ceil(labelMetrics.advanceWidth)
      text: button.labelText
      textFormat: Text.PlainText
      elide: tooLong ? Text.ElideRight : Text.ElideNone
      color: {
        if (button.taken) return button.isDark ? "#6BFF8E" : "#1D8348"
        if (button.isCode) return button.isDark ? "#7AC2FF" : "#0066CC"
        return button.isDark
          ? (button.hot ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.90))
          : (button.hot ? "#0D0F14" : Qt.rgba(0.08, 0.09, 0.12, 0.86))
      }
      font.family: button.uiFont
      font.pixelSize: Style.space(12.5)
      font.weight: Font.Medium
      renderType: Text.NativeRendering
    }
  }

  TextMetrics { id: labelMetrics; font: label.font; text: button.labelText }

  MouseArea {
    id: pressArea
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: if (button.toast) button.toast.doDeed(button.deed)
  }
}
