import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.common
import qs.music

// A track in a list with direct playback, queue, favorite and playlist actions.
Rectangle {
    id: root

    // Assigned by the list; plain, so a delegate doesn't shadow them
    property var track: null
    property int index: 0
    property bool numbered: false
    property bool current: false
    property Item above: null
    property bool removeFromPlaylist: false
    property bool playlistChoicesOpen: false
    property bool deletable: false
    property bool deleteConfirmOpen: false
    property bool reorderEnabled: false
    property bool dragged: false
    property Item dragSpace: null
    // Its shortcut: the list plays from this row
    signal activated()
    signal queueRequested(var track)
    signal removeRequested()
    signal deleteRequested()
    signal dragStarted(int index, point p)
    signal dragMoved(point p)
    signal dragEnded()

    readonly property bool favourite: MusicService.isFavourite(root.track.path)

    height: root.playlistChoicesOpen || root.deleteConfirmOpen ? 76 : 40
    radius: 7
    color: root.dragged ? Theme.border : root.current ? Theme.fill("#1c1c1c")
        : hover.hovered || root.activeFocus ? Theme.hover : "transparent"

    readonly property string listRow: "tracks"
    activeFocusOnTab: true
    Keys.onUpPressed: {
        if (!KeyNav.step(root, false) && root.above)
            root.above.forceActiveFocus();
    }
    Keys.onDownPressed: KeyNav.step(root, true)
    Keys.onReturnPressed: root.activated()
    Keys.onEnterPressed: root.activated()
    Keys.onSpacePressed: root.activated()
    Keys.onDeletePressed: {
        if (root.deletable) {
            root.playlistChoicesOpen = false;
            root.deleteConfirmOpen = true;
        }
    }
    HoverHandler {
        id: hover
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 40
        anchors.leftMargin: 10
        anchors.rightMargin: 6
        spacing: 8

        Item {
            Layout.preferredWidth: root.reorderEnabled ? 18 : 0
            Layout.preferredHeight: 28
            visible: root.reorderEnabled

            Column {
                anchors.centerIn: parent
                spacing: 3

                Repeater {
                    model: 3
                    Row {
                        spacing: 3
                        Rectangle { width: 3; height: 3; radius: 1.5; color: Theme.adapt("#777777") }
                        Rectangle { width: 3; height: 3; radius: 1.5; color: Theme.adapt("#777777") }
                    }
                }
            }

            MouseArea {
                id: reorderArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.SizeVerCursor
                preventStealing: true
                onPressed: mouse => root.dragStarted(root.index,
                    mapToItem(root.dragSpace, mouse.x, mouse.y))
                onPositionChanged: mouse => {
                    if (pressed)
                        root.dragMoved(mapToItem(root.dragSpace, mouse.x, mouse.y));
                }
                onReleased: root.dragEnded()
                onCanceled: root.dragEnded()
            }
            ToolTip.visible: reorderArea.containsMouse
            ToolTip.text: "Hold and drag to reorder"
        }

        Cover {
            Layout.preferredWidth: 26
            Layout.preferredHeight: 26
            corner: 4
            source: root.track.art || ""
        }

        Text {
            visible: root.numbered
            Layout.preferredWidth: 22
            horizontalAlignment: Text.AlignRight
            text: root.current ? "♪" : String(root.index + 1)
            color: root.current ? Theme.text : Theme.textDim
            font.pixelSize: 12
            font.features: ({ "tnum": 1 })
        }

        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.track.title || "Unknown title"
            elide: Text.ElideRight
            textFormat: Text.PlainText
            color: root.current ? Theme.adapt("#ffffff") : Theme.text
            font.pixelSize: 13
            font.weight: root.current ? Font.Medium : Font.Normal
        }

        Text {
            Layout.preferredWidth: 180
            visible: root.width > 600
            text: root.track.artist ?? ""
            elide: Text.ElideRight
            textFormat: Text.PlainText
            color: Theme.textDim
            font.pixelSize: 12
        }

        Text {
            Layout.preferredWidth: 150
            visible: root.width > 820
            text: root.track.album ?? ""
            elide: Text.ElideRight
            textFormat: Text.PlainText
            color: Theme.textDim
            font.pixelSize: 12
        }

        Item {
            Layout.preferredWidth: 26
            Layout.preferredHeight: 22

            Rectangle {
                anchors.centerIn: parent
                width: 11
                height: 11
                radius: width / 2
                color: root.favourite ? Theme.text : "transparent"
                border.color: root.favourite ? Theme.text
                    : starArea.containsMouse ? Theme.adapt("#999999") : Theme.fill("#4a4a4a")
                border.width: 1.5
            }

            MouseArea {
                id: starArea

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: MusicService.toggleFavourite(root.track.path)
            }
        }

        Item {
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            Text {
                anchors.centerIn: parent
                text: "↦"
                font.pixelSize: 18
                color: queueArea.containsMouse ? Theme.text : Theme.adapt("#777777")
            }
            MouseArea {
                id: queueArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.queueRequested(root.track)
            }
            ToolTip.visible: queueArea.containsMouse
            ToolTip.text: "Add to queue"
        }

        Item {
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            Text {
                anchors.centerIn: parent
                text: "+"
                font.pixelSize: 18
                color: playlistArea.containsMouse || root.playlistChoicesOpen
                    ? Theme.text : Theme.adapt("#777777")
            }
            MouseArea {
                id: playlistArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.deleteConfirmOpen = false;
                    root.playlistChoicesOpen = !root.playlistChoicesOpen;
                }
            }
            ToolTip.visible: playlistArea.containsMouse
            ToolTip.text: "Add to playlist"
        }

        Item {
            visible: root.removeFromPlaylist
            Layout.preferredWidth: visible ? 24 : 0
            Layout.preferredHeight: 24
            Text {
                anchors.centerIn: parent
                text: "×"
                font.pixelSize: 17
                color: removeArea.containsMouse ? Theme.adapt("#e08a8a") : Theme.adapt("#777777")
            }
            MouseArea {
                id: removeArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.removeRequested()
            }
            ToolTip.visible: removeArea.containsMouse
            ToolTip.text: "Remove from playlist"
        }

        Item {
            visible: root.deletable
            Layout.preferredWidth: visible ? 24 : 0
            Layout.preferredHeight: 24
            Icon {
                anchors.centerIn: parent
                width: 14
                height: 14
                source: "../icons/trash.svg"
                sourceSize: Qt.size(28, 28)
                opacity: trashArea.containsMouse || root.deleteConfirmOpen ? 0.95 : 0.5
            }
            MouseArea {
                id: trashArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.playlistChoicesOpen = false;
                    root.deleteConfirmOpen = !root.deleteConfirmOpen;
                }
            }
            ToolTip.visible: trashArea.containsMouse
            ToolTip.text: "Delete from library"
        }

        Text {
            Layout.preferredWidth: 44
            horizontalAlignment: Text.AlignRight
            text: MusicService.formatTime(root.track.duration)
            color: Theme.textDim
            font.pixelSize: 11
            font.features: ({ "tnum": 1 })
        }

    }

    ListView {
        id: playlistChoices
        x: 10
        y: 43
        width: Math.max(0, root.width - 20)
        height: 27
        visible: root.playlistChoicesOpen
        orientation: ListView.Horizontal
        spacing: 5
        clip: true
        model: MusicService.playlists
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            required property var modelData
            width: Math.min(180, Math.max(52, choiceLabel.implicitWidth + 18))
            height: 25
            radius: 6
            color: choiceArea.containsMouse ? Theme.hover : Theme.fill("#292929")

            Text {
                id: choiceLabel
                anchors.fill: parent
                anchors.leftMargin: 9
                anchors.rightMargin: 9
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                text: parent.modelData.name.trim() || "Untitled playlist"
                color: Theme.text
                font.pixelSize: 11
                elide: Text.ElideRight
            }

            MouseArea {
                id: choiceArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    MusicService.addToPlaylist(parent.modelData.id, root.track.path);
                    root.playlistChoicesOpen = false;
                }
            }
        }

    }

    Text {
        x: 10
        y: 43
        width: Math.max(0, root.width - 20)
        height: 27
        visible: root.playlistChoicesOpen && MusicService.playlists.length === 0
        verticalAlignment: Text.AlignVCenter
        text: "Create a playlist first"
        color: Theme.textDim
        font.pixelSize: 11
    }

    RowLayout {
        x: 10
        y: 43
        width: Math.max(0, root.width - 20)
        height: 27
        spacing: 8
        visible: root.deleteConfirmOpen

        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            verticalAlignment: Text.AlignVCenter
            text: "Move \"" + (root.track.title || "this track") + "\" to the trash?"
            elide: Text.ElideRight
            color: Theme.textDim
            font.pixelSize: 11
        }

        Rectangle {
            Layout.preferredWidth: confirmLabel.implicitWidth + 18
            Layout.preferredHeight: 25
            radius: 6
            color: confirmArea.containsMouse ? Theme.fill("#4a2323") : Theme.fill("#2a1a1a")

            Text {
                id: confirmLabel
                anchors.centerIn: parent
                text: "Delete"
                color: Theme.adapt("#e08a8a")
                font.pixelSize: 11
            }

            MouseArea {
                id: confirmArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.deleteConfirmOpen = false;
                    root.deleteRequested();
                }
            }
        }

        Rectangle {
            Layout.preferredWidth: keepLabel.implicitWidth + 18
            Layout.preferredHeight: 25
            radius: 6
            color: keepArea.containsMouse ? Theme.hover : Theme.fill("#292929")

            Text {
                id: keepLabel
                anchors.centerIn: parent
                text: "Keep"
                color: Theme.text
                font.pixelSize: 11
            }

            MouseArea {
                id: keepArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.deleteConfirmOpen = false
            }
        }
    }
}
