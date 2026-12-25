import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Authentic macOS 26 Tahoe Liquid Glass NSOpenPanel / NSSavePanel Footer Action Bar.
Rectangle {
    id: root

    signal newFolderRequested()

    implicitHeight: 54
    color: theme.canvasBg

    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: theme.hairline
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 10

        // New Folder button (Save / SaveFiles / Select Folder modes)
        Rectangle {
            visible: !!chooser && (chooser.isSaveMode || chooser.directory)
            Layout.preferredWidth: newFolderRow.implicitWidth + 20
            Layout.preferredHeight: 30
            radius: 8
            color: newFolderMa.pressed ? theme.pillGlassActive : (newFolderMa.containsMouse ? theme.pillGlassHover : theme.pillGlass)
            border.width: 1
            border.color: theme.pillRim

            Row {
                id: newFolderRow
                anchors.centerIn: parent
                spacing: 6

                Image {
                    width: 12; height: 12
                    anchors.verticalCenter: parent.verticalCenter
                    sourceSize: Qt.size(24, 24)
                    source: "qrc:/icons/plus" + (theme.isDark ? "" : "-dark") + ".svg"
                    opacity: 0.85
                }
                Text {
                    text: "New Folder"
                    color: theme.textPrimary
                    font.family: theme.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: newFolderMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.newFolderRequested()
            }
        }

        // Format / Filter dropdown pill (when app supplies filters)
        Rectangle {
            id: filterBtn
            visible: !!chooser && chooser.filters.length > 0
            Layout.preferredWidth: Math.min(240, filterRow.implicitWidth + 22)
            Layout.preferredHeight: 30
            radius: 8
            color: filterMa.pressed ? theme.pillGlassActive : (filterMa.containsMouse ? theme.pillGlassHover : theme.pillGlass)
            border.width: 1
            border.color: theme.pillRim

            RowLayout {
                id: filterRow
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: chooser ? chooser.activeFilterName : ""
                    color: theme.textPrimary
                    font.family: theme.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Image {
                    Layout.preferredWidth: 10
                    Layout.preferredHeight: 10
                    sourceSize: Qt.size(20, 20)
                    source: "qrc:/icons/chevron-down" + (theme.isDark ? "" : "-dark") + ".svg"
                    opacity: 0.72
                }
            }

            MouseArea {
                id: filterMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (filterMenu.opened) filterMenu.close()
                    else filterMenu.open()
                }
            }

            Popup {
                id: filterMenu
                x: 0
                y: -height - 6
                width: Math.max(210, filterBtn.width)
                padding: 5
                modal: false
                focus: true
                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

                background: Rectangle {
                    radius: 11
                    color: theme.popoverBg
                    border.width: 1
                    border.color: theme.windowBorder
                }

                contentItem: Column {
                    spacing: 2
                    Repeater {
                        model: chooser ? chooser.filters : []
                        delegate: Rectangle {
                            id: fOpt
                            required property var modelData
                            readonly property bool isActive: !!chooser && chooser.activeFilterIndex === modelData.index
                            width: filterMenu.availableWidth
                            height: 28
                            radius: 6
                            color: fOptMa.containsMouse ? theme.accent : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 6

                                Image {
                                    Layout.preferredWidth: 11
                                    Layout.preferredHeight: 11
                                    visible: fOpt.isActive
                                    sourceSize: Qt.size(22, 22)
                                    source: "qrc:/icons/checkmark.svg"
                                    opacity: fOptMa.containsMouse ? 1.0 : 0.9
                                }
                                Item {
                                    Layout.preferredWidth: 11
                                    Layout.preferredHeight: 11
                                    visible: !fOpt.isActive
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: fOpt.modelData.name
                                    color: fOptMa.containsMouse ? "#FFFFFF" : theme.textPrimary
                                    font.family: theme.uiFont
                                    font.pixelSize: 12
                                    font.weight: fOpt.isActive ? Font.Medium : Font.Normal
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: fOptMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (chooser) chooser.activeFilterIndex = fOpt.modelData.index
                                    filterMenu.close()
                                }
                            }
                        }
                    }
                }
            }
        }

        // Optional portal choices (checkboxes / option pickers supplied by apps)
        Repeater {
            model: chooser ? chooser.choices : []
            delegate: Rectangle {
                id: choicePill
                required property var modelData
                readonly property bool isCheck: !!modelData.isCheckbox
                readonly property bool checked: String(modelData.selected) === "true"
                Layout.preferredWidth: choiceRow.implicitWidth + 18
                Layout.preferredHeight: 28
                radius: 7
                color: choiceMa.containsMouse ? theme.pillGlassHover : theme.pillGlass
                border.width: 1
                border.color: theme.pillRim

                Row {
                    id: choiceRow
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        visible: choicePill.isCheck
                        width: 14; height: 14; radius: 4
                        anchors.verticalCenter: parent.verticalCenter
                        color: choicePill.checked ? theme.accent : "transparent"
                        border.width: 1
                        border.color: choicePill.checked ? theme.accent : theme.textTertiary

                        Image {
                            visible: choicePill.checked
                            anchors.centerIn: parent
                            width: 9; height: 9
                            sourceSize: Qt.size(18, 18)
                            source: "qrc:/icons/checkmark.svg"
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            if (choicePill.isCheck) return choicePill.modelData.label
                            var opts = choicePill.modelData.options || []
                            for (var i = 0; i < opts.length; i++) {
                                if (opts[i].id === choicePill.modelData.selected)
                                    return choicePill.modelData.label + ": " + opts[i].label
                            }
                            return choicePill.modelData.label
                        }
                        color: theme.textPrimary
                        font.family: theme.uiFont
                        font.pixelSize: 12
                    }
                }

                MouseArea {
                    id: choiceMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!chooser) return
                        if (choicePill.isCheck) {
                            chooser.setChoiceValue(choicePill.modelData.id, choicePill.checked ? "false" : "true")
                        } else {
                            var opts = choicePill.modelData.options || []
                            if (opts.length > 0) {
                                var curIdx = 0
                                for (var i = 0; i < opts.length; i++) {
                                    if (opts[i].id === choicePill.modelData.selected) { curIdx = i; break }
                                }
                                var nextOpt = opts[(curIdx + 1) % opts.length]
                                chooser.setChoiceValue(choicePill.modelData.id, nextOpt.id)
                            }
                        }
                    }
                }
            }
        }

        // SaveFiles summary badge
        Text {
            visible: !!chooser && chooser.mode === "save_files" && chooser.saveFileNames.length > 0
            text: chooser ? ("Saving " + chooser.saveFileNames.length + (chooser.saveFileNames.length === 1 ? " file" : " files")) : ""
            color: theme.textSecondary
            font.family: theme.uiFont
            font.pixelSize: 12
        }

        Item { Layout.fillWidth: true }

        // Cancel button
        Rectangle {
            Layout.preferredWidth: 82
            Layout.preferredHeight: 30
            radius: 8
            color: cancelMa.pressed ? theme.pillGlassActive : (cancelMa.containsMouse ? theme.pillGlassHover : theme.pillGlass)
            border.width: 1
            border.color: theme.pillRim

            Text {
                anchors.centerIn: parent
                text: "Cancel"
                color: theme.textPrimary
                font.family: theme.uiFont
                font.pixelSize: 13
                font.weight: Font.Medium
            }

            MouseArea {
                id: cancelMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (chooser) chooser.cancel()
            }
        }

        // Primary Apple Blue Action button (Save / Open / Upload / Select)
        Rectangle {
            readonly property bool enabledAction: !!chooser && chooser.canAccept
            Layout.preferredWidth: Math.max(86, acceptTxt.implicitWidth + 28)
            Layout.preferredHeight: 30
            radius: 8
            opacity: enabledAction ? 1.0 : 0.42
            color: !enabledAction
                ? theme.accent
                : (acceptMa.pressed ? "#0071E3" : (acceptMa.containsMouse ? "#1E90FF" : theme.accent))
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.20)

            Text {
                id: acceptTxt
                anchors.centerIn: parent
                text: chooser ? chooser.effectiveAcceptLabel : "Open"
                color: "#FFFFFF"
                font.family: theme.uiFont
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            MouseArea {
                id: acceptMa
                anchors.fill: parent
                enabled: parent.enabledAction
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (chooser) chooser.tryAccept()
            }
        }
    }
}
