import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Unified macOS 26 Tahoe Liquid Glass Toolbar with grouped pill capsules:
// [< | >] Folder Title  ......  [Icon | List | Column | Gallery]  [Sort ▾]  [Inspector | Tag | •••]  [🔍 Search]
Item {
    id: root

    property bool searchExpanded: false
    readonly property bool searchFocused: searchInput.activeFocus
    readonly property string iconSuffix: theme.isDark ? "" : "-dark"

    signal dragWindowRequested()
    signal doubleClickTitlebar()
    signal newFolderRequested()
    signal goToFolderRequested()
    signal getInfoRequested()
    signal quickLookRequested()
    signal tagPickerRequested()

    implicitHeight: 52

    function focusSearch() {
        searchExpanded = true
        Qt.callLater(function() {
            searchInput.forceActiveFocus()
            searchInput.selectAll()
        })
    }

    function collapseSearchIfEmpty() {
        if (searchInput.text.length === 0)
            searchExpanded = false
    }

    // Background drag surface across empty toolbar space
    MouseArea {
        anchors.fill: parent
        onPressed: root.dragWindowRequested()
        onDoubleClicked: root.doubleClickTitlebar()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 14
        spacing: 10

        // ── 1. Back / Forward Liquid Glass Capsule ─────────────────────────
        Rectangle {
            Layout.preferredWidth: 68
            Layout.preferredHeight: 32
            radius: 16
            color: theme.pillGlass
            border.width: 1
            border.color: theme.pillRim

            Row {
                anchors.fill: parent
                spacing: 0

                ToolbarIconBtn {
                    width: 33
                    height: 32
                    iconName: "chevron-left"
                    enabledState: backend.canGoBack
                    leftCap: true
                    onClicked: backend.goBack()
                }

                Rectangle {
                    width: 1
                    height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme.hairline
                }

                ToolbarIconBtn {
                    width: 33
                    height: 32
                    iconName: "chevron-right"
                    enabledState: backend.canGoForward
                    rightCap: true
                    onClicked: backend.goForward()
                }
            }
        }

        // ── 2. Folder Title ────────────────────────────────────────────────
        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 70
            text: backend.windowTitle
            color: theme.textPrimary
            font.family: theme.uiFont
            font.pixelSize: 15
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            renderType: Text.NativeRendering
        }

        // ── 3. View Switcher Capsule (Icon | List | Column | Gallery) ─────
        Rectangle {
            Layout.preferredWidth: 144
            Layout.preferredHeight: 32
            radius: 16
            color: theme.pillGlass
            border.width: 1
            border.color: theme.pillRim

            Row {
                anchors.centerIn: parent
                spacing: 2

                ViewModePillBtn { iconName: "view-icons"; modeIndex: 0; tip: "Icons (Ctrl+1)" }
                ViewModePillBtn { iconName: "view-list"; modeIndex: 1; tip: "List (Ctrl+2)" }
                ViewModePillBtn { iconName: "view-columns"; modeIndex: 2; tip: "Columns (Ctrl+3)" }
                ViewModePillBtn { iconName: "view-gallery"; modeIndex: 3; tip: "Gallery (Ctrl+4)" }
            }
        }

        // ── 4. Sort / View Options Capsule ─────────────────────────────────
        Rectangle {
            id: sortPill
            Layout.preferredWidth: 48
            Layout.preferredHeight: 32
            radius: 16
            color: (sortMa.containsMouse || sortPopup.opened) ? theme.pillGlassHover : theme.pillGlass
            border.width: 1
            border.color: theme.pillRim

            Row {
                anchors.centerIn: parent
                spacing: 3

                Image {
                    width: 15; height: 15
                    sourceSize: Qt.size(36, 36)
                    source: "qrc:/icons/sort-group" + root.iconSuffix + ".svg"
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: 0.88
                    smooth: true
                }
                Image {
                    width: 10; height: 10
                    sourceSize: Qt.size(24, 24)
                    source: "qrc:/icons/chevron-down" + root.iconSuffix + ".svg"
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: 0.65
                    smooth: true
                }
            }

            MouseArea {
                id: sortMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sortPopup.open()
            }

            Popup {
                id: sortPopup
                y: sortPill.height + 6
                x: -110
                width: 196
                padding: 6
                focus: true
                background: Rectangle {
                    radius: 12
                    color: theme.popoverBg
                    border.width: 1
                    border.color: theme.windowBorder
                }

                Column {
                    width: parent.width
                    spacing: 2

                    PopMenuRow {
                        text: "Sort by Name"
                        checked: backend.model.sortBy === "name"
                        onTriggered: { backend.model.sortBy = "name"; sortPopup.close() }
                    }
                    PopMenuRow {
                        text: "Sort by Date Modified"
                        checked: backend.model.sortBy === "modified"
                        onTriggered: { backend.model.sortBy = "modified"; sortPopup.close() }
                    }
                    PopMenuRow {
                        text: "Sort by Size"
                        checked: backend.model.sortBy === "size"
                        onTriggered: { backend.model.sortBy = "size"; sortPopup.close() }
                    }
                    PopMenuRow {
                        text: "Sort by Kind"
                        checked: backend.model.sortBy === "kind"
                        onTriggered: { backend.model.sortBy = "kind"; sortPopup.close() }
                    }
                    Rectangle { width: parent.width - 12; anchors.horizontalCenter: parent.horizontalCenter; height: 1; color: theme.hairline }
                    PopMenuRow {
                        text: backend.model.sortAscending ? "Ascending" : "Descending"
                        checked: true
                        onTriggered: { backend.model.sortAscending = !backend.model.sortAscending; sortPopup.close() }
                    }
                    PopMenuRow {
                        text: "Keep Folders on Top"
                        checked: backend.model.foldersFirst
                        onTriggered: { backend.model.foldersFirst = !backend.model.foldersFirst; sortPopup.close() }
                    }
                    PopMenuRow {
                        text: "Show Hidden Files"
                        checked: backend.model.showHidden
                        onTriggered: { backend.model.showHidden = !backend.model.showHidden; sortPopup.close() }
                    }
                }
            }
        }

        // ── 5. Actions Capsule (Inspector | Tag | ••• More) ────────────────
        Rectangle {
            id: actionPill
            Layout.preferredWidth: 102
            Layout.preferredHeight: 32
            radius: 16
            color: theme.pillGlass
            border.width: 1
            border.color: theme.pillRim

            Row {
                anchors.centerIn: parent
                spacing: 2

                CircleActionBtn {
                    iconName: "inspector-pane"
                    activeState: backend.showInspector
                    onClicked: backend.showInspector = !backend.showInspector
                }
                CircleActionBtn {
                    iconName: "tag"
                    activeState: false
                    onClicked: root.tagPickerRequested()
                }
                CircleActionBtn {
                    iconName: "more-ellipsis"
                    activeState: morePopup.opened
                    onClicked: morePopup.open()
                }
            }

            Popup {
                id: morePopup
                y: actionPill.height + 6
                x: -96
                width: 204
                padding: 6
                focus: true
                background: Rectangle {
                    radius: 12
                    color: theme.popoverBg
                    border.width: 1
                    border.color: theme.windowBorder
                }

                Column {
                    width: parent.width
                    spacing: 2

                    PopMenuRow {
                        text: "New Folder"
                        shortcutText: "⇧⌃N"
                        onTriggered: { morePopup.close(); root.newFolderRequested() }
                    }
                    PopMenuRow {
                        text: "New Tab"
                        shortcutText: "⌃T"
                        onTriggered: { morePopup.close(); backend.newTab() }
                    }
                    PopMenuRow {
                        text: "New Finder Window"
                        shortcutText: "⌃N"
                        onTriggered: { morePopup.close(); backend.newFinderWindow() }
                    }
                    Rectangle { width: parent.width - 12; anchors.horizontalCenter: parent.horizontalCenter; height: 1; color: theme.hairline }
                    PopMenuRow {
                        text: "Quick Look"
                        shortcutText: "Space"
                        onTriggered: { morePopup.close(); root.quickLookRequested() }
                    }
                    PopMenuRow {
                        text: "Get Info"
                        shortcutText: "⌃I"
                        onTriggered: { morePopup.close(); root.getInfoRequested() }
                    }
                    PopMenuRow {
                        text: "Go to Folder..."
                        shortcutText: "⇧⌃G"
                        onTriggered: { morePopup.close(); root.goToFolderRequested() }
                    }
                    Rectangle { width: parent.width - 12; anchors.horizontalCenter: parent.horizontalCenter; height: 1; color: theme.hairline }
                    PopMenuRow {
                        text: "Open in Terminal"
                        onTriggered: { morePopup.close(); backend.openInTerminal() }
                    }
                }
            }
        }

        // ── 6. Circular Search Button / Expandable Tahoe Glass Pill ────────
        Rectangle {
            id: searchBox
            Layout.preferredWidth: root.searchExpanded ? 190 : 32
            Layout.preferredHeight: 32
            radius: 16
            color: (root.searchExpanded || searchBtnMa.containsMouse) ? theme.pillGlassHover : theme.pillGlass
            border.width: 1
            border.color: searchInput.activeFocus ? theme.accent : theme.pillRim

            Behavior on Layout.preferredWidth { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

            Image {
                id: searchIcon
                anchors.left: parent.left
                anchors.leftMargin: root.searchExpanded ? 10 : 8
                anchors.verticalCenter: parent.verticalCenter
                width: 15
                height: 15
                sourceSize: Qt.size(36, 36)
                source: "qrc:/icons/search" + root.iconSuffix + ".svg"
                opacity: 0.85
                smooth: true
            }

            MouseArea {
                id: searchBtnMa
                anchors.fill: parent
                visible: !root.searchExpanded
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.focusSearch()
            }

            TextInput {
                id: searchInput
                visible: root.searchExpanded
                anchors.left: searchIcon.right
                anchors.leftMargin: 7
                anchors.right: clearSearchBtn.visible ? clearSearchBtn.left : parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                color: theme.textPrimary
                selectionColor: theme.accentSoft
                font.family: theme.uiFont
                font.pixelSize: 13
                clip: true
                selectByMouse: true
                onTextChanged: backend.model.searchQuery = text
                Keys.onEscapePressed: {
                    text = ""
                    root.searchExpanded = false
                    focus = false
                }

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: searchInput.text.length === 0
                    text: "Search"
                    color: theme.textTertiary
                    font.family: theme.uiFont
                    font.pixelSize: 13
                    renderType: Text.NativeRendering
                }
            }

            Item {
                id: clearSearchBtn
                visible: root.searchExpanded && searchInput.text.length > 0
                anchors.right: parent.right
                anchors.rightMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16

                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: theme.pillGlassActive
                    Image {
                        anchors.centerIn: parent
                        width: 9; height: 9
                        sourceSize: Qt.size(24, 24)
                        source: "qrc:/icons/xmark" + root.iconSuffix + ".svg"
                        opacity: 0.8
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        searchInput.text = ""
                        searchInput.forceActiveFocus()
                    }
                }
            }
        }
    }

    component ToolbarIconBtn: Rectangle {
        id: tbtn
        property string iconName: ""
        property bool enabledState: true
        property bool leftCap: false
        property bool rightCap: false
        signal clicked()

        radius: 15
        color: (enabledState && tbtnMa.containsMouse) ? theme.pillGlassHover : "transparent"

        Image {
            anchors.centerIn: parent
            width: 14; height: 14
            sourceSize: Qt.size(36, 36)
            source: "qrc:/icons/" + tbtn.iconName + root.iconSuffix + ".svg"
            opacity: tbtn.enabledState ? 0.90 : 0.30
            smooth: true
        }

        MouseArea {
            id: tbtnMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: tbtn.enabledState
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: tbtn.clicked()
        }
    }

    component ViewModePillBtn: Rectangle {
        id: vmbtn
        property string iconName: ""
        property int modeIndex: 0
        property string tip: ""
        readonly property bool active: backend.viewMode === modeIndex

        width: 32
        height: 26
        radius: 13
        color: active ? theme.pillGlassActive : (vmMa.containsMouse ? theme.pillGlassHover : "transparent")

        Image {
            anchors.centerIn: parent
            width: 15; height: 15
            sourceSize: Qt.size(36, 36)
            source: "qrc:/icons/" + vmbtn.iconName + root.iconSuffix + ".svg"
            opacity: vmbtn.active ? 1.0 : 0.70
            smooth: true
        }

        MouseArea {
            id: vmMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: backend.viewMode = vmbtn.modeIndex
        }
    }

    component CircleActionBtn: Rectangle {
        id: cab
        property string iconName: ""
        property bool activeState: false
        signal clicked()

        width: 30
        height: 26
        radius: 13
        color: activeState ? theme.pillGlassActive : (cabMa.containsMouse ? theme.pillGlassHover : "transparent")

        Image {
            anchors.centerIn: parent
            width: 15; height: 15
            sourceSize: Qt.size(36, 36)
            source: "qrc:/icons/" + cab.iconName + (cab.activeState ? "-blue" : root.iconSuffix) + ".svg"
            opacity: cab.activeState ? 1.0 : 0.82
            smooth: true
        }

        MouseArea {
            id: cabMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: cab.clicked()
        }
    }

    component PopMenuRow: Rectangle {
        id: prow
        property string text: ""
        property string shortcutText: ""
        property bool checked: false
        signal triggered()

        width: parent ? parent.width : 0
        height: 28
        radius: 7
        color: prowMa.containsMouse ? theme.accent : "transparent"

        Image {
            visible: prow.checked
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 12; height: 12
            sourceSize: Qt.size(28, 28)
            source: "qrc:/icons/checkmark" + (prowMa.containsMouse ? "" : root.iconSuffix) + ".svg"
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 26
            anchors.verticalCenter: parent.verticalCenter
            text: prow.text
            color: prowMa.containsMouse ? "#FFFFFF" : theme.textPrimary
            font.family: theme.uiFont
            font.pixelSize: 12
            renderType: Text.NativeRendering
        }

        Text {
            visible: prow.shortcutText.length > 0
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: prow.shortcutText
            color: prowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.85) : theme.textTertiary
            font.family: theme.uiFont
            font.pixelSize: 11
            renderType: Text.NativeRendering
        }

        MouseArea {
            id: prowMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: prow.triggered()
        }
    }
}
