import QtQuick
import qs.common

// Small text action with a hover and keyboard focus look
Text {
    id: root

    property bool danger: false

    signal activated()

    readonly property bool hot: area.containsMouse || root.activeFocus

    opacity: root.enabled ? 1 : 0.4
    activeFocusOnTab: root.enabled
    color: root.danger
        ? (root.hot ? Theme.adapt("#e06c6c") : Theme.adapt("#b05050"))
        : (root.hot ? Theme.adapt("#dddddd") : Theme.adapt("#888888"))
    font.pixelSize: 12

    Keys.onReturnPressed: root.activated()
    Keys.onEnterPressed: root.activated()
    Keys.onSpacePressed: root.activated()

    MouseArea {
        id: area

        anchors.fill: parent
        anchors.margins: -5
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        enabled: root.enabled
        onClicked: root.activated()
    }
}
