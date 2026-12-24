import QtQuick
import qs.common

// A small slanted chip for the deck's chrome
Item {
    id: root

    property string text: ""
    property bool active: false
    property bool interactive: true
    property real skew: 0
    property int fontSize: 12
    property real minWidth: 0
    property real maxWidth: 100000

    signal clicked()

    readonly property bool hot: root.enabled && root.interactive && (area.containsMouse || root.activeFocus)
    readonly property real pad: 11

    implicitWidth: Math.max(root.minWidth, Math.min(root.maxWidth, label.implicitWidth + root.pad * 2 + root.skew))
    implicitHeight: 26
    opacity: root.enabled ? 1 : 0.4

    activeFocusOnTab: root.interactive && root.enabled
    Keys.onReturnPressed: if (root.interactive) root.clicked()
    Keys.onEnterPressed: if (root.interactive) root.clicked()
    Keys.onSpacePressed: if (root.interactive) root.clicked()

    SlantedShape {
        anchors.fill: parent
        skew: root.skew
        corner: 4
        fill: root.active ? Theme.adapt("#2c2c2c") : (root.hot ? Theme.adapt("#242424") : Theme.adapt("#151515"))
        outline: root.hot || (root.active && root.activeFocus) ? Theme.text : Theme.adapt("#363636")
        outlineWidth: 1
    }

    Text {
        id: label

        anchors.centerIn: parent
        width: Math.max(0, root.width - root.pad * 2 - root.skew)
        text: root.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        color: root.active || root.hot ? Theme.text : Theme.adapt("#b8b8b8")
        font.pixelSize: root.fontSize
        font.weight: Font.Medium
    }

    MouseArea {
        id: area

        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: root.interactive
        cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.interactive) root.clicked()
    }
}
