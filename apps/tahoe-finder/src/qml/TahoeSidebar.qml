import QtQuick
import QtQuick.Layouts

// Detached floating inset macOS 26 Tahoe Liquid Glass Sidebar card
// with inline traffic lights, Favourites, Locations, and Tags.
Rectangle {
    id: root

    property bool windowActive: true
    signal closeRequested()
    signal minimizeRequested()
    signal zoomRequested()
    signal dragWindowRequested()
    signal doubleClickTitlebar()

    readonly property string iconSuffix: theme.isDark ? "" : "-dark"

    radius: 14
    color: theme.sidebarGlass
    border.width: 1
    border.color: theme.sidebarRim

    // Subtle Liquid Glass top/bottom specular reflection
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(4, parent.radius - 1)
        gradient: Gradient {
            GradientStop { position: 0.0; color: theme.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.55) }
            GradientStop { position: 0.16; color: Qt.rgba(1, 1, 1, 0.01) }
            GradientStop { position: 1.0; color: theme.isDark ? Qt.rgba(1, 1, 1, 0.03) : Qt.rgba(1, 1, 1, 0.18) }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top inline traffic lights strip (draggable like macOS Finder titlebar)
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 42

            MouseArea {
                anchors.fill: parent
                onPressed: root.dragWindowRequested()
                onDoubleClicked: root.doubleClickTitlebar()
            }

            TrafficLights {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                windowActive: root.windowActive
                onCloseClicked: root.closeRequested()
                onMinimizeClicked: root.minimizeRequested()
                onZoomClicked: root.zoomRequested()
            }
        }

        Flickable {
            id: sidebarScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.bottomMargin: 8
            contentWidth: width
            contentHeight: sideCol.implicitHeight + 12
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: sideCol
                width: sidebarScroll.width
                leftPadding: 8
                rightPadding: 8
                spacing: 2

                // Top items (Recents)
                Repeater {
                    model: backend.sidebarTop
                    delegate: SidebarRow {
                        required property var modelData
                        width: sideCol.width - 16
                        label: modelData.label
                        targetPath: modelData.path
                        iconName: modelData.icon
                    }
                }

                // Favourites section
                SidebarHeader {
                    width: sideCol.width - 16
                    text: "Favourites"
                    property bool expanded: true
                    onToggled: expanded = !expanded
                    id: favHeader
                }

                Repeater {
                    model: favHeader.expanded ? backend.sidebarFavourites : []
                    delegate: SidebarRow {
                        required property var modelData
                        width: sideCol.width - 16
                        label: modelData.label
                        targetPath: modelData.path
                        iconName: modelData.icon
                    }
                }

                // Locations section
                SidebarHeader {
                    width: sideCol.width - 16
                    text: "Locations"
                    property bool expanded: true
                    onToggled: expanded = !expanded
                    id: locHeader
                }

                Repeater {
                    model: locHeader.expanded ? backend.sidebarLocations : []
                    delegate: SidebarRow {
                        required property var modelData
                        width: sideCol.width - 16
                        label: modelData.label
                        targetPath: modelData.path
                        iconName: modelData.icon
                    }
                }

                // Tags section
                SidebarHeader {
                    width: sideCol.width - 16
                    text: "Tags"
                    property bool expanded: true
                    onToggled: expanded = !expanded
                    id: tagHeader
                }

                Repeater {
                    model: tagHeader.expanded ? backend.tagStore.availableTags : []
                    delegate: SidebarTagRow {
                        required property var modelData
                        width: sideCol.width - 16
                        label: modelData.label
                        tagId: modelData.id
                        dotColor: modelData.color
                    }
                }
            }
        }
    }

    component SidebarHeader: Item {
        id: hdr
        property string text: ""
        signal toggled()

        height: 26

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            text: hdr.text
            color: theme.textTertiary
            font.family: theme.uiFont
            font.pixelSize: 11
            font.weight: Font.DemiBold
            renderType: Text.NativeRendering
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: hdr.toggled()
        }
    }

    component SidebarRow: Rectangle {
        id: srow
        property string label: ""
        property string targetPath: ""
        property string iconName: "sb-folder"
        readonly property bool active: backend.currentPath === targetPath

        height: 27
        radius: 7
        color: active ? theme.sidebarRowActive : (srowMa.containsMouse ? theme.sidebarRowHover : "transparent")

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 9
            anchors.rightMargin: 9
            spacing: 8

            Image {
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                Layout.alignment: Qt.AlignVCenter
                sourceSize: Qt.size(40, 40)
                source: "qrc:/icons/" + srow.iconName + (srow.active ? "-blue" : root.iconSuffix) + ".svg"
                fillMode: Image.PreserveAspectFit
                opacity: srow.active ? 1.0 : 0.78
                smooth: true
                mipmap: true
            }

            Text {
                Layout.fillWidth: true
                text: srow.label
                color: srow.active ? (theme.isDark ? "#FFFFFF" : theme.accent) : theme.textPrimary
                opacity: srow.active ? 1.0 : 0.88
                font.family: theme.uiFont
                font.pixelSize: 13
                font.weight: srow.active ? Font.Medium : Font.Normal
                elide: Text.ElideRight
                renderType: Text.NativeRendering
            }
        }

        MouseArea {
            id: srowMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: backend.navigateTo(srow.targetPath)
        }
    }

    component SidebarTagRow: Rectangle {
        id: trow
        property string label: ""
        property string tagId: ""
        property color dotColor: "#8E8E93"
        readonly property string targetPath: "tag://" + tagId
        readonly property bool active: backend.currentPath === targetPath

        height: 25
        radius: 7
        color: active ? theme.sidebarRowActive : (trowMa.containsMouse ? theme.sidebarRowHover : "transparent")

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 11
            anchors.rightMargin: 9
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 10
                Layout.preferredHeight: 10
                Layout.alignment: Qt.AlignVCenter
                radius: 5
                color: trow.dotColor
            }

            Text {
                Layout.fillWidth: true
                text: trow.label
                color: theme.textPrimary
                opacity: trow.active ? 1.0 : 0.86
                font.family: theme.uiFont
                font.pixelSize: 13
                font.weight: trow.active ? Font.Medium : Font.Normal
                elide: Text.ElideRight
                renderType: Text.NativeRendering
            }
        }

        MouseArea {
            id: trowMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: backend.navigateTo(trow.targetPath)
        }
    }
}
