import QtQuick
import qs.common

Row {
    id: root

    property real iconSize: 18
    property real textSize: 13
    property real badgeSpacing: 4
    property string countText: ""

    width: implicitWidth
    height: implicitHeight
    spacing: badgeSpacing

    Icon {
        width: root.iconSize
        height: root.iconSize
        source: "../icons/notification.svg"
        sourceSize: Qt.size(64, 64)
        fillMode: Image.PreserveAspectFit
        tint: false
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: root.countText
        color: "#ffffff"
        font.pixelSize: root.textSize
        font.weight: Font.DemiBold
    }
}
