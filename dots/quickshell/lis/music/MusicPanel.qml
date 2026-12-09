pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common
import qs.music

// The library on the left, what it picked on the right, the player under both
PanelFrame {
    id: root

    property bool shown: false

    // "songs", "favourites", "queue", "playlists" or "downloads"
    property string page: "songs"
    // The open playlist's id, -1 for none
    property real playlist: -1
    property string query: ""
    // Downloads waiting for a link
    property bool linkMode: false

    readonly property var selectedPlaylist: MusicService.playlists.find(p => p.id === root.playlist) ?? null
    readonly property bool searching: root.query.trim() !== ""
    readonly property Item initialFocus: search

    readonly property var songs: {
        const query = root.query.trim().toLowerCase();
        let list;
        const order = MusicService.library.trackOrder ?? [];
        if (order.length > 0) {
            const byPath = new Map(MusicService.tracks.map(track => [track.path, track]));
            list = order.map(path => byPath.get(path)).filter(track => track !== undefined);
            const included = new Set(list.map(track => track.path));
            list = list.concat(MusicService.tracks.filter(track => !included.has(track.path)));
        } else {
            list = MusicService.tracks.slice().sort((a, b) =>
                (a.artist || "").localeCompare(b.artist || "") || (a.album || "").localeCompare(b.album || "")
                || (a.title || "").localeCompare(b.title || ""));
        }
        if (query === "")
            return list;
        return list.filter(t => ((t.title ?? "") + " " + (t.artist ?? "") + " " + (t.album ?? "")).toLowerCase().includes(query));
    }
    readonly property var favouriteTracks: {
        const paths = new Set(MusicService.favourites);
        return MusicService.tracks.filter(track => paths.has(track.path));
    }
    readonly property var queuePaths: MusicService.queue.map(item => item.path)
    readonly property bool queueMode: root.page === "queue"

    // The open page's tracks, to play from the top
    readonly property var viewTracks: {
        if (root.page === "songs")
            return root.songs;
        if (root.page === "favourites")
            return root.favouriteTracks;
        if (root.page === "queue")
            return MusicService.queue;
        if (root.page === "playlists" && root.selectedPlaylist)
            return root.selectedPlaylist.paths.map(path => MusicService.trackByPath(path)).filter(t => t !== null);
        return [];
    }

    title: "Music"
    subtitle: MusicService.scanning.running ? "Scanning…"
        : MusicService.tracks.length === 0 ? "No tracks yet"
        : MusicService.tracks.length + (MusicService.tracks.length === 1 ? " track" : " tracks")

    Component.onCompleted: MusicService.start()

    onShownChanged: {
        if (!root.shown) {
            root.linkMode = false;
            root.query = "";
        }
    }

    // Only "Add music" puts the cursor in the link box
    onPageChanged: if (root.page !== "downloads") root.linkMode = false

    function showPage(name: string): void {
        root.page = name;
        root.playlist = -1;
        root.query = "";
    }

    function playList(tracks: var, index: int): void {
        const paths = [];
        for (let i = 0; i < tracks.length; ++i)
            paths.push(tracks[i].path);
        if (paths.length > 0)
            MusicService.play(paths, index);
    }

    // Puts the track after the queue's, without interrupting anything
    function queueTrack(track: var): void {
        if (!track || root.queuePaths.includes(track.path))
            return;
        MusicService.enqueue([track]);
    }

    // The player's ⏮ on a queue keeps it; elsewhere it starts the list over
    function addFolder(): void {
        picker.running = true;
    }

    Process {
        id: picker

        command: ["python3", Quickshell.shellPath("scripts/pick-image.py"), "Add music from a folder", "folder"]

        stdout: StdioCollector {
            id: picked
        }

        onExited: code => {
            if (code === 0 && picked.text.trim() !== "")
                MusicService.addRoot(picked.text.trim());
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 24
        anchors.topMargin: 4
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 18

            // Sections
            ColumnLayout {
                Layout.minimumWidth: 148
                Layout.preferredWidth: 172
                Layout.maximumWidth: 172
                Layout.fillHeight: true
                spacing: 1

                NavRow { label: "Songs"; glyph: "♫"; active: root.page === "songs"; count: MusicService.tracks.length; onClicked: root.showPage("songs") }
                NavRow { label: "Favorites"; glyph: "★"; active: root.page === "favourites"; count: MusicService.favourites.length; onClicked: root.showPage("favourites") }
                NavRow { label: "Queue"; glyph: "≡"; active: root.page === "queue"; count: MusicService.queue.length; onClicked: root.showPage("queue") }
                NavRow { label: "Playlists"; glyph: "☰"; active: root.page === "playlists"; count: MusicService.playlists.length; onClicked: root.showPage("playlists") }
                NavRow { label: "Add Music"; glyph: "↓"; active: root.page === "downloads"; count: Object.keys(MusicService.jobs).length; onClicked: root.showPage("downloads") }

                Item { Layout.fillHeight: true }

                NavRow {
                    label: MusicService.scanning.running ? "Scanning…" : "Rescan"
                    glyph: "↻"
                    muted: true
                    onClicked: MusicService.scan()
                }
                NavRow {
                    label: "Add folder"
                    glyph: "+"
                    muted: true
                    onClicked: root.addFolder()
                }
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: Theme.fill("#262626")
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 12
                    visible: root.page === "songs" || root.page === "favourites"

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            text: root.page === "favourites" ? "Favorites" : (root.searching ? "Search" : "Songs")
                            color: Theme.adapt("#ffffff")
                            font.pixelSize: 20
                            font.weight: Font.DemiBold
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                const list = root.page === "favourites" ? root.favouriteTracks : root.songs;
                                return list.length + (list.length === 1 ? " track" : " tracks");
                            }
                            color: Theme.textDim
                            font.pixelSize: 12
                        }

                        PanelButton {
                            text: "Add music"
                            onClicked: {
                                root.showPage("downloads");
                                root.linkMode = true;
                            }
                        }

                        PanelButton {
                            text: "Play"
                            enabled: root.viewTracks.length > 0
                            onClicked: root.playList(root.viewTracks, 0)
                        }
                    }

                    TextBox {
                        id: search

                        Layout.fillWidth: true
                        text: root.query
                        placeholder: "Search title, artist or album"
                        onTextChanged: root.query = search.text
                        onAccepted: if (root.songs.length > 0) root.playList(root.songs, 0)
                        Keys.onDownPressed: KeyNav.stepView(list, -1, true)
                    }

                    SongList {
                        id: list

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        numbered: true
                        reorderable: root.page === "songs" && root.query.trim() === ""
                        deletable: true
                        tracks: root.page === "favourites" ? root.favouriteTracks : root.songs
                        emptyText: root.page === "favourites" ? "Nothing favorited yet. Mark a track to keep it here."
                            : MusicService.scanning.running ? "Scanning your folders…"
                            : MusicService.roots.length === 0 ? "Add a folder of music on the left"
                            : "No tracks here yet. Rescan, or download some in Downloads."
                        above: search
                        onPlayRequested: index => root.playList(root.page === "favourites" ? root.favouriteTracks : root.songs, index)
                        onQueueRequested: track => root.queueTrack(track)
                        onDeleteRequested: track => MusicService.deleteTrack(track.path)
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 12
                    visible: root.queueMode

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            text: "Queue"
                            color: Theme.adapt("#ffffff")
                            font.pixelSize: 20
                            font.weight: Font.DemiBold
                        }

                        Text {
                            Layout.fillWidth: true
                            text: MusicService.queue.length > 0
                                ? (MusicService.index + 1) + " of " + MusicService.queue.length : ""
                            color: Theme.textDim
                            font.pixelSize: 12
                        }
                    }

                    SongList {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        tracks: MusicService.queue
                        emptyText: "Nothing queued. Play a track to start."
                        onPlayRequested: index => MusicService.play(root.queuePaths, index)
                        onQueueRequested: track => root.queueTrack(track)
                    }
                }

                PlaylistView {
                    id: playlists

                    anchors.fill: parent
                    visible: root.page === "playlists"
                    selected: root.selectedPlaylist
                    playlists: MusicService.playlists

                    onOpenRequested: id => root.playlist = id
                    onPlayRequested: (paths, index) => MusicService.play(paths, index)
                    onQueueRequested: track => root.queueTrack(track)
                    onBackRequested: root.playlist = -1
                }

                DownloadsView {
                    id: downloads

                    anchors.fill: parent
                    visible: root.page === "downloads"
                    linkMode: root.linkMode

                    onAddRequested: (url, format) => MusicService.download(url, format)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.fill("#262626")
        }

        PlayerBar {
            id: player

            Layout.fillWidth: true
            Layout.preferredHeight: 96
            shown: root.shown
            onCoverClicked: root.showPage("songs")
        }
    }

}
