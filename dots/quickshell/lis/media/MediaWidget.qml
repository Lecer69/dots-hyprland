import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import qs.settings.data
import qs.common
import qs.music

Item {
    id: root

    property var screen: null

    readonly property var rawActivePlayer: {
        const players = Mpris.players.values
        let playing = null
        let any = null
        for (let i = 0; i < players.length; i++) {
            const p = players[i]
            if (!p) continue
            if (p.trackTitle === "" && p.trackArtist === "") continue
            if (any === null) any = p
            if (p.isPlaying) { playing = p; break }
        }
        return playing ?? any
    }

    // Keep the bar useful even if Quickshell's MPRIS discovery has not caught
    // up with the local player yet.
    readonly property bool localMusicActive: MusicService.track !== null
        && MusicService.status !== "Stopped"
        && (MusicService.playing || root.activePlayer === null
            || String(root.activePlayer.dbusName ?? "").includes("lis_music_"))
    readonly property int idleTimeoutMs: 300000

    property var activePlayer: null
    property string idleKey: ""
    property real lastPosition: -1
    property real idleElapsedMs: 0

    function playerKey(p) {
        if (!p) return ""
        return (p.trackTitle || "") + "|" + (p.trackArtist || "") + "|" + (p.identity || "")
    }

    function syncPlayer() {
        const p = root.rawActivePlayer
        const key = playerKey(p)

        // Track or player changed
        if (key !== root.idleKey) {
            root.idleKey = key
            root.idleElapsedMs = 0
            root.lastPosition = p ? p.position : -1
            root.activePlayer = p
            return
        }

        if (!p) {
            root.activePlayer = null
            return
        }

        if (p.isPlaying) {
            root.idleElapsedMs = 0
        } else if (p.position === root.lastPosition) {
            root.idleElapsedMs += idleCheckTimer.interval
        } else {
            root.idleElapsedMs = 0
        }

        root.lastPosition = p.position

        root.activePlayer = (root.idleElapsedMs >= root.idleTimeoutMs) ? null : p
    }

    Timer {
        id: idleCheckTimer
        interval: 1000
        repeat: true
        running: true
        onTriggered: root.syncPlayer()
    }

    // Mpris has no playersChanged signal, so a timer polls
    Component.onCompleted: root.syncPlayer()

    readonly property bool hasMedia: activePlayer !== null || root.localMusicActive
    property bool panelOpen: false

    // Built on the first open
    property bool panelBuilt: false

    onPanelOpenChanged: if (panelOpen) panelBuilt = true
    onHasMediaChanged: if (!hasMedia) panelOpen = false

    visible: hasMedia
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    RowLayout {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7

        Item {
            id: spinner
            Layout.preferredWidth: 15
            Layout.preferredHeight: 15
            Layout.alignment: Qt.AlignVCenter

            property bool playing: root.localMusicActive ? MusicService.playing
                : root.activePlayer ? root.activePlayer.isPlaying : false

            opacity: playing ? 1.0 : 0.4
            Behavior on opacity { NumberAnimation { duration: 200 } }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: 2
                border.color: Theme.adapt("#3c3c3c")
            }

            Item {
                id: orbit
                anchors.fill: parent

                Rectangle {
                    width: 4
                    height: 4
                    radius: 2
                    color: SettingsData.s.general.accentColor
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: -0.5
                }

                Timer {
                    interval: 42
                    repeat: true
                    running: spinner.playing && root.visible
                    onTriggered: orbit.rotation = (orbit.rotation + 360 * interval / 1300) % 360
                }
            }
        }

        Text {
            Layout.maximumWidth: 220
            elide: Text.ElideRight
            text: {
                if (root.localMusicActive) {
                    const title = MusicService.track?.title || "Unknown Title";
                    const artist = MusicService.track?.artist || "";
                    return artist ? artist + " – " + title : title;
                }
                if (!root.activePlayer) return ""
                const t = root.activePlayer.trackTitle || "Unknown Title"
                const a = root.activePlayer.trackArtist
                return a ? (a + " – " + t) : t
            }
            font.pixelSize: 11
            font.weight: Font.Medium
            color: Theme.adapt("#cdd6f4")
            verticalAlignment: Text.AlignVCenter
        }
    }

    MouseArea {
        anchors.fill: row
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        z: 10
        onClicked: if (root.activePlayer) root.panelOpen = !root.panelOpen
    }

    Loader {
        active: root.screen !== null && root.panelBuilt
        sourceComponent: MediaWindow {
            player: root.activePlayer
            anchorItem: root
            screen: root.screen
            onCloseRequested: root.panelOpen = false
        }
        // After it exists, so its first open is a change too
        onLoaded: item.shown = Qt.binding(() => root.panelOpen)
    }
}
