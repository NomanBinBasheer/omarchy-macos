import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Authentic macOS 26 Tahoe Column View (Miller Columns + integrated File Preview Column).
Item {
    id: root

    signal contextMenuRequested(string entryPath, real globalX, real globalY)
    signal quickLookRequested()

    readonly property string iconSuffix: theme.isDark ? "" : "-dark"
    readonly property bool showFilePreviewCol: !!(backend.primaryInfo && backend.primaryInfo.path && !backend.primaryInfo.isDir)

    function activeColIndex() {
        const cols = backend.columnModels
        for (let i = cols.length - 1; i >= 0; --i) {
            if (cols[i] && cols[i].indexOfPath(backend.primaryPath) >= 0)
                return i
        }
        return 0
    }

    function moveVertical(delta) {
        const cols = backend.columnModels
        if (cols.length === 0) return
        const ci = activeColIndex()
        const m = cols[ci]
        if (!m || m.count === 0) return
        const cur = m.indexOfPath(backend.primaryPath)
        const next = cur < 0 ? 0 : Math.max(0, Math.min(m.count - 1, cur + delta))
        backend.selectInColumn(ci, m.pathAt(next))
    }

    function moveHorizontal(delta) {
        const cols = backend.columnModels
        if (cols.length === 0) return
        const ci = activeColIndex()
        if (delta > 0) {
            if (ci + 1 < cols.length && cols[ci + 1] && cols[ci + 1].count > 0) {
                backend.selectInColumn(ci + 1, cols[ci + 1].pathAt(0))
            }
        } else if (delta < 0 && ci > 0) {
            const parentPath = backend.columnSelectedPaths[ci - 1]
            if (parentPath && parentPath.length > 0)
                backend.selectInColumn(ci - 1, parentPath)
        }
    }

    Flickable {
        id: colScroll
        anchors.fill: parent
        contentWidth: Math.max(width, colsRow.implicitWidth)
        contentHeight: height
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.horizontal: ScrollBar {
            policy: ScrollBar.AsNeeded
            height: 6
            contentItem: Rectangle {
                radius: 3
                color: theme.isDark ? Qt.rgba(1, 1, 1, 0.25) : Qt.rgba(0, 0, 0, 0.22)
            }
        }

        Row {
            id: colsRow
            height: colScroll.height
            spacing: 0

            Repeater {
                model: backend.columnModels
                delegate: Item {
                    id: colPane
                    required property int index
                    required property var modelData
                    readonly property string activePathInCol: (index < backend.columnSelectedPaths.length) ? backend.columnSelectedPaths[index] : ""
                    readonly property bool isLastCol: index === backend.columnModels.length - 1

                    width: 236
                    height: colsRow.height

                    ListView {
                        id: colList
                        anchors.fill: parent
                        anchors.margins: 6
                        model: colPane.modelData
                        clip: true
                        spacing: 2
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            id: cRow
                            required property string name
                            required property string path
                            required property bool isDir
                            required property string smallThumbUrl
                            required property var tags
                            required property bool matchesFilter

                            readonly property bool isPrimary: backend.primaryPath === path
                            readonly property bool isAncestor: colPane.activePathInCol === path && !isPrimary
                            opacity: matchesFilter ? 1.0 : 0.36

                            width: colList.width
                            height: 28
                            radius: 7
                            color: isPrimary ? theme.accent : (isAncestor ? theme.sidebarRowActive : (cRowMa.containsMouse ? theme.sidebarRowHover : "transparent"))

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 7

                                Image {
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    Layout.alignment: Qt.AlignVCenter
                                    sourceSize: Qt.size(44, 44)
                                    source: cRow.smallThumbUrl
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    smooth: true
                                    mipmap: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: cRow.name
                                    color: cRow.isPrimary ? "#FFFFFF" : theme.textPrimary
                                    font.family: theme.uiFont
                                    font.pixelSize: 13
                                    font.weight: cRow.isPrimary ? Font.Medium : Font.Normal
                                    elide: Text.ElideMiddle
                                    renderType: Text.NativeRendering
                                }

                                Row {
                                    visible: cRow.tags && cRow.tags.length > 0
                                    spacing: 2
                                    Repeater {
                                        model: cRow.tags ? cRow.tags.slice(0, 2) : []
                                        delegate: Rectangle {
                                            required property string modelData
                                            width: 7; height: 7; radius: 3.5
                                            color: backend.tagColorHex(modelData)
                                        }
                                    }
                                }

                                Image {
                                    visible: cRow.isDir
                                    Layout.preferredWidth: 10
                                    Layout.preferredHeight: 10
                                    sourceSize: Qt.size(24, 24)
                                    source: "qrc:/icons/chevron-right" + (cRow.isPrimary ? "" : root.iconSuffix) + ".svg"
                                    opacity: cRow.isPrimary ? 0.92 : 0.45
                                }
                            }

                            MouseArea {
                                id: cRowMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: function(ev) {
                                    backend.selectInColumn(colPane.index, cRow.path)
                                    if (ev.button === Qt.RightButton) {
                                        const pt = mapToItem(null, ev.x, ev.y)
                                        root.contextMenuRequested(cRow.path, pt.x, pt.y)
                                    }
                                }
                                onDoubleClicked: function(ev) {
                                    if (ev.button === Qt.LeftButton)
                                        backend.openPath(cRow.path)
                                }
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: colPane.modelData && colPane.modelData.count === 0
                        text: "Empty"
                        color: theme.textTertiary
                        font.family: theme.uiFont
                        font.pixelSize: 12
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 1
                        color: theme.hairline
                    }
                }
            }

            // Right-hand authentic macOS Column Preview & Metadata pane when a file is selected
            TahoeInspector {
                visible: root.showFilePreviewCol
                width: Math.max(270, colScroll.width - backend.columnModels.length * 236)
                height: colsRow.height
                onQuickLookRequested: root.quickLookRequested()
            }
        }

        // Auto-scroll smoothly to newest column on the right
        Connections {
            target: backend
            function onColumnsChanged() {
                Qt.callLater(function() {
                    if (colScroll.contentWidth > colScroll.width)
                        colScroll.contentX = colScroll.contentWidth - colScroll.width
                })
            }
        }
    }
}
