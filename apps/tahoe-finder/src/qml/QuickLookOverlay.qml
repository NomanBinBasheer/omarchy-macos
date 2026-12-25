import QtQuick
import QtQuick.Layouts

// Authentic macOS 26 Tahoe Spacebar Quick Look floating Liquid Glass preview overlay.
// Supports full-res images, lazy-loaded real Qt6 Multimedia video/audio playback,
// multi-page Poppler PDF rendering, text/code preview, and Left/Right sibling stepping.
Item {
    id: root

    property bool active: false
    property string targetPath: ""
    property var info: ({})
    property int pdfPage: 0

    readonly property string iconSuffix: theme.isDark ? "" : "-dark"
    readonly property string mtype: (info && info.mediaType) ? info.mediaType : "other"
    readonly property int pdfTotal: (info && info.pdfPageCount) ? info.pdfPageCount : 1

    function openForPath(path) {
        if (!path || path.length === 0) return
        targetPath = path
        pdfPage = 0
        info = backend.inspectPath(path)
        active = true
        qlCard.forceActiveFocus()
    }

    function step(delta) {
        var next = backend.stepSiblingPath(targetPath, delta)
        if (next && next !== targetPath) {
            backend.selectOnly(next)
            openForPath(next)
        }
    }

    function dismiss() {
        active = false
        targetPath = ""
    }

    visible: active || fadeAnim.running
    opacity: active ? 1.0 : 0.0
    Behavior on opacity { NumberAnimation { id: fadeAnim; duration: 150; easing.type: Easing.OutCubic } }

    // Click outside dismisses Quick Look
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, theme.isDark ? 0.42 : 0.20)

        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss()
        }
    }

    // Floating macOS 26 Tahoe Liquid Glass Quick Look Sheet
    Rectangle {
        id: qlCard
        anchors.centerIn: parent
        width: Math.min(parent.width - 72, 760)
        height: Math.min(parent.height - 64, 540)
        radius: 18
        color: theme.popoverBg
        border.width: 1
        border.color: theme.windowBorder
        focus: root.active
        scale: root.active ? 1.0 : 0.94
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 0.6 } }

        Keys.onPressed: function(ev) {
            if (ev.key === Qt.Key_Escape || ev.key === Qt.Key_Space) {
                root.dismiss()
                ev.accepted = true
            } else if (ev.key === Qt.Key_Right) {
                root.step(1)
                ev.accepted = true
            } else if (ev.key === Qt.Key_Left) {
                root.step(-1)
                ev.accepted = true
            } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                const p = root.targetPath
                root.dismiss()
                backend.openPath(p)
                ev.accepted = true
            }
        }

        // Prevent click-through to backdrop
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ── Quick Look Title Bar ───────────────────────────────────────
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 44

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    // Close red traffic dot
                    Rectangle {
                        Layout.preferredWidth: 12
                        Layout.preferredHeight: 12
                        radius: 6
                        color: qlCloseMa.pressed ? "#D9433B" : "#FF5F57"
                        border.width: 0.75; border.color: "#E0443E"

                        Image {
                            anchors.centerIn: parent
                            width: 8; height: 8
                            sourceSize: Qt.size(24, 24)
                            source: "qrc:/icons/close.svg"
                            visible: qlCloseMa.containsMouse
                            opacity: 0.8
                        }

                        MouseArea {
                            id: qlCloseMa
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dismiss()
                        }
                    }

                    // Prev / Next sibling stepper
                    Row {
                        spacing: 4
                        QlNavBtn { iconName: "chevron-left"; onClicked: root.step(-1) }
                        QlNavBtn { iconName: "chevron-right"; onClicked: root.step(1) }
                    }

                    // File name + subtitle
                    Column {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: (root.info && root.info.name) ? root.info.name : ""
                            color: theme.textPrimary
                            font.family: theme.uiFont
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideMiddle
                            renderType: Text.NativeRendering
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: {
                                if (!root.info) return ""
                                var parts = []
                                if (root.info.kind) parts.push(root.info.kind)
                                if (root.info.sizeText && root.info.sizeText !== "--") parts.push(root.info.sizeText)
                                if (root.info.dimensions) parts.push(root.info.dimensions)
                                return parts.join(" · ")
                            }
                            color: theme.textTertiary
                            font.family: theme.uiFont
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            renderType: Text.NativeRendering
                        }
                    }

                    // Open in default app pill button
                    Rectangle {
                        Layout.preferredWidth: openLbl.implicitWidth + 20
                        Layout.preferredHeight: 26
                        radius: 13
                        color: openBtnMa.containsMouse ? theme.pillGlassHover : theme.pillGlass
                        border.width: 1; border.color: theme.pillRim

                        Text {
                            id: openLbl
                            anchors.centerIn: parent
                            text: "Open"
                            color: theme.textPrimary
                            font.family: theme.uiFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: openBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const p = root.targetPath
                                root.dismiss()
                                backend.openPath(p)
                            }
                        }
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

            // ── Quick Look Content Stage ───────────────────────────────────
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                // 1. Image Viewer
                Image {
                    visible: root.active && root.mtype === "image"
                    anchors.fill: parent
                    anchors.margins: 16
                    source: visible ? root.info.fileUrl : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                    mipmap: true
                }

                // 2. Lazy-loaded Qt6 Multimedia Video & Audio Player
                // Only loads QtMultimedia when user actually Quick Looks a video or audio file!
                Loader {
                    id: mediaLoader
                    anchors.fill: parent
                    active: root.active && (root.mtype === "video" || root.mtype === "audio")
                    source: "QuickLookMedia.qml"
                    onLoaded: {
                        if (item) {
                            item.mediaUrl = root.info.fileUrl || ""
                            item.posterUrl = root.info.thumbUrl || ""
                            item.isAudioOnly = (root.mtype === "audio")
                            item.fileTitle = root.info.name || ""
                        }
                    }
                }

                // 3. Multi-Page Poppler PDF Viewer
                Item {
                    visible: root.active && root.mtype === "pdf"
                    anchors.fill: parent

                    Image {
                        anchors.fill: parent
                        anchors.margins: 16
                        anchors.bottomMargin: root.pdfTotal > 1 ? 52 : 16
                        source: visible ? backend.pdfPageUrl(root.targetPath, root.pdfPage, 1100) : ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                    }

                    // Page stepper pill
                    Rectangle {
                        visible: root.pdfTotal > 1
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 12
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: pdfRow.implicitWidth + 16
                        height: 30
                        radius: 15
                        color: theme.pillGlass
                        border.width: 1; border.color: theme.pillRim

                        Row {
                            id: pdfRow
                            anchors.centerIn: parent
                            spacing: 10

                            QlNavBtn {
                                iconName: "chevron-left"
                                onClicked: if (root.pdfPage > 0) root.pdfPage--
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Page " + (root.pdfPage + 1) + " of " + root.pdfTotal
                                color: theme.textPrimary
                                font.family: theme.uiFont
                                font.pixelSize: 12
                            }
                            QlNavBtn {
                                iconName: "chevron-right"
                                onClicked: if (root.pdfPage < root.pdfTotal - 1) root.pdfPage++
                            }
                        }
                    }
                }

                // 4. Text / Code Viewer
                Flickable {
                    visible: root.active && root.mtype === "text"
                    anchors.fill: parent
                    anchors.margins: 18
                    contentWidth: width
                    contentHeight: qlCodeText.implicitHeight + 16
                    clip: true

                    TextEdit {
                        id: qlCodeText
                        width: parent.width
                        readOnly: true
                        selectByMouse: true
                        text: (root.info && root.info.textPreview) ? root.info.textPreview : ""
                        color: theme.textPrimary
                        selectionColor: theme.accentSoft
                        font.family: theme.monoFont
                        font.pixelSize: 12
                        wrapMode: TextEdit.WrapAnywhere
                    }
                }

                // 5. Folder / Generic File Overview
                Column {
                    visible: root.active && root.mtype !== "image" && root.mtype !== "video" && root.mtype !== "audio" && root.mtype !== "pdf" && root.mtype !== "text"
                    anchors.centerIn: parent
                    spacing: 14

                    Image {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 148; height: 148
                        sourceSize: Qt.size(256, 256)
                        source: (root.info && root.info.thumbUrl) ? root.info.thumbUrl : ""
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: (root.info && root.info.name) ? root.info.name : ""
                        color: theme.textPrimary
                        font.family: theme.uiFont
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.info
                            ? ((root.info.kind || "") + " · " + (root.info.dimensions || root.info.sizeText || "") + " · Modified " + (root.info.modifiedText || ""))
                            : ""
                        color: theme.textSecondary
                        font.family: theme.uiFont
                        font.pixelSize: 12
                    }
                }
            }
        }
    }

    component QlNavBtn: Rectangle {
        id: qnb
        property string iconName: ""
        signal clicked()

        width: 24; height: 24; radius: 12
        color: qnbMa.containsMouse ? theme.pillGlassHover : "transparent"

        Image {
            anchors.centerIn: parent
            width: 12; height: 12
            sourceSize: Qt.size(28, 28)
            source: "qrc:/icons/" + qnb.iconName + root.iconSuffix + ".svg"
            opacity: 0.82
        }

        MouseArea {
            id: qnbMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: qnb.clicked()
        }
    }
}
