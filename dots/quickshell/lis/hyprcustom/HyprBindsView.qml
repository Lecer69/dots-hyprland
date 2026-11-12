import QtQuick
import QtQuick.Layouts
import qs.common
import qs.settings.components

// hl.bind and hl.unbind: a row each, Edit opens its fields under it
HyprListView {
    id: root

    // The row whose editor is open, -1 for none
    property int editing: -1

    function remove(index: int): void {
        if (root.editing === index)
            root.editing = -1
        else if (root.editing > index)
            root.editing--
        root.panel.remove("keybinds", index)
    }

    kind: "keybinds"
    noun: "keybinds"

    delegate: FocusScope {
        id: row

        required property int index
        required property int ref
        required property string keys
        required property string type
        required property string action
        required property string description
        required property bool locked
        required property bool repeating

        function focusFirst(): void {
            root.editing = row.index
            editor.item?.focusFirst()
        }

        Layout.fillWidth: true
        implicitHeight: column.implicitHeight
        onActiveFocusChanged: if (row.activeFocus) root.reveal(row)

        ColumnLayout {
            id: column

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 0

            SettingRow {
                label: row.keys !== "" ? row.keys : "New keybind"
                description: row.type === "unbind" ? "Unbinds these keys"
                    : row.description !== "" ? row.description : row.action

                Row {
                    spacing: 6

                    ListButton {
                        id: editButton

                        text: "Edit"
                        above: root.above
                        KeyNavigation.right: removeButton
                        onClicked: root.editing = root.editing === row.index ? -1 : row.index
                    }

                    ListButton {
                        id: removeButton

                        text: "Remove"
                        above: root.above
                        KeyNavigation.left: editButton
                        onClicked: root.remove(row.index)
                    }
                }
            }

            Loader {
                id: editor

                active: root.editing === row.index
                visible: active
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.topMargin: 4
                Layout.bottomMargin: 14
                onLoaded: root.reveal(row)

                sourceComponent: HyprBindEditor {
                    panel: root.panel
                    index: row.index
                    ref: row.ref
                    keys: row.keys
                    type: row.type
                    action: row.action
                    description: row.description
                    locked: row.locked
                    repeating: row.repeating
                }
            }
        }
    }
}
