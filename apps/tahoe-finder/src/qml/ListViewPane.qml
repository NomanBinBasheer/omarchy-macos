import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Authentic macOS 26 Tahoe List View:
// Sortable Name / Date Modified / Size / Kind column headers, subtle alternating row tint,
// inline disclosure chevrons (>) to expand subfolders in place, tag dots, and Apple Blue selection.
Item {
    id: root

    signal contextMenuRequested(string entryPath, real globalX, real globalY)
    signal emptyContextMenuRequested(real globalX, real globalY)

    readonly property string iconSuffix: theme.isDark ? "" : "-dark"
    readonly property bool showKindCol: width >= 580

    function moveSelection(delta) {
        var cnt = backend.model.count
        if (cnt === 0) return
        var cur = backend.model.indexOfPath(backend.primaryPath)
        var next = cur < 0 ? 0 : Math.max(0, Math.min(cnt - 1, cur + delta))
        backend.selectOnly(backend.model.pathAt(next))
        list.positionViewAtIndex(next, ListView.Contain)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ── Column Header Bar ──────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            color: "transparent"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 0

                SortHeaderCell {
                    Layout.fillWidth: true
                    label: "Name"
                    sortField: "name"
                }
                SortHeaderCell {
                    Layout.preferredWidth: 146
                    label: "Date Modified"
                    sortField: "modified"
                }
                SortHeaderCell {
                    Layout.preferredWidth: 74
                    label: "Size"
                    sortField: "size"
                    alignRight: true
                }
                SortHeaderCell {
                    visible: root.showKindCol
                    Layout.preferredWidth: visible ? 112 : 0
                    label: "Kind"
                    sortField: "kind"
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: theme.hairline
            }
        }

        // ── Rows List ──────────────────────────────────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: function(ev) {
                    if (ev.button === Qt.RightButton) {
                        const pt = mapToItem(null, ev.x, ev.y)
                        root.emptyContextMenuRequested(pt.x, pt.y)
                    } else {
                        backend.clearSelection()
                    }
                }
            }

            ListView {
                id: list
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                anchors.topMargin: 4
                anchors.bottomMargin: 4
                model: backend.model
                clip: true
                spacing: 1
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 6
                    contentItem: Rectangle {
                        radius: 3
                        color: theme.isDark ? Qt.rgba(1, 1, 1, 0.25) : Qt.rgba(0, 0, 0, 0.22)
                    }
                }

                delegate: Rectangle {
                    id: row
                    required property int index
                    required property string name
                    required property string path
                    required property bool isDir
                    required property string sizeText
                    required property string modifiedText
                    required property string kind
                    required property string smallThumbUrl
                    required property var tags
                    required property int indentLevel
                    required property bool isExpanded
                    required property bool matchesFilter

                    readonly property bool selected: backend.selectedPaths.indexOf(path) >= 0
                    opacity: matchesFilter ? 1.0 : 0.36

                    width: list.width
                    height: 28
                    radius: 6
                    color: selected ? theme.accent : (index % 2 === 1 ? theme.canvasAltRow : "transparent")

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 4 + row.indentLevel * 18
                        anchors.rightMargin: 6
                        spacing: 0

                        // Name column (disclosure arrow + icon + filename + tag dots)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Item {
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 20

                                Image {
                                    visible: row.isDir
                                    anchors.centerIn: parent
                                    width: 10; height: 10
                                    sourceSize: Qt.size(24, 24)
                                    source: "qrc:/icons/" + (row.isExpanded ? "chevron-down" : "chevron-right") + (row.selected ? "" : root.iconSuffix) + ".svg"
                                    opacity: row.selected ? 0.95 : 0.55
                                    smooth: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: row.isDir
                                    cursorShape: row.isDir ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: backend.model.toggleExpand(row.path)
                                }
                            }

                            Image {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                Layout.alignment: Qt.AlignVCenter
                                sourceSize: Qt.size(48, 48)
                                source: row.smallThumbUrl
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                smooth: true
                                mipmap: true
                            }

                            Text {
                                Layout.fillWidth: true
                                text: row.name
                                color: row.selected ? "#FFFFFF" : theme.textPrimary
                                font.family: theme.uiFont
                                font.pixelSize: 13
                                font.weight: row.selected ? Font.Medium : Font.Normal
                                elide: Text.ElideMiddle
                                renderType: Text.NativeRendering
                            }

                            Row {
                                visible: row.tags && row.tags.length > 0
                                spacing: 3
                                Layout.rightMargin: 8
                                Repeater {
                                    model: row.tags ? row.tags.slice(0, 3) : []
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: 8; height: 8; radius: 4
                                        color: backend.tagColorHex(modelData)
                                        border.width: row.selected ? 0.8 : 0
                                        border.color: "#FFFFFF"
                                    }
                                }
                            }
                        }

                        // Date Modified
                        Text {
                            Layout.preferredWidth: 146
                            Layout.leftMargin: 6
                            text: row.modifiedText
                            color: row.selected ? Qt.rgba(1, 1, 1, 0.90) : theme.textSecondary
                            font.family: theme.uiFont
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            renderType: Text.NativeRendering
                        }

                        // Size
                        Text {
                            Layout.preferredWidth: 74
                            Layout.rightMargin: 10
                            horizontalAlignment: Text.AlignRight
                            text: row.sizeText
                            color: row.selected ? Qt.rgba(1, 1, 1, 0.90) : theme.textSecondary
                            font.family: theme.uiFont
                            font.pixelSize: 12
                            renderType: Text.NativeRendering
                        }

                        // Kind
                        Text {
                            visible: root.showKindCol
                            Layout.preferredWidth: visible ? 108 : 0
                            text: row.kind
                            color: row.selected ? Qt.rgba(1, 1, 1, 0.90) : theme.textSecondary
                            font.family: theme.uiFont
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            renderType: Text.NativeRendering
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.leftMargin: row.isDir ? (22 + row.indentLevel * 18) : 0
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: function(ev) {
                            if (ev.button === Qt.RightButton) {
                                if (!row.selected) backend.selectOnly(row.path)
                                const pt = mapToItem(null, ev.x, ev.y)
                                root.contextMenuRequested(row.path, pt.x, pt.y)
                                return
                            }
                            if (ev.modifiers & Qt.ShiftModifier)
                                backend.selectRangeTo(row.path)
                            else if (ev.modifiers & Qt.ControlModifier)
                                backend.toggleSelect(row.path)
                            else
                                backend.selectOnly(row.path)
                        }
                        onDoubleClicked: function(ev) {
                            if (ev.button === Qt.LeftButton)
                                backend.openPath(row.path)
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: backend.model.count === 0
                text: backend.model.errorMessage.length > 0
                    ? backend.model.errorMessage
                    : (backend.model.searchQuery.length > 0 ? "No items match \"" + backend.model.searchQuery + "\"" : "This folder is empty")
                color: theme.textTertiary
                font.family: theme.uiFont
                font.pixelSize: 14
                renderType: Text.NativeRendering
            }
        }
    }

    component SortHeaderCell: Item {
        id: shc
        property string label: ""
        property string sortField: "name"
        property bool alignRight: false
        readonly property bool isActive: backend.model.sortBy === sortField

        height: 28

        Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: shc.alignRight ? undefined : parent.left
            anchors.leftMargin: 8
            anchors.right: shc.alignRight ? parent.right : undefined
            anchors.rightMargin: 12
            spacing: 4

            Text {
                text: shc.label
                color: shc.isActive ? theme.textPrimary : theme.textTertiary
                font.family: theme.uiFont
                font.pixelSize: 12
                font.weight: shc.isActive ? Font.DemiBold : Font.Medium
                renderType: Text.NativeRendering
            }

            Image {
                visible: shc.isActive
                anchors.verticalCenter: parent.verticalCenter
                width: 10; height: 10
                sourceSize: Qt.size(24, 24)
                source: "qrc:/icons/" + (backend.model.sortAscending ? "chevron-up" : "chevron-down") + root.iconSuffix + ".svg"
                opacity: 0.72
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (backend.model.sortBy === shc.sortField)
                    backend.model.sortAscending = !backend.model.sortAscending
                else
                    backend.model.sortBy = shc.sortField
            }
        }
    }
}
