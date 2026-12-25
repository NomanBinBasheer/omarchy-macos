import QtQuick
import QtQuick.Controls

// Authentic macOS 26 Tahoe Icon View:
// Glossy MacTahoe folders & framed photo/video/PDF thumbnails, Apple Blue filename pill on selection,
// colored tag dots, smooth dynamic icon-size scaling, and arrow-key navigation.
Item {
    id: root

    signal contextMenuRequested(string entryPath, real globalX, real globalY)
    signal emptyContextMenuRequested(real globalX, real globalY)

    readonly property int tileW: Math.round(backend.iconSize * 1.52) + 14
    readonly property int tileH: backend.iconSize + 52
    readonly property int columnsCount: Math.max(1, Math.floor((grid.width - 24) / tileW))

    function moveSelection(delta) {
        var cnt = backend.model.count
        if (cnt === 0) return
        var cur = backend.model.indexOfPath(backend.primaryPath)
        var next = cur < 0 ? 0 : Math.max(0, Math.min(cnt - 1, cur + delta))
        backend.selectOnly(backend.model.pathAt(next))
        grid.positionViewAtIndex(next, GridView.Contain)
    }

    // Background click clears selection; right-click opens folder menu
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

    GridView {
        id: grid
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 10
        anchors.bottomMargin: 8
        cellWidth: root.tileW
        cellHeight: root.tileH
        model: backend.model
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: 6
            contentItem: Rectangle {
                radius: 3
                color: theme.isDark ? Qt.rgba(1, 1, 1, 0.25) : Qt.rgba(0, 0, 0, 0.22)
            }
        }

        delegate: Item {
            id: cell
            required property int index
            required property string name
            required property string path
            required property bool isDir
            required property string thumbUrl
            required property var tags
            required property string mediaType
            required property bool matchesFilter

            readonly property bool selected: backend.selectedPaths.indexOf(path) >= 0

            width: grid.cellWidth
            height: grid.cellHeight
            opacity: matchesFilter ? 1.0 : 0.36

            Column {
                anchors.top: parent.top
                anchors.topMargin: 6
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 10
                spacing: 5

                // Icon / Thumbnail frame with macOS frosted selection backing
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: backend.iconSize + 12
                    height: backend.iconSize + 10
                    radius: 8
                    color: cell.selected ? theme.iconSelectBacking : "transparent"

                    Image {
                        anchors.centerIn: parent
                        width: backend.iconSize
                        height: backend.iconSize
                        sourceSize: Qt.size(Math.max(128, backend.iconSize * 2), Math.max(128, backend.iconSize * 2))
                        source: cell.thumbUrl
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                        mipmap: true
                        cache: true
                    }
                }

                // Filename pill + optional macOS colored tag dots
                Item {
                    width: parent.width
                    height: 36

                    readonly property int tagDotsW: (cell.tags && cell.tags.length > 0) ? (Math.min(cell.tags.length, 3) * 9 + 4) : 0

                    Rectangle {
                        id: labelPill
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        width: Math.min(parent.width, Math.ceil(labelText.paintedWidth) + parent.tagDotsW + 14)
                        height: Math.min(36, Math.ceil(labelText.paintedHeight) + 4)
                        radius: 5
                        color: cell.selected ? theme.accent : "transparent"
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        anchors.topMargin: 2
                        spacing: 4

                        Row {
                            visible: cell.tags && cell.tags.length > 0
                            anchors.top: parent.top
                            anchors.topMargin: 4
                            spacing: 2
                            Repeater {
                                model: cell.tags ? cell.tags.slice(0, 3) : []
                                delegate: Rectangle {
                                    required property string modelData
                                    width: 7; height: 7; radius: 3.5
                                    color: backend.tagColorHex(modelData)
                                    border.width: cell.selected ? 0.8 : 0
                                    border.color: "#FFFFFF"
                                }
                            }
                        }

                        Text {
                            id: labelText
                            width: Math.min(cell.width - 20 - parent.parent.tagDotsW, 140)
                            text: cell.name
                            color: cell.selected ? "#FFFFFF" : theme.textPrimary
                            font.family: theme.uiFont
                            font.pixelSize: 12
                            font.weight: cell.selected ? Font.Medium : Font.Normal
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            maximumLineCount: 2
                            elide: Text.ElideMiddle
                            renderType: Text.NativeRendering
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: function(ev) {
                    if (ev.button === Qt.RightButton) {
                        if (!cell.selected) backend.selectOnly(cell.path)
                        const pt = mapToItem(null, ev.x, ev.y)
                        root.contextMenuRequested(cell.path, pt.x, pt.y)
                        return
                    }
                    if (ev.modifiers & Qt.ShiftModifier)
                        backend.selectRangeTo(cell.path)
                    else if (ev.modifiers & Qt.ControlModifier)
                        backend.toggleSelect(cell.path)
                    else
                        backend.selectOnly(cell.path)
                }
                onDoubleClicked: function(ev) {
                    if (ev.button === Qt.LeftButton)
                        backend.openPath(cell.path)
                }
            }
        }
    }

    // Empty / Error state
    Column {
        anchors.centerIn: parent
        visible: backend.model.count === 0
        spacing: 6

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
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
