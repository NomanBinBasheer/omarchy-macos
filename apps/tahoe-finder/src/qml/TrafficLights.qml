import QtQuick

// Authentic macOS 26 Tahoe inline traffic light buttons (Close / Minimize / Zoom)
// with group-hover SVG glyphs and dimmed inactive state.
Item {
    id: root

    property bool windowActive: true
    signal closeClicked()
    signal minimizeClicked()
    signal zoomClicked()

    implicitWidth: 52
    implicitHeight: 14

    readonly property bool groupHovered: hoverArea.containsMouse

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        TrafficDot {
            activeColor: "#FF5F57"
            borderColor: "#E0443E"
            pressedColor: "#D9433B"
            iconSource: "qrc:/icons/close.svg"
            windowActive: root.windowActive
            showGlyph: root.groupHovered
            onClicked: root.closeClicked()
        }

        TrafficDot {
            activeColor: "#FEBC2E"
            borderColor: "#DEA123"
            pressedColor: "#D89A1C"
            iconSource: "qrc:/icons/minimize.svg"
            windowActive: root.windowActive
            showGlyph: root.groupHovered
            onClicked: root.minimizeClicked()
        }

        TrafficDot {
            activeColor: "#28C840"
            borderColor: "#1AAB29"
            pressedColor: "#1EA232"
            iconSource: "qrc:/icons/zoom.svg"
            windowActive: root.windowActive
            showGlyph: root.groupHovered
            onClicked: root.zoomClicked()
        }
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        anchors.margins: -3
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }

    component TrafficDot: Rectangle {
        id: dot

        property color activeColor
        property color borderColor
        property color pressedColor
        property string iconSource
        property bool windowActive: true
        property bool showGlyph: false
        signal clicked()

        width: 12
        height: 12
        radius: 6
        color: !windowActive && !showGlyph
            ? (theme.isDark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.16))
            : (dotMa.pressed ? pressedColor : activeColor)
        border.width: 0.75
        border.color: !windowActive && !showGlyph
            ? Qt.rgba(0, 0, 0, 0.12)
            : borderColor

        Image {
            anchors.centerIn: parent
            width: 8
            height: 8
            sourceSize: Qt.size(32, 32)
            source: dot.iconSource
            visible: dot.showGlyph
            opacity: dotMa.pressed ? 0.95 : 0.78
            smooth: true
            mipmap: true
        }

        MouseArea {
            id: dotMa
            anchors.fill: parent
            anchors.margins: -2
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: dot.clicked()
        }
    }
}
