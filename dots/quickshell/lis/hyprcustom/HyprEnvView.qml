import QtQuick
import QtQuick.Layouts
import qs.common

// hl.env: a name and a value per row
HyprListView {
    id: root

    kind: "env"
    noun: "variables"

    delegate: FocusScope {
        id: row

        required property int index
        required property int ref
        required property string name
        required property string value

        function focusFirst(): void {
            nameField.focusEnd()
        }

        Layout.fillWidth: true
        implicitHeight: 36
        onActiveFocusChanged: if (row.activeFocus) root.reveal(row)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            spacing: 6

            TextBox {
                id: nameField

                Layout.preferredWidth: 220
                text: row.name
                original: root.panel.original("env", row.ref, "name")
                placeholder: "NAME"
                listRow: "envName"
                onTextChanged: root.panel.setField("env", row.index, "name", text)
            }

            TextBox {
                Layout.fillWidth: true
                text: row.value
                original: root.panel.original("env", row.ref, "value")
                placeholder: "Value"
                listRow: "envValue"
                onTextChanged: root.panel.setField("env", row.index, "value", text)
            }

            ListButton {
                text: "Remove"
                above: root.above
                onClicked: root.panel.remove("env", row.index)
            }
        }
    }
}
