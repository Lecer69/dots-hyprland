import QtQuick
import QtQuick.Layouts
import qs.common

// A row in the music sidebar; muted ones are the smaller actions under it
Rectangle {
    id: root

    property string label: ""
    // A character, as the shell's icons are the bar's
    property string glyph: ""
    property bool active: false
    property bool muted: false
    // Shown at the right, left out at 0
    property int count: 0

    signal clicked()

    Layout.fillWidth: true
    implicitWidth: 172
    implicitHeight: 36
    radius: 6
    color: root.active ? (root.activeFocus ? Theme.fill("#2a2a2a") : Theme.border)
         : hover.hovered || root.activeFocus ? Theme.hover
         : "transparent"

    activeFocusOnTab: true
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    HoverHandler {
        id: hover

        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: root.clicked()
    }

    Row {
        anchors {
            left: parent.left
            leftMargin: 10
            right: parent.right
            rightMargin: 10
            verticalCenter: parent.verticalCenter
        }

        spacing: 8

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            horizontalAlignment: Text.AlignHCenter
            text: root.glyph
            font.pixelSize: root.muted ? 12 : 13
            color: root.active ? Theme.text : Theme.textDim
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            font.pixelSize: 13
            color: root.active ? Theme.adapt("#ffffff")
                 : root.muted ? Theme.textDim : Theme.text
        }
    }

    Text {
        anchors {
            right: parent.right
            rightMargin: 10
            verticalCenter: parent.verticalCenter
        }
        visible: root.count > 0
        text: root.count
        font.pixelSize: 11
        color: Theme.textDim
        font.features: ({ "tnum": 1 })
    }
}
