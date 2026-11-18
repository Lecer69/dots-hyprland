import QtQuick
import qs.common

// A sidebar search result
Rectangle {
    id: result

    required property var modelData
    required property int index
    property bool highlighted: false

    signal hovered
    signal clicked

    width: ListView.view.width
    height: 36
    radius: 8
    color: resultArea.pressed ? Theme.border : result.highlighted ? Theme.hover : "transparent"

    Icon {
        id: resultIcon

        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        width: 16
        height: 16
        source: result.modelData.icon
        sourceSize: Qt.size(16, 16)
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: result.highlighted ? 1 : 0.6
    }

    Text {
        anchors.left: resultIcon.right
        anchors.right: resultPlace.left
        anchors.leftMargin: 12
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: result.modelData.label
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.pixelSize: 13
        color: result.highlighted ? Theme.adapt("#ffffff") : Theme.text
    }

    Text {
        id: resultPlace

        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, 80)
        text: result.modelData.place
        elide: Text.ElideRight
        font.pixelSize: 12
        color: Theme.textDim
    }

    MouseArea {
        id: resultArea

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: result.hovered()
        onClicked: result.clicked()
    }
}
