import QtQuick

// The three window buttons, only to look at. Grey unless the window is in use.
Row {
  id: root
  property bool active: true
  spacing: 8
  Repeater {
    model: ["#FF5F57", "#FEBC2E", "#28C840"]
    Rectangle {
      required property string modelData
      width: 12; height: 12; radius: 6
      color: root.active ? modelData : Qt.rgba(1, 1, 1, 0.22)
      border.width: 0.5
      border.color: root.active ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(1, 1, 1, 0.12)
      antialiasing: true
    }
  }
}
