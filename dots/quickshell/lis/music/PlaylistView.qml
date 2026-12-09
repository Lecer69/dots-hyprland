pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.music

// Playlists: the list, then the open one; row icons manage track actions.
ColumnLayout {
    id: root

    property var playlists: []
    property var selected: null
    // The new playlist's name while it's typed
    property string draft: ""
    property bool naming: false

    signal openRequested(real id)
    signal playRequested(var paths, int index)
    signal backRequested()
    signal queueRequested(var track)

    spacing: 12

    readonly property var tracks: root.selected
        ? root.selected.paths.map(path => MusicService.trackByPath(path)).filter(t => t !== null) : []

    // --- the list of playlists

    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 8
        visible: root.selected === null

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
                text: "Playlists"
                color: Theme.adapt("#ffffff")
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }

            Text {
                Layout.fillWidth: true
                text: root.playlists.length + (root.playlists.length === 1 ? " playlist" : " playlists")
                color: Theme.textDim
                font.pixelSize: 12
            }

            PanelButton {
                text: "New playlist"
                onClicked: {
                    root.draft = "";
                    root.naming = true;
                    nameInput.forceActiveFocus();
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 32
            radius: 6
            color: Theme.hover
            visible: root.naming

            TextBox {
                id: nameInput

                anchors.fill: parent
                text: root.draft
                placeholder: "Playlist name"
                onTextChanged: root.draft = nameInput.text
                onAccepted: root.createPlaylist()
                Keys.onEscapePressed: root.naming = false
            }
        }

        ListView {
            id: list

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 1
            boundsBehavior: Flickable.StopAtBounds
            model: root.playlists

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index

                width: ListView.view.width
                height: 48
                radius: 7
                color: hover.hovered || row.activeFocus ? Theme.hover : "transparent"

                readonly property string listRow: "playlists"
                activeFocusOnTab: true
                Keys.onUpPressed: KeyNav.stepView(list, row.index, false)
                Keys.onDownPressed: KeyNav.stepView(list, row.index, true)
                Keys.onReturnPressed: root.openRequested(row.modelData.id)
                Keys.onEnterPressed: root.openRequested(row.modelData.id)
                Keys.onSpacePressed: root.openRequested(row.modelData.id)

                HoverHandler {
                    id: hover
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openRequested(row.modelData.id)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    Text {
                        text: "☰"
                        font.pixelSize: 13
                        color: Theme.textDim
                    }

                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.name.trim() || "Untitled playlist"
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        color: Theme.text
                        font.pixelSize: 13
                    }

                    Text {
                        text: row.modelData.paths.length + (row.modelData.paths.length === 1 ? " track" : " tracks")
                        color: Theme.textDim
                        font.pixelSize: 12
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 48
                visible: root.playlists.length === 0 && !root.naming
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: "No playlists yet. Create one to organize your music."
                color: Theme.textDim
                font.pixelSize: 12
            }
        }
    }

    // --- the open one

    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 12
        visible: root.selected !== null

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            PanelButton {
                text: "‹"
                implicitWidth: 32
                onClicked: root.backRequested()
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: root.selected?.name ?? ""
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    color: Theme.adapt("#ffffff")
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.fillWidth: true
                    text: root.tracks.length + (root.tracks.length === 1 ? " track" : " tracks")
                    color: Theme.textDim
                    font.pixelSize: 12
                }
            }

            PanelButton {
                text: "Play"
                enabled: root.tracks.length > 0
                onClicked: root.playRequested(root.selected.paths, 0)
            }

            PanelButton {
                text: "Rename"
                onClicked: {
                    root.draft = root.selected?.name ?? "";
                    root.naming = true;
                    renameInput.forceActiveFocus();
                }
            }

            PanelButton {
                text: "Delete"
                onClicked: {
                    if (root.selected)
                        MusicService.removePlaylist(root.selected.id);
                    root.backRequested();
                }
            }
        }

        TextBox {
            id: renameInput

            Layout.fillWidth: true
            visible: root.naming
            text: root.draft
            placeholder: "Playlist name"
            onTextChanged: root.draft = renameInput.text
            onAccepted: {
                if (root.selected)
                    MusicService.renamePlaylist(root.selected.id, root.draft.trim() || "Untitled playlist");
                root.naming = false;
            }
            Keys.onEscapePressed: root.naming = false
        }

        SongList {
            Layout.fillWidth: true
            Layout.fillHeight: true
            numbered: true
            tracks: root.tracks
            playlistId: root.selected?.id ?? -1
            emptyText: "This playlist is empty."
            onPlayRequested: index => root.playRequested(root.selected.paths, index)
            onQueueRequested: track => root.queueRequested(track)
        }
    }

    function createPlaylist(): void {
        const name = root.draft.trim();
        root.naming = false;
        if (name === "")
            return;
        const id = MusicService.addPlaylist(name);
        root.openRequested(id);
    }
}
