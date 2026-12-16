import QtQuick
import QtQuick.Layouts
import qs.settings.data
import qs.settings.pages
import qs.settings
import qs.common

Flow {
    id: root

    property var options: []
    // option -> shown text, for options whose value is an id
    property var labels: ({})
    property string value: ""

    signal selected(string val)

    spacing: 4

    function shift(direction: int): void {
        const next = root.options[root.options.indexOf(root.value) + direction]
        if (next === undefined) return
        root.value = next
        root.selected(next)
    }

    activeFocusOnTab: true
    Keys.onLeftPressed: root.shift(-1)
    Keys.onRightPressed: root.shift(1)

    Repeater {
        model: root.options
        delegate: Rectangle {
            required property string modelData
            property bool active: root.value === modelData

            height: 28
            width: label.implicitWidth + 20
            radius: 6
            color: active ? (root.activeFocus ? Theme.fill("#333333") : Theme.fill("#262626")) : "transparent"

            Text {
                id: label
                anchors.centerIn: parent
                text: root.labels[modelData] ?? modelData
                font.pixelSize: 12
                color: active ? Theme.adapt("#ffffff")
                     : area.containsMouse ? Theme.adapt("#cccccc")
                     : Theme.adapt("#808080")
            }

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.value = modelData
                    root.selected(modelData)
                }
            }
        }
    }
}
