import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// macOS 26 Tahoe Liquid Glass Modal Sheets: Rename, Go to Folder (Ctrl+Shift+G), and Get Info (Ctrl+I).
Item {
    id: root

    readonly property bool anyOpen: renamePop.opened || goToPop.opened || infoPop.opened || tagPop.opened

    function openRename(path) {
        if (!path || path.length === 0) return
        var info = backend.inspectPath(path)
        renamePop.targetPath = path
        renameField.text = info.name || ""
        renamePop.open()
        Qt.callLater(function() {
            renameField.forceActiveFocus()
            var dot = renameField.text.lastIndexOf(".")
            if (!info.isDir && dot > 0) renameField.select(0, dot)
            else renameField.selectAll()
        })
    }

    function openGoTo() {
        goToField.text = backend.isVirtual ? "~/" : backend.currentPath
        goToPop.open()
        Qt.callLater(function() {
            goToField.forceActiveFocus()
            goToField.selectAll()
        })
    }

    function openGetInfo(path) {
        if (!path || path.length === 0) return
        infoPop.info = backend.inspectPath(path)
        infoPop.open()
    }

    function openTagPicker() {
        if (backend.selectedPaths.length === 0) return
        tagPop.open()
    }

    // ── 1. Rename Sheet ────────────────────────────────────────────────────
    Popup {
        id: renamePop
        property string targetPath: ""
        anchors.centerIn: parent
        width: 360
        padding: 18
        modal: true
        focus: true

        background: Rectangle {
            radius: 16
            color: theme.popoverBg
            border.width: 1; border.color: theme.windowBorder
        }

        ColumnLayout {
            width: parent.width
            spacing: 12

            Text {
                text: "Rename"
                color: theme.textPrimary
                font.family: theme.uiFont
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: 8
                color: theme.pillGlass
                border.width: 1; border.color: theme.accent

                TextInput {
                    id: renameField
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: theme.textPrimary
                    selectionColor: theme.accentSoft
                    font.family: theme.uiFont
                    font.pixelSize: 13
                    selectByMouse: true
                    onAccepted: {
                        if (backend.renamePath(renamePop.targetPath, text))
                            renamePop.close()
                    }
                    Keys.onEscapePressed: renamePop.close()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }
                SheetBtn { label: "Cancel"; onClicked: renamePop.close() }
                SheetBtn {
                    label: "Rename"
                    primary: true
                    onClicked: {
                        if (backend.renamePath(renamePop.targetPath, renameField.text))
                            renamePop.close()
                    }
                }
            }
        }
    }

    // ── 2. Go to Folder Sheet (Ctrl+Shift+G / Ctrl+L) ──────────────────────
    Popup {
        id: goToPop
        anchors.centerIn: parent
        width: 440
        padding: 18
        modal: true
        focus: true

        background: Rectangle {
            radius: 16
            color: theme.popoverBg
            border.width: 1; border.color: theme.windowBorder
        }

        ColumnLayout {
            width: parent.width
            spacing: 12

            Text {
                text: "Go to Folder"
                color: theme.textPrimary
                font.family: theme.uiFont
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: 9
                color: theme.pillGlass
                border.width: 1; border.color: theme.accent

                TextInput {
                    id: goToField
                    anchors.fill: parent
                    anchors.leftMargin: 12; anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: theme.textPrimary
                    selectionColor: theme.accentSoft
                    font.family: theme.uiFont
                    font.pixelSize: 14
                    selectByMouse: true
                    onAccepted: {
                        backend.navigateTo(text)
                        goToPop.close()
                    }
                    Keys.onEscapePressed: goToPop.close()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    text: "Tip: Use ~/Pictures, /etc, or any full path"
                    color: theme.textTertiary
                    font.family: theme.uiFont
                    font.pixelSize: 11
                }
                Item { Layout.fillWidth: true }
                SheetBtn { label: "Cancel"; onClicked: goToPop.close() }
                SheetBtn {
                    label: "Go"
                    primary: true
                    onClicked: {
                        backend.navigateTo(goToField.text)
                        goToPop.close()
                    }
                }
            }
        }
    }

    // ── 3. Get Info Sheet (Ctrl+I) ─────────────────────────────────────────
    Popup {
        id: infoPop
        property var info: ({})
        anchors.centerIn: parent
        width: 340
        padding: 18
        modal: true
        focus: true

        background: Rectangle {
            radius: 16
            color: theme.popoverBg
            border.width: 1; border.color: theme.windowBorder
        }

        ColumnLayout {
            width: parent.width
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Image {
                    Layout.preferredWidth: 52; Layout.preferredHeight: 52
                    sourceSize: Qt.size(128, 128)
                    source: (infoPop.info && infoPop.info.thumbUrl) ? infoPop.info.thumbUrl : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }

                Column {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        width: parent.width
                        text: (infoPop.info && infoPop.info.name) ? infoPop.info.name : ""
                        color: theme.textPrimary
                        font.family: theme.uiFont
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        elide: Text.ElideMiddle
                    }
                    Text {
                        text: (infoPop.info && infoPop.info.sizeText) ? (infoPop.info.kind + " · " + infoPop.info.sizeText) : ""
                        color: theme.textSecondary
                        font.family: theme.uiFont
                        font.pixelSize: 12
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.hairline }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 12
                rowSpacing: 6

                Text { text: "Kind:"; color: theme.textTertiary; font.pixelSize: 12; font.family: theme.uiFont }
                Text { Layout.fillWidth: true; text: infoPop.info.kind || "--"; color: theme.textPrimary; font.pixelSize: 12; font.family: theme.uiFont; elide: Text.ElideRight }

                Text { text: "Where:"; color: theme.textTertiary; font.pixelSize: 12; font.family: theme.uiFont }
                Text { Layout.fillWidth: true; text: infoPop.info.parentDir || "--"; color: theme.textPrimary; font.pixelSize: 12; font.family: theme.uiFont; elide: Text.ElideLeft }

                Text { text: "Created:"; color: theme.textTertiary; font.pixelSize: 12; font.family: theme.uiFont }
                Text { Layout.fillWidth: true; text: infoPop.info.createdText || "--"; color: theme.textPrimary; font.pixelSize: 12; font.family: theme.uiFont }

                Text { text: "Modified:"; color: theme.textTertiary; font.pixelSize: 12; font.family: theme.uiFont }
                Text { Layout.fillWidth: true; text: infoPop.info.modifiedText || "--"; color: theme.textPrimary; font.pixelSize: 12; font.family: theme.uiFont }

                Text { text: "Permissions:"; color: theme.textTertiary; font.pixelSize: 12; font.family: theme.uiFont }
                Text { Layout.fillWidth: true; text: infoPop.info.permissions || "--"; color: theme.textPrimary; font.pixelSize: 12; font.family: theme.monoFont }
            }

            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                SheetBtn { label: "Done"; primary: true; onClicked: infoPop.close() }
            }
        }
    }

    // ── 4. Tag Picker Popover ──────────────────────────────────────────────
    Popup {
        id: tagPop
        anchors.centerIn: parent
        width: 260
        padding: 16
        modal: true
        focus: true

        background: Rectangle {
            radius: 16
            color: theme.popoverBg
            border.width: 1; border.color: theme.windowBorder
        }

        ColumnLayout {
            width: parent.width
            spacing: 12

            Text {
                text: "Assign Tags"
                color: theme.textPrimary
                font.family: theme.uiFont
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12
                Repeater {
                    model: backend.tagStore.availableTags
                    delegate: Rectangle {
                        required property var modelData
                        width: 22; height: 22; radius: 11
                        color: modelData.color
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                backend.toggleTagOnPaths(backend.selectedPaths, modelData.id)
                                tagPop.close()
                            }
                        }
                    }
                }
            }
        }
    }

    component SheetBtn: Rectangle {
        id: sb
        property string label: ""
        property bool primary: false
        signal clicked()

        width: Math.max(70, sbTxt.implicitWidth + 24)
        height: 28
        radius: 8
        color: sb.primary
            ? (sbMa.pressed ? Qt.darker(theme.accent, 1.15) : theme.accent)
            : (sbMa.containsMouse ? theme.pillGlassHover : theme.pillGlass)
        border.width: sb.primary ? 0 : 1
        border.color: theme.pillRim

        Text {
            id: sbTxt
            anchors.centerIn: parent
            text: sb.label
            color: sb.primary ? "#FFFFFF" : theme.textPrimary
            font.family: theme.uiFont
            font.pixelSize: 12
            font.weight: sb.primary ? Font.Medium : Font.Normal
        }

        MouseArea {
            id: sbMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sb.clicked()
        }
    }
}
