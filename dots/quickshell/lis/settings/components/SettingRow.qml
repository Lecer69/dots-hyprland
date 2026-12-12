import QtQuick
import QtQuick.Layouts
import qs.settings.data
import qs.settings.pages
import qs.settings
import qs.common

// Lit while its control has keyboard focus
FocusScope {
    id: root

    default property alias content: controlSlot.data
    property string label: ""
    property string description: ""
    // A small picture before the label, empty for none
    property string icon: ""
    // Shows a question mark where the picture would be when it's missing
    property bool iconFallback: false
    // False hides it and leaves it out of the search
    property bool available: true

    visible: available
    Layout.fillWidth: true
    implicitHeight: description !== "" ? 58 : 44

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: root.activeFocus ? Theme.hover : "transparent"
    }

    RowLayout {
        anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
        spacing: 16

        Item {
            visible: root.icon !== "" || root.iconFallback
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            Layout.alignment: Qt.AlignVCenter

            Image {
                anchors.fill: parent
                visible: root.icon !== ""
                source: root.icon
                sourceSize { width: 64; height: 64 }
                fillMode: Image.PreserveAspectFit
                smooth: true
                asynchronous: true
            }

            Text {
                anchors.centerIn: parent
                visible: root.icon === ""
                text: "?"
                color: Theme.textDim
                font.pixelSize: 16
            }
        }

        ColumnLayout {
            spacing: 2
            Layout.fillWidth: true
            Layout.minimumWidth: 0

            Text {
                text: root.label
                font.pixelSize: 13
                color: Theme.text
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Text {
                visible: root.description !== ""
                text: root.description
                font.pixelSize: 12
                color: Theme.textDim
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        Item {
            id: controlSlot
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
