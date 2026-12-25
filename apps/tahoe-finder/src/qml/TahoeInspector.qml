import QtQuick
import QtQuick.Layouts

// Authentic macOS 26 Tahoe Right-Hand Preview & Information Inspector Pane
// (matching ms_finder_list.png, ms_finder_icon.png, and tr_finder_2.jpg).
Rectangle {
    id: root

    signal quickLookRequested()

    readonly property var info: backend.primaryInfo
    readonly property bool hasItem: !!(info && info.path && info.path.length > 0)
    readonly property string iconSuffix: theme.isDark ? "" : "-dark"

    color: theme.inspectorBg

    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: theme.hairline
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: 16
        contentWidth: width
        contentHeight: inspCol.implicitHeight + 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: inspCol
            width: parent.width
            spacing: 12
            visible: root.hasItem

            // Large crisp preview card
            Rectangle {
                width: parent.width
                height: 184
                radius: 10
                color: theme.isDark ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(0, 0, 0, 0.03)
                border.width: 1
                border.color: theme.hairline

                Image {
                    visible: root.hasItem && root.info.mediaType !== "text"
                    anchors.fill: parent
                    anchors.margins: 10
                    source: !root.hasItem ? ""
                        : (root.info.mediaType === "image" ? root.info.fileUrl
                        : (root.info.mediaType === "pdf" ? backend.pdfPageUrl(root.info.path, 0, 420)
                        : root.info.thumbUrl))
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                    mipmap: true
                }

                Text {
                    visible: root.hasItem && root.info.mediaType === "text"
                    anchors.fill: parent
                    anchors.margins: 10
                    text: (root.info && root.info.textPreview) ? root.info.textPreview.slice(0, 700) : ""
                    color: theme.textSecondary
                    font.family: theme.monoFont
                    font.pixelSize: 10
                    wrapMode: Text.WrapAnywhere
                    clip: true
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.quickLookRequested()
                }
            }

            // Title & Kind/Size
            Column {
                width: parent.width
                spacing: 2

                Text {
                    width: parent.width
                    text: root.hasItem ? root.info.name : ""
                    color: theme.textPrimary
                    font.family: theme.uiFont
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    renderType: Text.NativeRendering
                }

                Text {
                    width: parent.width
                    text: root.hasItem
                        ? (root.info.kind + (root.info.sizeText && root.info.sizeText !== "--" ? (" — " + root.info.sizeText) : ""))
                        : ""
                    color: theme.textSecondary
                    font.family: theme.uiFont
                    font.pixelSize: 12
                    renderType: Text.NativeRendering
                }
            }

            // Information table
            Column {
                width: parent.width
                spacing: 6

                Text {
                    text: "Information"
                    color: theme.textPrimary
                    font.family: theme.uiFont
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                }

                InfoRow { label: "Created"; value: root.hasItem ? (root.info.createdText || "--") : "" }
                InfoRow { label: "Modified"; value: root.hasItem ? (root.info.modifiedText || "--") : "" }
                InfoRow {
                    visible: !!(root.hasItem && root.info.dimensions && root.info.dimensions.length > 0)
                    label: root.hasItem && root.info.isDir ? "Contents" : "Dimensions"
                    value: root.hasItem ? (root.info.dimensions || "") : ""
                }
                InfoRow { label: "Permissions"; value: root.hasItem ? (root.info.permissions || "--") : "" }
            }

            Rectangle { width: parent.width; height: 1; color: theme.hairline }

            // Tags row (clickable color dots to toggle tags live!)
            Column {
                width: parent.width
                spacing: 6

                Text {
                    text: "Tags"
                    color: theme.textPrimary
                    font.family: theme.uiFont
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                }

                Row {
                    spacing: 8
                    Repeater {
                        model: backend.tagStore.availableTags
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool hasTag: !!(root.hasItem && root.info.tags && root.info.tags.indexOf(modelData.id) >= 0)

                            width: 16; height: 16; radius: 8
                            color: modelData.color
                            opacity: hasTag ? 1.0 : 0.32
                            border.width: hasTag ? 2 : 0
                            border.color: "#FFFFFF"

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.hasItem) backend.toggleTagOnPaths([root.info.path], modelData.id)
                            }
                        }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: theme.hairline }

            // macOS Quick Actions buttons row
            RowLayout {
                width: parent.width
                spacing: 6

                QuickActionBtn {
                    Layout.fillWidth: true
                    iconName: "eye"
                    label: "Quick Look"
                    onClicked: root.quickLookRequested()
                }
                QuickActionBtn {
                    Layout.fillWidth: true
                    iconName: "external"
                    label: "Open"
                    onClicked: if (root.hasItem) backend.openPath(root.info.path)
                }
                QuickActionBtn {
                    Layout.fillWidth: true
                    iconName: "terminal"
                    label: "Terminal"
                    onClicked: if (root.hasItem) backend.openInTerminal(root.info.isDir ? root.info.path : root.info.parentDir)
                }
            }
        }

        Text {
            anchors.centerIn: parent
            visible: !root.hasItem
            text: "No Selection"
            color: theme.textTertiary
            font.family: theme.uiFont
            font.pixelSize: 13
        }
    }

    component InfoRow: RowLayout {
        property string label: ""
        property string value: ""
        width: parent ? parent.width : 0
        spacing: 6

        Text {
            text: label
            color: theme.textTertiary
            font.family: theme.uiFont
            font.pixelSize: 12
            renderType: Text.NativeRendering
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            text: value
            color: theme.textPrimary
            font.family: theme.uiFont
            font.pixelSize: 12
            elide: Text.ElideLeft
            renderType: Text.NativeRendering
        }
    }

    component QuickActionBtn: Rectangle {
        id: qab
        property string iconName: ""
        property string label: ""
        signal clicked()

        height: 46
        radius: 9
        color: qabMa.containsMouse ? theme.pillGlassHover : theme.pillGlass
        border.width: 1
        border.color: theme.pillRim

        Column {
            anchors.centerIn: parent
            spacing: 4

            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 15; height: 15
                sourceSize: Qt.size(32, 32)
                source: "qrc:/icons/" + qab.iconName + root.iconSuffix + ".svg"
                opacity: 0.88
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qab.label
                color: theme.textSecondary
                font.family: theme.uiFont
                font.pixelSize: 10
                renderType: Text.NativeRendering
            }
        }

        MouseArea {
            id: qabMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: qab.clicked()
        }
    }
}
