pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.common
import qs.music

// A scrolling list of tracks; a row plays the list from itself
ListView {
    id: root

    property var tracks: []
    property bool numbered: false
    property string emptyText: "No tracks"
    // The row the list starts playing from
    property Item above: null
    property real playlistId: -1
    property bool reorderable: false
    property bool deletable: false
    property var dragOrder: null
    property string draggedPath: ""
    property real dragTop: 0
    property real dragGrab: 0

    signal playRequested(int index)
    signal queueRequested(var track)
    signal deleteRequested(var track)

    readonly property var shownTracks: {
        if (!root.dragOrder)
            return root.tracks;
        const byPath = new Map(root.tracks.map(track => [track.path, track]));
        const ordered = root.dragOrder.map(path => byPath.get(path)).filter(track => track !== undefined);
        const included = new Set(ordered.map(track => track.path));
        return ordered.concat(root.tracks.filter(track => !included.has(track.path)));
    }

    function startDrag(index: int, p: point): void {
        if (!root.reorderable)
            return;
        const item = root.itemAtIndex(index);
        if (!item)
            return;
        root.dragOrder = root.shownTracks.map(track => track.path);
        root.draggedPath = root.shownTracks[index]?.path ?? "";
        root.dragGrab = p.y - item.y;
        root.dragTop = item.y;
    }

    function moveDrag(p: point): void {
        if (root.draggedPath === "" || !root.dragOrder)
            return;
        root.dragTop = p.y - root.dragGrab;
        const self = root.dragOrder.indexOf(root.draggedPath);
        const center = root.dragTop + (root.itemAtIndex(self)?.height ?? 40) / 2;
        let target = 0;
        let slot = 0;
        for (let i = 0; i < root.dragOrder.length; ++i) {
            const height = root.itemAtIndex(i)?.height ?? 40;
            if (i !== self && slot + height / 2 < center)
                target++;
            slot += height + root.spacing;
        }
        if (target === self)
            return;
        target = Math.max(0, Math.min(root.dragOrder.length - 1, target));
        const next = root.dragOrder.slice();
        next.splice(self, 1);
        next.splice(target, 0, root.draggedPath);
        root.dragOrder = next;
    }

    function endDrag(): void {
        if (root.draggedPath === "" || !root.dragOrder)
            return;
        const order = root.dragOrder.slice();
        root.draggedPath = "";
        root.dragOrder = null;
        MusicService.applyTrackOrder(order);
    }

    clip: true
    spacing: 1
    boundsBehavior: Flickable.StopAtBounds

    model: root.reorderable ? orderedTracks : root.tracks

    ScriptModel {
        id: orderedTracks
        values: root.shownTracks
        objectProp: "path"
    }

    move: Transition {
        NumberAnimation { properties: "y"; duration: 150; easing.type: Easing.OutCubic }
    }

    delegate: Item {
        id: wrapper
        required property var modelData
        required property int index

        width: ListView.view.width
        height: row.height
        z: root.draggedPath === wrapper.modelData.path ? 10 : 0

        TrackRow {
            id: row
            width: parent.width
            y: root.draggedPath === wrapper.modelData.path ? root.dragTop - wrapper.y : 0
            track: wrapper.modelData
            index: wrapper.index
            numbered: root.numbered
            current: wrapper.modelData.path === (MusicService.track?.path ?? "")
            above: wrapper.index === 0 ? root.above : null
            removeFromPlaylist: root.playlistId >= 0
            deletable: root.deletable
            reorderEnabled: root.reorderable
            dragged: root.draggedPath === wrapper.modelData.path
            dragSpace: root.contentItem

            onActivated: root.playRequested(wrapper.index)
            onQueueRequested: track => root.queueRequested(track)
            onRemoveRequested: {
                if (root.playlistId >= 0)
                    MusicService.removeFromPlaylist(root.playlistId, wrapper.modelData.path);
            }
            onDeleteRequested: root.deleteRequested(wrapper.modelData)
            onDragStarted: (index, p) => {
                row.playlistChoicesOpen = false;
                root.startDrag(index, p);
            }
            onDragMoved: p => root.moveDrag(p)
            onDragEnded: root.endDrag()
        }
    }

    Text {
        anchors.centerIn: parent
        width: parent.width - 48
        visible: root.tracks.length === 0
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: root.emptyText
        color: Theme.textDim
        font.pixelSize: 12
    }
}
