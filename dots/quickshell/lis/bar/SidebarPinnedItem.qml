import QtQuick
import QtQuick.Layouts
import qs.common

Item {
    id: root

    required property var modelData
    property bool highlighted: false

    signal hovered()
    signal unhovered()
    signal clicked()

    Layout.fillWidth: true
    Layout.preferredWidth: 0
    Layout.preferredHeight: 40
    implicitHeight: 40

    Icon {
        anchors.centerIn: parent
        width: 16
        height: 16
        source: root.modelData.icon
        sourceSize: Qt.size(16, 16)
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: area.containsMouse || root.highlighted ? 1 : 0.7
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: root.hovered()
        onExited: root.unhovered()
        onClicked: root.clicked()
    }
}
