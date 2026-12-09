import QtQuick
import Quickshell.Widgets
import qs.common

// The cover, or a ♪ on the panel's grey when the track has none
ClippingRectangle {
    id: root

    property string source: ""

    // Smaller in a list row, 8 in the player
    property real corner: 8

    radius: root.corner
    color: Theme.fill("#1a1a1a")

    Image {
        anchors.fill: parent
        source: root.source
        sourceSize: Qt.size(Math.max(64, root.width * 2), Math.max(64, root.height * 2))
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true

        Text {
            anchors.centerIn: parent
            visible: parent.status !== Image.Ready
            text: "♪"
            font.pixelSize: Math.max(14, Math.min(root.width, root.height) * 0.3)
            color: Theme.adapt("#3a3a3a")
        }
    }
}
