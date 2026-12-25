import QtQuick
import QtQuick.Controls

// Authentic macOS 26 Tahoe Liquid Glass Context Menu
// (matching tr_finder_5.jpg + inline Tags dots from tr_finder_3.jpg + Tahoe Folder Colors from tr_finder_4.jpg).
Popup {
    id: root

    property string entryPath: ""
    property bool isEmptyArea: false
    property var entryInfo: ({})

    signal renameRequested(string path)
    signal quickLookRequested(string path)
    signal getInfoRequested(string path)
    signal newFolderRequested()

    readonly property bool isDir: !isEmptyArea && entryInfo && !!entryInfo.isDir

    function openForEntry(path, gx, gy, winW, winH) {
        isEmptyArea = false
        entryPath = path
        entryInfo = backend.inspectPath(path)
        x = Math.max(8, Math.min(gx, winW - width - 10))
        y = Math.max(8, Math.min(gy, winH - implicitHeight - 12))
        open()
    }

    function openForEmpty(gx, gy, winW, winH) {
        isEmptyArea = true
        entryPath = ""
        entryInfo = ({})
        x = Math.max(8, Math.min(gx, winW - width - 10))
        y = Math.max(8, Math.min(gy, winH - 220))
        open()
    }

    width: 218
    padding: 6
    focus: true

    background: Rectangle {
        radius: 13
        color: theme.popoverBg
        border.width: 1
        border.color: theme.windowBorder
    }

    Column {
        width: parent.width
        spacing: 2

        // ── Empty folder background menu ───────────────────────────────────
        CtxRow {
            visible: root.isEmptyArea && !backend.isVirtual
            text: "New Folder"
            shortcutText: "⇧⌃N"
            onTriggered: { root.close(); root.newFolderRequested() }
        }
        CtxRow {
            visible: root.isEmptyArea && backend.hasClipboard && !backend.isVirtual
            text: "Paste Item"
            shortcutText: "⌃V"
            onTriggered: { root.close(); backend.pasteFromClipboard() }
        }
        CtxRow {
            visible: root.isEmptyArea
            text: "Open in Terminal"
            onTriggered: { root.close(); backend.openInTerminal() }
        }
        CtxRow {
            visible: root.isEmptyArea
            text: "Refresh"
            shortcutText: "F5"
            onTriggered: { root.close(); backend.refresh() }
        }

        // ── Item context menu ──────────────────────────────────────────────
        CtxRow {
            visible: !root.isEmptyArea
            text: "Open"
            shortcutText: "⌃O"
            onTriggered: { root.close(); backend.openPath(root.entryPath) }
        }
        CtxRow {
            visible: !root.isEmptyArea
            text: "Quick Look"
            shortcutText: "Space"
            onTriggered: { root.close(); root.quickLookRequested(root.entryPath) }
        }
        CtxRow {
            visible: !root.isEmptyArea
            text: "Get Info"
            shortcutText: "⌃I"
            onTriggered: { root.close(); root.getInfoRequested(root.entryPath) }
        }

        CtxSep { visible: !root.isEmptyArea }

        CtxRow {
            visible: !root.isEmptyArea && !backend.isTrash
            text: "Rename"
            shortcutText: "F2"
            onTriggered: { root.close(); root.renameRequested(root.entryPath) }
        }
        CtxRow {
            visible: !root.isEmptyArea && !backend.isTrash
            text: "Duplicate"
            shortcutText: "⌃D"
            onTriggered: { root.close(); backend.duplicatePaths(backend.selectedPaths.length > 0 ? backend.selectedPaths : [root.entryPath]) }
        }
        CtxRow {
            visible: !root.isEmptyArea && !backend.isVirtual && backend.isArchivePath(root.entryPath)
            text: "Extract"
            onTriggered: { root.close(); backend.extractArchiveAsync(root.entryPath) }
        }
        CtxRow {
            visible: !root.isEmptyArea && !backend.isVirtual
            text: "Compress"
            onTriggered: { root.close(); backend.compressPaths(backend.selectedPaths.length > 0 ? backend.selectedPaths : [root.entryPath]) }
        }

        CtxSep { visible: !root.isEmptyArea }

        CtxRow {
            visible: !root.isEmptyArea && !backend.isTrash
            text: "Copy"
            shortcutText: "⌃C"
            onTriggered: { root.close(); backend.copyToClipboard(backend.selectedPaths.length > 0 ? backend.selectedPaths : [root.entryPath], false) }
        }
        CtxRow {
            visible: !root.isEmptyArea && !backend.isTrash
            text: "Cut"
            shortcutText: "⌃X"
            onTriggered: { root.close(); backend.copyToClipboard(backend.selectedPaths.length > 0 ? backend.selectedPaths : [root.entryPath], true) }
        }
        CtxRow {
            visible: !root.isEmptyArea
            text: "Copy Path"
            onTriggered: { root.close(); backend.copyPathString(root.entryPath) }
        }
        CtxRow {
            visible: !root.isEmptyArea && root.isDir
            text: "Open in New Tab"
            onTriggered: { root.close(); backend.newTab(root.entryPath) }
        }
        CtxRow {
            visible: !root.isEmptyArea && root.isDir
            text: "Open in Terminal"
            onTriggered: { root.close(); backend.openInTerminal(root.entryPath) }
        }

        // Inline macOS Tags dot picker
        CtxSep { visible: !root.isEmptyArea && !backend.isTrash }

        Item {
            visible: !root.isEmptyArea && !backend.isTrash
            width: parent.width
            height: 44

            Column {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.topMargin: 4
                spacing: 6

                Text {
                    text: "Tags"
                    color: theme.textTertiary
                    font.family: theme.uiFont
                    font.pixelSize: 11
                }

                Row {
                    spacing: 9
                    Repeater {
                        model: backend.tagStore.availableTags
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: !!(root.entryInfo && root.entryInfo.tags && root.entryInfo.tags.indexOf(modelData.id) >= 0)

                            width: 15; height: 15; radius: 7.5
                            color: modelData.color
                            border.width: active ? 2 : 0
                            border.color: "#FFFFFF"
                            opacity: active ? 1.0 : 0.78

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    backend.toggleTagOnPaths(backend.selectedPaths.length > 0 ? backend.selectedPaths : [root.entryPath], modelData.id)
                                    root.close()
                                }
                            }
                        }
                    }
                }
            }
        }

        // macOS 26 Tahoe Custom Folder Color picker (shown for folders!)
        Item {
            visible: !root.isEmptyArea && root.isDir && !backend.isTrash
            width: parent.width
            height: 44

            Column {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.topMargin: 4
                spacing: 6

                Text {
                    text: "Customize Folder Color"
                    color: theme.textTertiary
                    font.family: theme.uiFont
                    font.pixelSize: 11
                }

                Row {
                    spacing: 8
                    Repeater {
                        model: backend.tagStore.availableTags
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: root.entryInfo && root.entryInfo.folderColor === modelData.id

                            width: 15; height: 15; radius: 4
                            color: modelData.color
                            border.width: active ? 2 : 0
                            border.color: "#FFFFFF"

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    backend.setFolderColorOnPath(root.entryPath, active ? "" : modelData.id)
                                    root.close()
                                }
                            }
                        }
                    }
                }
            }
        }

        CtxSep { visible: !root.isEmptyArea }

        CtxRow {
            visible: !root.isEmptyArea && backend.isTrash
            text: "Put Back"
            onTriggered: { root.close(); backend.restoreFromTrash(backend.selectedPaths.length > 0 ? backend.selectedPaths : [root.entryPath]) }
        }
        CtxRow {
            visible: !root.isEmptyArea && !backend.isTrash
            text: "Move to Trash"
            shortcutText: "Del"
            destructive: true
            onTriggered: { root.close(); backend.moveToTrash(backend.selectedPaths.length > 0 ? backend.selectedPaths : [root.entryPath]) }
        }
    }

    component CtxSep: Rectangle {
        width: parent ? parent.width - 14 : 0
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        height: visible ? 1 : 0
        color: theme.hairline
    }

    component CtxRow: Rectangle {
        id: cr
        property string text: ""
        property string shortcutText: ""
        property bool destructive: false
        signal triggered()

        width: parent ? parent.width : 0
        height: visible ? 27 : 0
        radius: 7
        color: crMa.containsMouse ? (cr.destructive ? "#FF453A" : theme.accent) : "transparent"

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: cr.text
            color: crMa.containsMouse ? "#FFFFFF" : (cr.destructive ? "#FF453A" : theme.textPrimary)
            font.family: theme.uiFont
            font.pixelSize: 12
            renderType: Text.NativeRendering
        }

        Text {
            visible: cr.shortcutText.length > 0
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: cr.shortcutText
            color: crMa.containsMouse ? Qt.rgba(1, 1, 1, 0.85) : theme.textTertiary
            font.family: theme.uiFont
            font.pixelSize: 11
        }

        MouseArea {
            id: crMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: cr.triggered()
        }
    }
}
