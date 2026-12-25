import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia

// Lazy-loaded Qt6 Multimedia Video & Audio player inside Spacebar Quick Look.
// Loaded only when previewing video/audio so Finder startup stays instant (<200ms).
Item {
    id: root

    property string mediaUrl: ""
    property string posterUrl: ""
    property bool isAudioOnly: false
    property string fileTitle: ""

    function formatMs(ms) {
        var secs = Math.max(0, Math.floor(ms / 1000))
        var m = Math.floor(secs / 60)
        var s = secs % 60
        return m + ":" + (s < 10 ? "0" + s : s)
    }

    onMediaUrlChanged: {
        if (mediaUrl.length > 0) {
            player.source = mediaUrl
            player.play()
        }
    }

    Component.onDestruction: player.stop()

    MediaPlayer {
        id: player
        audioOutput: AudioOutput { id: audioOut; volume: 0.9; muted: false }
        videoOutput: videoOut
        loops: MediaPlayer.Once
    }

    Rectangle {
        visible: !root.isAudioOnly
        anchors.fill: parent
        anchors.margins: 12
        anchors.bottomMargin: 60
        radius: 10
        color: "#0A0B0E"
        clip: true

        // Crisp thumbnail poster frame shown instantly until the first video frame renders
        Image {
            anchors.fill: parent
            anchors.margins: 8
            source: root.posterUrl
            fillMode: Image.PreserveAspectFit
            visible: player.position < 50 && root.posterUrl.length > 0
            smooth: true
        }

        VideoOutput {
            id: videoOut
            anchors.fill: parent
            fillMode: VideoOutput.PreserveAspectFit
        }
    }

    // Audio-only sleek visualization placeholder
    Column {
        visible: root.isAudioOnly
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -20
        spacing: 14

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 112; height: 112; radius: 24
            color: theme.pillGlass
            border.width: 1; border.color: theme.pillRim

            Image {
                anchors.centerIn: parent
                width: 48; height: 48
                sourceSize: Qt.size(96, 96)
                source: "qrc:/icons/sb-music-blue.svg"
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.fileTitle
            color: theme.textPrimary
            font.family: theme.uiFont
            font.pixelSize: 15
            font.weight: Font.Medium
        }
    }

    // Floating Liquid Glass playback bar
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 40, 440)
        height: 40
        radius: 20
        color: theme.isDark ? Qt.rgba(0.08, 0.09, 0.12, 0.84) : Qt.rgba(0.96, 0.97, 0.99, 0.90)
        border.width: 1
        border.color: theme.pillRim

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 12
            spacing: 10

            // Play / Pause
            Rectangle {
                Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 13
                color: ppMa.containsMouse ? theme.pillGlassHover : "transparent"

                Image {
                    anchors.centerIn: parent
                    width: 14; height: 14
                    sourceSize: Qt.size(32, 32)
                    source: "qrc:/icons/" + (player.playbackState === MediaPlayer.PlayingState ? "pause" : "play") + (theme.isDark ? "" : "-dark") + ".svg"
                }

                MouseArea {
                    id: ppMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (player.playbackState === MediaPlayer.PlayingState) player.pause()
                        else player.play()
                    }
                }
            }

            Text {
                text: root.formatMs(player.position)
                color: theme.textSecondary
                font.family: theme.uiFont
                font.pixelSize: 11
            }

            Slider {
                id: scrub
                Layout.fillWidth: true
                from: 0
                to: Math.max(1, player.duration)
                value: player.position
                onMoved: player.position = value

                background: Rectangle {
                    x: scrub.leftPadding
                    y: scrub.topPadding + scrub.availableHeight / 2 - height / 2
                    width: scrub.availableWidth
                    height: 4
                    radius: 2
                    color: theme.isDark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.16)

                    Rectangle {
                        width: scrub.visualPosition * parent.width
                        height: parent.height
                        radius: 2
                        color: theme.accent
                    }
                }

                handle: Rectangle {
                    x: scrub.leftPadding + scrub.visualPosition * (scrub.availableWidth - width)
                    y: scrub.topPadding + scrub.availableHeight / 2 - height / 2
                    width: 12; height: 12; radius: 6
                    color: "#FFFFFF"
                    border.width: 0.75; border.color: Qt.rgba(0, 0, 0, 0.28)
                }
            }

            Text {
                text: root.formatMs(player.duration)
                color: theme.textTertiary
                font.family: theme.uiFont
                font.pixelSize: 11
            }

            // Mute toggle
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: 12
                color: muteMa.containsMouse ? theme.pillGlassHover : "transparent"

                Image {
                    anchors.centerIn: parent
                    width: 14; height: 14
                    sourceSize: Qt.size(32, 32)
                    source: "qrc:/icons/" + (audioOut.muted ? "volume-off" : "volume-on") + (theme.isDark ? "" : "-dark") + ".svg"
                    opacity: 0.85
                }

                MouseArea {
                    id: muteMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: audioOut.muted = !audioOut.muted
                }
            }
        }
    }
}
