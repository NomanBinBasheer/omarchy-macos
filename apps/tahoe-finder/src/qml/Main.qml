import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win

    readonly property bool isChooser: typeof chooser !== "undefined" && chooser !== null
    readonly property bool overwriteOpen: isChooser && !!chooser.overwritePromptOpen

    width: isChooser ? 980 : 1060
    height: isChooser ? 640 : 680
    minimumWidth: 740
    minimumHeight: 460
    visible: true
    title: isChooser ? chooser.title : backend.windowTitle
    color: "transparent"

    readonly property bool typing: toolbar.searchFocused || (saveHeader.visible && saveHeader.fieldFocused) || dialogs.anyOpen || quickLook.active || overwriteOpen

    onClosing: function(close) {
        if (isChooser) chooser.handleWindowClosed()
    }

    // ── Complete macOS 26 Tahoe + Linux Keyboard Shortcuts ────────────────
    Shortcut { sequence: "Ctrl+1"; enabled: !win.typing; onActivated: backend.viewMode = 0 }
    Shortcut { sequence: "Ctrl+2"; enabled: !win.typing; onActivated: backend.viewMode = 1 }
    Shortcut { sequence: "Ctrl+3"; enabled: !win.typing; onActivated: backend.viewMode = 2 }
    Shortcut { sequence: "Ctrl+4"; enabled: !win.typing; onActivated: backend.viewMode = 3 }

    Shortcut {
        sequence: "Space"
        enabled: !win.typing
        onActivated: {
            if (backend.primaryPath.length > 0)
                quickLook.openForPath(backend.primaryPath)
        }
    }

    Shortcut {
        sequence: "Return"
        enabled: !win.typing
        onActivated: {
            if (win.isChooser) {
                if (backend.primaryPath.length > 0 && backend.primaryInfo && backend.primaryInfo.isDir)
                    backend.openPath(backend.primaryPath)
                else
                    chooser.tryAccept()
            } else if (backend.primaryPath.length > 0) {
                backend.openPath(backend.primaryPath)
            }
        }
    }
    Shortcut {
        sequence: "Escape"
        enabled: win.isChooser && !toolbar.searchFocused && !dialogs.anyOpen && !quickLook.active
        onActivated: {
            if (win.overwriteOpen) chooser.cancelOverwrite()
            else chooser.cancel()
        }
    }
    Shortcut {
        sequence: "Ctrl+O"
        enabled: !win.typing
        onActivated: if (backend.primaryPath.length > 0) backend.openPath(backend.primaryPath)
    }
    Shortcut {
        sequence: "Ctrl+Down"
        enabled: !win.typing
        onActivated: if (backend.primaryPath.length > 0) backend.openPath(backend.primaryPath)
    }

    Shortcut { sequence: "Backspace"; enabled: !win.typing; onActivated: backend.goUp() }
    Shortcut { sequence: "Alt+Up"; enabled: !win.typing; onActivated: backend.goUp() }
    Shortcut { sequence: "Ctrl+Up"; enabled: !win.typing; onActivated: backend.goUp() }
    Shortcut { sequence: "Alt+Left"; enabled: !win.typing; onActivated: backend.goBack() }
    Shortcut { sequence: "Ctrl+["; enabled: !win.typing; onActivated: backend.goBack() }
    Shortcut { sequence: "Alt+Right"; enabled: !win.typing; onActivated: backend.goForward() }
    Shortcut { sequence: "Ctrl+]"; enabled: !win.typing; onActivated: backend.goForward() }

    Shortcut {
        sequence: "Left"
        enabled: !win.typing
        onActivated: {
            if (backend.viewMode === 0) iconPane.moveSelection(-1)
            else if (backend.viewMode === 2) columnPane.moveHorizontal(-1)
            else if (backend.viewMode === 3) galleryPane.moveSelection(-1)
        }
    }
    Shortcut {
        sequence: "Right"
        enabled: !win.typing
        onActivated: {
            if (backend.viewMode === 0) iconPane.moveSelection(1)
            else if (backend.viewMode === 2) columnPane.moveHorizontal(1)
            else if (backend.viewMode === 3) galleryPane.moveSelection(1)
        }
    }
    Shortcut {
        sequence: "Up"
        enabled: !win.typing && backend.viewMode !== 3
        onActivated: {
            if (backend.viewMode === 0) iconPane.moveSelection(-iconPane.columnsCount)
            else if (backend.viewMode === 1) listPane.moveSelection(-1)
            else if (backend.viewMode === 2) columnPane.moveVertical(-1)
        }
    }
    Shortcut {
        sequence: "Down"
        enabled: !win.typing && backend.viewMode !== 3
        onActivated: {
            if (backend.viewMode === 0) iconPane.moveSelection(iconPane.columnsCount)
            else if (backend.viewMode === 1) listPane.moveSelection(1)
            else if (backend.viewMode === 2) columnPane.moveVertical(1)
        }
    }

    Shortcut {
        sequence: "F2"
        enabled: !win.typing && backend.primaryPath.length > 0 && !backend.isTrash
        onActivated: dialogs.openRename(backend.primaryPath)
    }
    Shortcut {
        sequence: "Ctrl+Shift+N"
        enabled: !win.typing && !backend.isVirtual
        onActivated: {
            var created = backend.createNewFolder()
            if (created.length > 0) dialogs.openRename(created)
        }
    }
    Shortcut {
        sequence: "Ctrl+D"
        enabled: !win.typing && backend.selectedPaths.length > 0 && !backend.isTrash
        onActivated: backend.duplicatePaths(backend.selectedPaths)
    }
    Shortcut {
        sequence: "Ctrl+C"
        enabled: !win.typing && backend.selectedPaths.length > 0
        onActivated: backend.copyToClipboard(backend.selectedPaths, false)
    }
    Shortcut {
        sequence: "Ctrl+X"
        enabled: !win.typing && backend.selectedPaths.length > 0 && !backend.isTrash
        onActivated: backend.copyToClipboard(backend.selectedPaths, true)
    }
    Shortcut {
        sequence: "Ctrl+V"
        enabled: !win.typing && !backend.isVirtual
        onActivated: backend.pasteFromClipboard()
    }
    Shortcut {
        sequence: "Delete"
        enabled: !win.typing && backend.selectedPaths.length > 0 && !backend.isTrash
        onActivated: backend.moveToTrash(backend.selectedPaths)
    }
    Shortcut {
        sequence: "Ctrl+Backspace"
        enabled: !win.typing && backend.selectedPaths.length > 0 && !backend.isTrash
        onActivated: backend.moveToTrash(backend.selectedPaths)
    }
    Shortcut {
        sequence: "Ctrl+Z"
        enabled: !win.typing && backend.canUndo
        onActivated: backend.undoLastAction()
    }
    Shortcut {
        sequence: "Ctrl+I"
        enabled: !win.typing && backend.primaryPath.length > 0
        onActivated: dialogs.openGetInfo(backend.primaryPath)
    }
    Shortcut { sequence: "Ctrl+Shift+P"; enabled: !win.typing; onActivated: backend.showInspector = !backend.showInspector }
    Shortcut { sequence: "Ctrl+F"; onActivated: toolbar.focusSearch() }
    Shortcut { sequence: "Ctrl+Shift+G"; enabled: !dialogs.anyOpen; onActivated: dialogs.openGoTo() }
    Shortcut { sequence: "Ctrl+L"; enabled: !dialogs.anyOpen; onActivated: dialogs.openGoTo() }
    Shortcut { sequence: "Ctrl+H"; enabled: !win.typing; onActivated: backend.model.showHidden = !backend.model.showHidden }
    Shortcut { sequence: "Ctrl+Shift+."; enabled: !win.typing; onActivated: backend.model.showHidden = !backend.model.showHidden }
    Shortcut { sequence: "Ctrl+A"; enabled: !win.typing; onActivated: backend.selectAll() }
    Shortcut { sequence: "Ctrl+T"; enabled: !dialogs.anyOpen && !win.isChooser; onActivated: backend.newTab() }
    Shortcut {
        sequence: "Ctrl+W"
        enabled: !dialogs.anyOpen
        onActivated: {
            if (win.isChooser) chooser.cancel()
            else if (backend.tabs.length > 1) backend.closeTab(backend.activeTabIndex)
            else win.close()
        }
    }
    Shortcut { sequence: "Ctrl+N"; enabled: !dialogs.anyOpen && !win.isChooser; onActivated: backend.newFinderWindow() }
    Shortcut { sequence: "F5"; enabled: !win.typing; onActivated: backend.refresh() }
    Shortcut { sequence: "Ctrl+R"; enabled: !win.typing; onActivated: backend.refresh() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: { if (win.isChooser) chooser.cancel(); else Qt.quit() } }

    // ── Outer macOS 26 Tahoe Rounded Window Shell ─────────────────────────
    Rectangle {
        id: shell
        anchors.fill: parent
        radius: 18
        color: theme.windowShell
        border.width: 1
        border.color: win.active ? theme.windowBorder : Qt.rgba(theme.windowBorder.r, theme.windowBorder.g, theme.windowBorder.b, theme.windowBorder.a * 0.5)
        clip: true

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ── Left Detached Floating Liquid Glass Sidebar ───────────────
            Item {
                Layout.preferredWidth: 222
                Layout.fillHeight: true

                TahoeSidebar {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    anchors.rightMargin: 4
                    windowActive: win.active
                    onCloseRequested: {
                        if (win.isChooser) chooser.cancel()
                        else win.close()
                    }
                    onMinimizeRequested: backend.minimizeWindow()
                    onZoomRequested: backend.zoomWindow()
                    onDragWindowRequested: win.startSystemMove()
                    onDoubleClickTitlebar: backend.zoomWindow()
                }
            }

            // ── Right Main Finder Content Surface ─────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: theme.canvasBg
                radius: 0

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // 1. Unified macOS 26 Tahoe Liquid Glass Toolbar
                    TahoeToolbar {
                        id: toolbar
                        Layout.fillWidth: true
                        Layout.preferredHeight: 52
                        onDragWindowRequested: win.startSystemMove()
                        onDoubleClickTitlebar: backend.zoomWindow()
                        onNewFolderRequested: {
                            var created = backend.createNewFolder()
                            if (created.length > 0) dialogs.openRename(created)
                        }
                        onGoToFolderRequested: dialogs.openGoTo()
                        onGetInfoRequested: if (backend.primaryPath.length > 0) dialogs.openGetInfo(backend.primaryPath)
                        onQuickLookRequested: if (backend.primaryPath.length > 0) quickLook.openForPath(backend.primaryPath)
                        onTagPickerRequested: dialogs.openTagPicker()
                    }

                    // 1b. macOS 26 Tahoe NSSavePanel "Save As:" filename strip (Save mode only)
                    TahoeSaveHeader {
                        id: saveHeader
                        visible: win.isChooser && chooser.mode === "save"
                        Layout.fillWidth: true
                        Layout.preferredHeight: visible ? 46 : 0
                        onAcceptRequested: if (chooser) chooser.tryAccept()
                        onCancelRequested: if (chooser) chooser.cancel()
                    }

                    // 2. macOS Finder Tab Bar (shown cleanly only when 2+ tabs are open!)
                    Rectangle {
                        visible: backend.tabs.length > 1
                        Layout.fillWidth: true
                        Layout.preferredHeight: visible ? 28 : 0
                        color: "transparent"

                        Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: theme.hairline }
                        Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: theme.hairline }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 4

                            Repeater {
                                model: backend.tabs
                                delegate: Rectangle {
                                    id: tabItem
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 22
                                    radius: 6
                                    color: modelData.active ? theme.sidebarRowActive : (tabMa.containsMouse ? theme.sidebarRowHover : "transparent")

                                    Text {
                                        anchors.centerIn: parent
                                        width: parent.width - 36
                                        horizontalAlignment: Text.AlignHCenter
                                        text: tabItem.modelData.title
                                        color: tabItem.modelData.active ? theme.textPrimary : theme.textSecondary
                                        font.family: theme.uiFont
                                        font.pixelSize: 12
                                        font.weight: tabItem.modelData.active ? Font.Medium : Font.Normal
                                        elide: Text.ElideRight
                                    }

                                    MouseArea {
                                        id: tabMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: backend.switchTab(tabItem.modelData.index)
                                    }

                                    Rectangle {
                                        visible: tabMa.containsMouse || tabCloseMa.containsMouse
                                        anchors.left: parent.left
                                        anchors.leftMargin: 5
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 14; height: 14; radius: 7
                                        color: tabCloseMa.containsMouse ? theme.pillGlassActive : "transparent"

                                        Image {
                                            anchors.centerIn: parent
                                            width: 8; height: 8
                                            sourceSize: Qt.size(20, 20)
                                            source: "qrc:/icons/xmark" + (theme.isDark ? "" : "-dark") + ".svg"
                                            opacity: 0.75
                                        }

                                        MouseArea {
                                            id: tabCloseMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: backend.closeTab(tabItem.modelData.index)
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 22; Layout.preferredHeight: 22; radius: 6
                                color: addTabMa.containsMouse ? theme.sidebarRowHover : "transparent"
                                Image {
                                    anchors.centerIn: parent
                                    width: 12; height: 12
                                    sourceSize: Qt.size(24, 24)
                                    source: "qrc:/icons/plus" + (theme.isDark ? "" : "-dark") + ".svg"
                                    opacity: 0.72
                                }
                                MouseArea {
                                    id: addTabMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.newTab()
                                }
                            }
                        }
                    }

                    // 3. Main View Area + Toggleable Right Inspector Pane
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        StackLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            currentIndex: backend.viewMode

                            IconViewPane {
                                id: iconPane
                                onContextMenuRequested: function(p, gx, gy) { ctxMenu.openForEntry(p, gx, gy, win.width, win.height) }
                                onEmptyContextMenuRequested: function(gx, gy) { ctxMenu.openForEmpty(gx, gy, win.width, win.height) }
                            }

                            ListViewPane {
                                id: listPane
                                onContextMenuRequested: function(p, gx, gy) { ctxMenu.openForEntry(p, gx, gy, win.width, win.height) }
                                onEmptyContextMenuRequested: function(gx, gy) { ctxMenu.openForEmpty(gx, gy, win.width, win.height) }
                            }

                            ColumnViewPane {
                                id: columnPane
                                onContextMenuRequested: function(p, gx, gy) { ctxMenu.openForEntry(p, gx, gy, win.width, win.height) }
                                onQuickLookRequested: if (backend.primaryPath.length > 0) quickLook.openForPath(backend.primaryPath)
                            }

                            GalleryViewPane {
                                id: galleryPane
                                onContextMenuRequested: function(p, gx, gy) { ctxMenu.openForEntry(p, gx, gy, win.width, win.height) }
                                onQuickLookRequested: if (backend.primaryPath.length > 0) quickLook.openForPath(backend.primaryPath)
                            }
                        }

                        // Right-hand Preview & Info Inspector (hidden in Column View since Column View has its own preview column)
                        TahoeInspector {
                            visible: backend.showInspector && backend.viewMode !== 2
                            Layout.preferredWidth: visible ? 268 : 0
                            Layout.fillHeight: true
                            onQuickLookRequested: if (backend.primaryPath.length > 0) quickLook.openForPath(backend.primaryPath)
                        }
                    }

                    // 4. Bottom Path Bar + Status Bar + Icon Size Slider
                    TahoeBottomBar {
                        Layout.fillWidth: true
                    }

                    // 5. macOS 26 Tahoe FileChooser Action Bar (Open / Save / Filter / New Folder)
                    TahoeChooserFooter {
                        visible: win.isChooser
                        Layout.fillWidth: true
                        Layout.preferredHeight: visible ? 54 : 0
                        onNewFolderRequested: {
                            var created = backend.createNewFolder()
                            if (created.length > 0) dialogs.openRename(created)
                        }
                    }
                }
            }
        }

        // ── Unobtrusive macOS Tahoe Toast Pill ─────────────────────────────
        Rectangle {
            visible: backend.toastMessage.length > 0
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 64
            anchors.horizontalCenter: parent.horizontalCenter
            width: toastTxt.implicitWidth + 28
            height: 30
            radius: 15
            color: theme.popoverBg
            border.width: 1
            border.color: theme.windowBorder
            z: 25

            Text {
                id: toastTxt
                anchors.centerIn: parent
                text: backend.toastMessage
                color: theme.textPrimary
                font.family: theme.uiFont
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }

        // ── Context Menu ───────────────────────────────────────────────────
        FinderContextMenu {
            id: ctxMenu
            onRenameRequested: function(p) { dialogs.openRename(p) }
            onQuickLookRequested: function(p) { quickLook.openForPath(p) }
            onGetInfoRequested: function(p) { dialogs.openGetInfo(p) }
            onNewFolderRequested: {
                var created = backend.createNewFolder()
                if (created.length > 0) dialogs.openRename(created)
            }
        }

        // ── Modal Sheets (Rename / Go To / Get Info / Tags) ────────────────
        FinderDialogs {
            id: dialogs
            anchors.fill: parent
            z: 30
        }

        // ── macOS Liquid Glass Overwrite Confirmation Sheet ────────────────
        Rectangle {
            visible: win.overwriteOpen
            anchors.fill: parent
            radius: 18
            color: Qt.rgba(0, 0, 0, 0.42)
            z: 35

            MouseArea { anchors.fill: parent }

            Rectangle {
                anchors.centerIn: parent
                width: 390
                height: owCol.implicitHeight + 36
                radius: 14
                color: theme.popoverBg
                border.width: 1
                border.color: theme.windowBorder

                ColumnLayout {
                    id: owCol
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 12

                    Text {
                        text: "Replace existing file?"
                        color: theme.textPrimary
                        font.family: theme.uiFont
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }

                    Text {
                        Layout.fillWidth: true
                        text: win.isChooser ? chooser.overwritePromptText : ""
                        color: theme.textSecondary
                        font.family: theme.uiFont
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        spacing: 8

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            Layout.preferredWidth: 82
                            Layout.preferredHeight: 28
                            radius: 7
                            color: owCancelMa.containsMouse ? theme.pillGlassHover : theme.pillGlass
                            border.width: 1
                            border.color: theme.pillRim
                            Text {
                                anchors.centerIn: parent
                                text: "Cancel"
                                color: theme.textPrimary
                                font.family: theme.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }
                            MouseArea {
                                id: owCancelMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (chooser) chooser.cancelOverwrite()
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 88
                            Layout.preferredHeight: 28
                            radius: 7
                            color: owReplaceMa.pressed ? "#0071E3" : (owReplaceMa.containsMouse ? "#1E90FF" : theme.accent)
                            Text {
                                anchors.centerIn: parent
                                text: "Replace"
                                color: "#FFFFFF"
                                font.family: theme.uiFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                id: owReplaceMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (chooser) chooser.confirmOverwrite()
                            }
                        }
                    }
                }
            }
        }

        // ── macOS Spacebar Quick Look Floating Overlay ─────────────────────
        QuickLookOverlay {
            id: quickLook
            anchors.fill: parent
            z: 40
        }
    }

    Component.onCompleted: {
        if (!isChooser && typeof initialInfoPath !== "undefined" && initialInfoPath.length > 0) {
            Qt.callLater(function() { dialogs.openGetInfo(initialInfoPath) })
        }
    }
}
