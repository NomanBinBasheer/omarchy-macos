import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Authentic macOS 26 Tahoe NSSavePanel "Save As:" strip directly beneath the toolbar.
Rectangle {
    id: root

    readonly property bool fieldFocused: nameField.activeFocus

    signal acceptRequested()
    signal cancelRequested()

    function focusStem() {
        nameField.forceActiveFocus()
        if (chooser) {
            var stem = chooser.saveStemLength()
            nameField.select(0, stem > 0 ? stem : nameField.text.length)
        }
    }

    implicitHeight: 46
    color: theme.canvasBg

    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: theme.hairline
    }

    RowLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - 36, 540)
        spacing: 10

        Text {
            text: "Save As:"
            color: theme.textSecondary
            font.family: theme.uiFont
            font.pixelSize: 13
            font.weight: Font.Medium
            Layout.alignment: Qt.AlignVCenter
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            radius: 8
            color: theme.pillGlass
            border.width: nameField.activeFocus ? 2 : 1
            border.color: nameField.activeFocus ? theme.accent : theme.pillRim

            TextField {
                id: nameField
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                text: chooser ? chooser.saveFileName : ""
                color: theme.textPrimary
                selectionColor: theme.accent
                selectedTextColor: "#FFFFFF"
                font.family: theme.uiFont
                font.pixelSize: 13
                placeholderText: "File name"
                placeholderTextColor: theme.textTertiary
                background: Item {}
                selectByMouse: true

                onTextEdited: {
                    if (chooser) chooser.saveFileName = text
                }
                Keys.onReturnPressed: root.acceptRequested()
                Keys.onEnterPressed: root.acceptRequested()
                Keys.onEscapePressed: root.cancelRequested()
            }
        }
    }

    Component.onCompleted: {
        if (visible) Qt.callLater(focusStem)
    }
}
