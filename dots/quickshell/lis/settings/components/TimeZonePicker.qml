pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common

// Searches IANA zone names from timedatectl
ColumnLayout {
    id: root

    property var zones: []
    readonly property var results: {
        const words = input.text.trim().toLowerCase().split(/\s+/).filter(w => w !== "");
        return root.zones.filter(z => words.every(w => z.toLowerCase().includes(w))).slice(0, 60);
    }

    signal picked(string zone)
    signal closed()

    function open(): void {
        input.text = "";
        view.contentY = 0;
        // The page scrolls to the focused control, which needs its laid out position
        Qt.callLater(() => input.forceActiveFocus());
    }

    spacing: 6

    Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        implicitHeight: 36
        radius: 8
        color: Theme.hover

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text
            selectionColor: Theme.fill("#333333")
            selectedTextColor: Theme.adapt("#ffffff")
            font.pixelSize: 13
            clip: true
            selectByMouse: true
            activeFocusOnTab: true

            // Escape would close the whole panel
            Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
            Keys.onEscapePressed: root.closed()
            Keys.onDownPressed: KeyNav.stepView(view, -1, true)
            Keys.onReturnPressed: {
                if (root.results.length > 0)
                    root.picked(root.results[0]);
            }
            Keys.onEnterPressed: {
                if (root.results.length > 0)
                    root.picked(root.results[0]);
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text.length === 0
                text: "Search time zones…"
                color: Theme.textDim
                font.pixelSize: 13
            }
        }
    }

    ListView {
        id: view

        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        Layout.preferredHeight: 192
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.results

        delegate: Rectangle {
            id: row

            required property string modelData
            required property int index

            width: ListView.view.width
            height: 32
            radius: 6
            color: rowArea.containsMouse || row.activeFocus ? Theme.hover : "transparent"

            Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
            Keys.onEscapePressed: root.closed()
            Keys.onUpPressed: {
                if (!KeyNav.stepView(view, row.index, false))
                    input.forceActiveFocus();
            }
            Keys.onDownPressed: KeyNav.stepView(view, row.index, true)
            Keys.onSpacePressed: root.picked(row.modelData)
            Keys.onReturnPressed: root.picked(row.modelData)
            Keys.onEnterPressed: root.picked(row.modelData)

            Text {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 24
                text: row.modelData
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.text
                font.pixelSize: 13
            }

            MouseArea {
                id: rowArea

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.picked(row.modelData)
            }
        }
    }
}
