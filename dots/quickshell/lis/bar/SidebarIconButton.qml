import QtQuick
import qs.common

Item {
    id: root

    property string icon: ""
    property real iconOpacity: 1

    signal clicked()

    implicitWidth: 24
    implicitHeight: 24
    activeFocusOnTab: true
    Keys.onSpacePressed: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()

    Rectangle {
        anchors.fill: parent
        anchors.margins: -2
        radius: 6
        color: hover.hovered || root.activeFocus ? Theme.hover : "transparent"
    }

    Icon {
        anchors.centerIn: parent
        width: 15
        height: 15
        source: root.icon
        sourceSize: Qt.size(15, 15)
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: root.iconOpacity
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
