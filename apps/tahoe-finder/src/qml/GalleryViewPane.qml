import QtQuick
import QtQuick.Layouts

// Authentic macOS 26 Tahoe Gallery View:
// Large centered media preview stage (image / PDF / text / video thumbnail + Quick Look launch)
// above a smooth horizontal thumbnail filmstrip.
Item {
    id: root

    signal contextMenuRequested(string entryPath, real globalX, real globalY)
    signal quickLookRequested()

    readonly property var info: backend.primaryInfo
    readonly property bool hasSelection: !!(info && info.path && info.path.length > 0)

    function moveSelection(delta) {
        var cnt = backend.model.count
        if (cnt === 0) return
        var cur = backend.model.indexOfPath(backend.primaryPath)
        var next = cur < 0 ? 0 : Math.max(0, Math.min(cnt - 1, cur + delta))
        backend.selectOnly(backend.model.pathAt(next))
        filmstrip.positionViewAtIndex(next, ListView.Contain)
    }

    function ensureGallerySelection() {
        var inSaveMode = typeof chooser !== "undefined" && chooser !== null && chooser.mode === "save"
        if (visible && !inSaveMode && !hasSelection && backend.model.count > 0)
            backend.selectOnly(backend.model.pathAt(0))
    }

    Component.onCompleted: ensureGallerySelection()
    onVisibleChanged: ensureGallerySelection()

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ── Top Large Preview Stage ────────────────────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Image / Video / PDF / Folder Hero Visual
            Image {
                visible: root.hasSelection && root.info.mediaType !== "text"
                anchors.fill: parent
                anchors.margins: 24
                source: !root.hasSelection ? ""
                    : (root.info.mediaType === "image" ? root.info.fileUrl
                    : (root.info.mediaType === "pdf" ? backend.pdfPageUrl(root.info.path, 0, 900)
                    : root.info.thumbUrl))
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                mipmap: true
            }

            // Text / Code Preview Card
            Rectangle {
                visible: root.hasSelection && root.info.mediaType === "text"
                anchors.fill: parent
                anchors.margins: 24
                radius: 12
                color: theme.isDark ? Qt.rgba(0.06, 0.07, 0.09, 0.85) : Qt.rgba(0.98, 0.985, 0.995, 0.98)
                border.width: 1
                border.color: theme.hairline

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 16
                    contentWidth: width
                    contentHeight: codeTxt.implicitHeight
                    clip: true

                    Text {
                        id: codeTxt
                        width: parent.width
                        text: (root.info && root.info.textPreview) ? root.info.textPreview : ""
                        color: theme.textPrimary
                        font.family: theme.monoFont
                        font.pixelSize: 12
                        wrapMode: Text.WrapAnywhere
                    }
                }
            }

            // Floating Play / Quick Look pill button on video items
            Rectangle {
                visible: root.hasSelection && (root.info.mediaType === "video" || root.info.mediaType === "audio")
                anchors.centerIn: parent
                width: 60; height: 60; radius: 30
                color: Qt.rgba(0, 0, 0, 0.62)
                border.width: 1.5; border.color: Qt.rgba(1, 1, 1, 0.72)

                Image {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: 2
                    width: 24; height: 24
                    sourceSize: Qt.size(48, 48)
                    source: "qrc:/icons/play.svg"
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.quickLookRequested()
                }
            }

            MouseArea {
                anchors.fill: parent
                z: -1
                onDoubleClicked: if (root.hasSelection) backend.openPath(root.info.path)
            }

            Text {
                anchors.centerIn: parent
                visible: !root.hasSelection
                text: backend.model.count === 0 ? "This folder is empty" : "Select an item to preview"
                color: theme.textTertiary
                font.family: theme.uiFont
                font.pixelSize: 14
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.hairline }

        // ── Bottom Horizontal Thumbnail Filmstrip ──────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 96

            ListView {
                id: filmstrip
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 10
                anchors.bottomMargin: 10
                orientation: ListView.Horizontal
                model: backend.model
                spacing: 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: fItem
                    required property string name
                    required property string path
                    required property string thumbUrl
                    required property bool matchesFilter
                    readonly property bool selected: backend.primaryPath === path
                    opacity: matchesFilter ? 1.0 : 0.36

                    width: 74
                    height: 76
                    radius: 8
                    color: selected ? theme.iconSelectBacking : "transparent"
                    border.width: selected ? 2 : 0
                    border.color: theme.accent

                    Image {
                        anchors.centerIn: parent
                        width: 60
                        height: 60
                        sourceSize: Qt.size(128, 128)
                        source: fItem.thumbUrl
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                        mipmap: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(ev) {
                            backend.selectOnly(fItem.path)
                            if (ev.button === Qt.RightButton) {
                                const pt = mapToItem(null, ev.x, ev.y)
                                root.contextMenuRequested(fItem.path, pt.x, pt.y)
                            }
                        }
                        onDoubleClicked: backend.openPath(fItem.path)
                    }
                }
            }
        }
    }
}
