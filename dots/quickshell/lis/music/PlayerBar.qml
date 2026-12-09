import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Widgets
import qs.common
import qs.media
import qs.music
import qs.settings.data

// The bottom bar: the cover-coloured now-playing card of the media widget, plain when nothing is loaded
ClippingRectangle {
    id: root

    // The panel is open; the backdrop only moves while it shows
    property bool shown: false

    // Held still while the pointer drags it, and following the track otherwise
    property real scrubPos: MusicService.position
    property bool scrubbing: false
    property bool seekPending: false
    property real pendingSeek: 0

    readonly property var track: MusicService.track
    readonly property bool hasTrack: root.track !== null
    readonly property real length: MusicService.duration > 0 ? MusicService.duration : (root.track?.duration ?? 0)
    readonly property bool seekable: root.hasTrack && MusicService.duration > 0

    // The bass, smoothed
    property real energy: spectrum.bass
    Behavior on energy { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }

    readonly property bool fancy: root.hasTrack
    readonly property color accent: root.fancy ? palette.accent : Theme.text

    radius: 12
    color: "transparent"
    border.width: 1
    border.color: root.fancy ? "#1affffff" : "transparent"

    signal coverClicked()

    ArtPalette {
        id: palette

        file: root.track?.art ?? ""
        active: root.shown && root.fancy
        fallback: SettingsData.s.general.accentColor
    }

    AudioSpectrum {
        id: spectrum

        running: root.shown && root.fancy && MusicService.playing
    }

    CoverBackdrop {
        anchors.fill: parent
        anchors.margins: root.border.width
        radius: Math.max(0, root.radius - root.border.width)
        active: root.shown && root.fancy
        artUrl: root.track?.art ?? ""
        playing: MusicService.playing
        energy: root.energy
        deep: palette.deep
        mid: palette.mid
        light: palette.light
    }

    Binding {
        target: root
        property: "scrubPos"
        value: MusicService.position
        when: !root.scrubbing && !root.seekPending
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 14

        Item {
            id: coverBox

            Layout.preferredWidth: 64
            Layout.preferredHeight: 64
            Layout.alignment: Qt.AlignVCenter
            scale: root.fancy ? 1 + 0.035 * root.energy : 1

            Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

            Rectangle {
                id: glow

                anchors.fill: parent
                anchors.margins: 4
                radius: 8
                color: root.fancy ? root.accent : "transparent"
                visible: false
                layer.enabled: root.fancy
            }

            MultiEffect {
                anchors.fill: glow
                source: glow
                autoPaddingEnabled: true
                blurEnabled: true
                blur: 1
                blurMax: 24
                visible: root.fancy
                opacity: 0.3 + 0.35 * root.energy
            }

            Cover {
                id: cover

                anchors.fill: parent
                source: root.track?.art ?? ""

                MouseArea {
                    anchors.fill: parent
                    cursorShape: root.hasTrack ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.coverClicked()
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.track?.title ?? "Nothing playing"
                elide: Text.ElideRight
                textFormat: Text.PlainText
                color: root.fancy ? "#ffffff" : root.hasTrack ? Theme.adapt("#ffffff") : Theme.textDim
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            Text {
                Layout.fillWidth: true
                text: {
                    if (!root.track)
                        return "Pick a track to start";
                    const artist = root.track.artist ?? "";
                    const album = root.track.album ?? "";
                    return artist + (artist !== "" && album !== "" ? " — " : "") + album;
                }
                elide: Text.ElideRight
                textFormat: Text.PlainText
                color: root.fancy ? Qt.lighter(root.accent, 1.25) : Theme.textDim
                font.pixelSize: 12
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                Layout.topMargin: 4

                Item {
                    id: barArea

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 12

                    Rectangle {
                        id: rail

                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: seekArea.containsMouse || root.scrubbing ? 5 : 3
                        radius: height / 2
                        color: root.fancy ? "#26ffffff" : Theme.fill("#2a2a2a")

                        Rectangle {
                            id: fill

                            readonly property color baseColor: root.fancy ? root.accent
                                : root.seekable ? Theme.text : Theme.adapt("#555555")

                            height: parent.height
                            radius: parent.radius
                            width: root.length > 0 ? parent.width * Math.min(1, Math.max(0, root.scrubPos / root.length)) : 0

                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: root.fancy ? Qt.darker(fill.baseColor, 1.25) : fill.baseColor }
                                GradientStop { position: 1.0; color: root.fancy ? Qt.lighter(fill.baseColor, 1.1) : fill.baseColor }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.right: parent.right
                                width: 10
                                height: 10
                                radius: 5
                                visible: root.seekable
                                color: root.fancy ? "#ffffff" : Theme.adapt("#ffffff")
                                border.width: root.fancy ? 2 : 0
                                border.color: root.fancy ? root.accent : "transparent"
                                scale: root.scrubbing ? 1.15 : 1
                            }
                        }
                    }

                    MouseArea {
                        id: seekArea

                        anchors.fill: parent
                        anchors.topMargin: -5
                        anchors.bottomMargin: -5
                        hoverEnabled: true
                        enabled: root.seekable
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                        function valueAt(x: real): real {
                            return Math.max(0, Math.min(root.length, (x / width) * root.length));
                        }

                        onPressed: mouse => {
                            root.seekPending = false;
                            seekTimeout.stop();
                            root.scrubbing = true;
                            root.scrubPos = valueAt(mouse.x);
                        }
                        onPositionChanged: mouse => {
                            if (root.scrubbing)
                                root.scrubPos = valueAt(mouse.x);
                        }
                        onReleased: {
                            if (!root.scrubbing)
                                return;
                            const target = root.scrubPos;
                            root.pendingSeek = target;
                            root.seekPending = true;
                            root.scrubbing = false;
                            root.scrubPos = target;
                            seekTimeout.restart();
                            MusicService.seek(target);
                        }
                        onCanceled: {
                            root.scrubbing = false;
                            root.seekPending = false;
                            seekTimeout.stop();
                            root.scrubPos = MusicService.position;
                        }
                    }
                }

                Text {
                    anchors.left: parent.left
                    anchors.top: barArea.bottom
                    text: MusicService.formatTime(root.scrubPos)
                    color: root.fancy ? "#b3ffffff" : Theme.textDim
                    font.pixelSize: 10
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    anchors.right: parent.right
                    anchors.top: barArea.bottom
                    text: root.length > 0 ? MusicService.formatTime(root.length) : ""
                    color: root.fancy ? "#80ffffff" : Theme.textDim
                    font.pixelSize: 10
                    font.features: ({ "tnum": 1 })
                }
            }
        }

        // Transport
        RowLayout {
            Layout.alignment: Qt.AlignVCenter
            spacing: 8

            MusicTransportButton {
                size: 30
                iconSize: 13
                icon: "shuffle"
                active: MusicService.shuffle
                activeColor: root.fancy ? "#1fffffff" : Theme.border
                activeIconColor: root.fancy ? root.accent : Theme.adapt("#ffffff")
                iconColor: root.fancy ? "#b3ffffff" : Theme.adapt("#bbbbbb")
                onClicked: MusicService.setShuffle(!MusicService.shuffle)
            }

            MusicTransportButton {
                size: 34
                iconSize: 14
                icon: "prev"
                enabled: MusicService.canPrevious
                iconColor: root.fancy ? "#e6ffffff" : Theme.adapt("#bbbbbb")
                onClicked: MusicService.previous()
            }

            MusicTransportButton {
                size: 44
                iconSize: 17
                accent: true
                icon: "play"
                iconAlt: "pause"
                useAlt: MusicService.playing
                enabled: root.hasTrack
                accentColor: root.accent
                accentIconColor: root.fancy ? "#0c0c0c" : Theme.panel
                onClicked: MusicService.toggle()
            }

            MusicTransportButton {
                size: 34
                iconSize: 14
                icon: "next"
                enabled: MusicService.canNext
                iconColor: root.fancy ? "#e6ffffff" : Theme.adapt("#bbbbbb")
                onClicked: MusicService.next()
            }

            MusicTransportButton {
                size: 30
                iconSize: 13
                icon: "repeat"
                iconAlt: "repeat-one"
                useAlt: MusicService.repeat === "one"
                active: MusicService.repeat !== "off"
                activeColor: root.fancy ? "#1fffffff" : Theme.border
                activeIconColor: root.fancy ? root.accent : Theme.adapt("#ffffff")
                iconColor: root.fancy ? "#b3ffffff" : Theme.adapt("#bbbbbb")
                onClicked: MusicService.setRepeat(MusicService.repeat === "off" ? "all"
                    : MusicService.repeat === "all" ? "one" : "off")
            }
        }

        // Volume
        RowLayout {
            Layout.alignment: Qt.AlignVCenter
            spacing: 8

            Icon {
                Layout.alignment: Qt.AlignVCenter
                width: 14
                height: 14
                source: MusicService.volume === 0 ? "../icons/speaker-empty.svg"
                    : MusicService.volume < 45 ? "../icons/speaker-low.svg" : "../icons/speaker-high.svg"
                sourceSize: Qt.size(28, 28)
                fillMode: Image.PreserveAspectFit
                smooth: true
                opacity: 0.8
                tint: !root.fancy
            }

            Item {
                Layout.preferredWidth: 96
                Layout.preferredHeight: 20

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 3
                    radius: 1.5
                    color: root.fancy ? "#26ffffff" : Theme.fill("#2a2a2a")

                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, MusicService.volume / 100))
                        height: parent.height
                        radius: parent.radius
                        color: root.fancy ? Qt.darker(root.accent, 1.15) : Theme.adapt("#bbbbbb")
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, parent.width * Math.max(0, Math.min(1, MusicService.volume / 100)) - width / 2))
                    width: volumeArea.containsMouse || volumeArea.pressed ? 12 : 10
                    height: width
                    radius: width / 2
                    color: root.fancy ? "#ffffff" : Theme.adapt("#ffffff")
                }

                MouseArea {
                    id: volumeArea

                    anchors.fill: parent
                    anchors.topMargin: -6
                    anchors.bottomMargin: -6
                    cursorShape: Qt.PointingHandCursor

                    function valueAt(x: real): int {
                        return Math.round(Math.max(0, Math.min(1, x / width)) * 100);
                    }

                    onPressed: mouse => MusicService.setVolume(valueAt(mouse.x))
                    onPositionChanged: mouse => {
                        if (pressed)
                            MusicService.setVolume(valueAt(mouse.x));
                    }
                    onWheel: wheel => {
                        if (wheel.angleDelta.y !== 0)
                            MusicService.setVolume(MusicService.volume + (wheel.angleDelta.y > 0 ? 5 : -5));
                    }
                }
            }
        }
    }

    Timer {
        id: seekTimeout
        interval: 5000
        onTriggered: root.seekPending = false
    }

    Connections {
        target: MusicService

        function onPositionChanged() {
            if (root.seekPending && Math.abs(MusicService.position - root.pendingSeek) < 1.5) {
                root.seekPending = false;
                seekTimeout.stop();
            }
        }

        function onTrackChanged() {
            root.scrubbing = false;
            root.seekPending = false;
            seekTimeout.stop();
        }
    }
}
