import QtQuick
import QtQuick.Layouts
import qs.common
import qs.music

// The right half: a heading, a few buttons and the tracks
Item {
    id: root

    property string title: "Songs"
    property string subtitle: ""
    property var tracks: []
    property bool numbered: false
    property string emptyText: "No tracks"
    // The row Up goes to from the first one
    property Item above: null
    property real playlistId: -1
    // { label, run }, shown beside the title
    property var actions: []

    signal playRequested(int index)
    signal queueRequested(var track)

    readonly property alias view: list

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: 12
            spacing: 14

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: root.title
                    elide: Text.ElideRight
                    color: Theme.adapt("#ffffff")
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.subtitle
                    elide: Text.ElideRight
                    color: Theme.textDim
                    font.pixelSize: 12
                }
            }

            Row {
                spacing: 6

                Repeater {
                    model: root.actions

                    delegate: PanelButton {
                        required property var modelData

                        text: modelData.label
                        onClicked: modelData.run()
                    }
                }
            }
        }

        SongList {
            id: list

            Layout.fillWidth: true
            Layout.fillHeight: true
            tracks: root.tracks
            numbered: root.numbered
            emptyText: root.emptyText
            above: root.above
            playlistId: root.playlistId
            onPlayRequested: index => root.playRequested(index)
            onQueueRequested: track => root.queueRequested(track)
        }
    }
}
