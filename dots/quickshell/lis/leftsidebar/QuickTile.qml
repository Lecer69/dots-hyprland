import QtQuick
import QtQuick.Layouts
import qs.common

// A panel shortcut in the left sidebar: an icon over its name
Item {
    id: root

    property string label: ""
    property string icon: ""

    signal clicked()

    implicitHeight: 62
    activeFocusOnTab: true
    Keys.onSpacePressed: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: hover.hovered || root.activeFocus ? Theme.hover : Theme.fill("#151515")
        border.width: 1
        border.color: hover.hovered || root.activeFocus ? Theme.border : "transparent"
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: parent.width - 8
        spacing: 5

        Icon {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 18
            Layout.preferredHeight: 18
            source: root.icon
            sourceSize: Qt.size(18, 18)
            opacity: hover.hovered || root.activeFocus ? 1 : 0.7
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.label
            color: hover.hovered || root.activeFocus ? Theme.adapt("#ffffff") : Theme.text
            font.pixelSize: 11
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }

    HoverHandler {
        id: hover
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
