import QtQuick
import QtQuick.Controls

// Authentic macOS 26 Tahoe Path Bar (Macintosh HD › home › ...) + Status Bar with Icon Size Slider.
Column {
    id: root

    readonly property string iconSuffix: theme.isDark ? "" : "-dark"

    spacing: 0

    // ── 1. Path Bar ────────────────────────────────────────────────────────
    Rectangle {
        width: root.width
        height: 26
        color: "transparent"

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: theme.hairline
        }

        Flickable {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            contentWidth: pathRow.implicitWidth
            contentHeight: height
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Row {
                id: pathRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Repeater {
                    model: backend.pathSegments
                    delegate: Row {
                        required property int index
                        required property var modelData
                        spacing: 4

                        Image {
                            visible: index > 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10; height: 10
                            sourceSize: Qt.size(24, 24)
                            source: "qrc:/icons/chevron-right" + root.iconSuffix + ".svg"
                            opacity: 0.45
                        }

                        Rectangle {
                            id: segPill
                            height: 20
                            width: segInner.implicitWidth + 10
                            radius: 5
                            anchors.verticalCenter: parent.verticalCenter
                            color: segMa.containsMouse ? theme.sidebarRowHover : "transparent"

                            Row {
                                id: segInner
                                anchors.centerIn: parent
                                spacing: 5

                                Image {
                                    width: 13; height: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    sourceSize: Qt.size(32, 32)
                                    source: modelData.icon === "folder"
                                        ? ("image://thumb/file?path=" + encodeURIComponent(modelData.path) + "&size=32")
                                        : ("qrc:/icons/" + modelData.icon + root.iconSuffix + ".svg")
                                    fillMode: Image.PreserveAspectFit
                                    opacity: modelData.icon === "folder" ? 0.96 : 0.78
                                    smooth: true
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    color: index === backend.pathSegments.length - 1 ? theme.textPrimary : theme.textSecondary
                                    font.family: theme.uiFont
                                    font.pixelSize: 12
                                    font.weight: index === backend.pathSegments.length - 1 ? Font.Medium : Font.Normal
                                    renderType: Text.NativeRendering
                                }
                            }

                            MouseArea {
                                id: segMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.navigateTo(modelData.path)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── 2. Status Bar (item count, disk space, Trash buttons, Icon Size Slider) ──
    Rectangle {
        width: root.width
        height: 28
        color: "transparent"

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: theme.hairline
        }

        // Trash quick actions on left when inside Trash
        Row {
            visible: backend.isTrash
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Rectangle {
                height: 20
                width: putBackTxt.implicitWidth + 16
                radius: 10
                visible: backend.selectedPaths.length > 0
                color: pbMa.containsMouse ? theme.pillGlassHover : theme.pillGlass
                border.width: 1; border.color: theme.pillRim
                Text {
                    id: putBackTxt
                    anchors.centerIn: parent
                    text: "Put Back"
                    color: theme.textPrimary
                    font.family: theme.uiFont
                    font.pixelSize: 11
                }
                MouseArea {
                    id: pbMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: backend.restoreFromTrash(backend.selectedPaths)
                }
            }

            Rectangle {
                height: 20
                width: emptyTxt.implicitWidth + 16
                radius: 10
                visible: backend.model.count > 0
                color: etMa.containsMouse ? Qt.rgba(1, 0.27, 0.23, 0.28) : theme.pillGlass
                border.width: 1; border.color: theme.pillRim
                Text {
                    id: emptyTxt
                    anchors.centerIn: parent
                    text: "Empty Trash"
                    color: "#FF453A"
                    font.family: theme.uiFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: etMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: backend.emptyTrash()
                }
            }
        }

        // Centered macOS item count & free storage
        Text {
            anchors.centerIn: parent
            text: backend.statusText
            color: theme.textTertiary
            font.family: theme.uiFont
            font.pixelSize: 12
            renderType: Text.NativeRendering
        }

        // Authentic macOS Tahoe Icon Size Slider on bottom-right (matching tahoe_dark_finder_home.png!)
        Slider {
            id: sizeSlider
            visible: backend.viewMode === 0
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 82
            height: 18
            from: 48
            to: 128
            stepSize: 4
            value: backend.iconSize
            onMoved: backend.iconSize = Math.round(value)

            background: Rectangle {
                x: sizeSlider.leftPadding
                y: sizeSlider.topPadding + sizeSlider.availableHeight / 2 - height / 2
                width: sizeSlider.availableWidth
                height: 3
                radius: 1.5
                color: theme.isDark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(0, 0, 0, 0.16)

                Rectangle {
                    width: sizeSlider.visualPosition * parent.width
                    height: parent.height
                    radius: 1.5
                    color: theme.isDark ? Qt.rgba(1, 1, 1, 0.48) : Qt.rgba(0, 0, 0, 0.38)
                }
            }

            handle: Rectangle {
                x: sizeSlider.leftPadding + sizeSlider.visualPosition * (sizeSlider.availableWidth - width)
                y: sizeSlider.topPadding + sizeSlider.availableHeight / 2 - height / 2
                width: 12
                height: 12
                radius: 6
                color: "#F3F5F8"
                border.width: 0.75
                border.color: Qt.rgba(0, 0, 0, 0.28)
            }
        }
    }
}
