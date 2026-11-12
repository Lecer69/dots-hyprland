import QtQuick
import QtQuick.Layouts
import qs.common

// The commands of hl.on("hyprland.start"), which only run when Hyprland starts; Run starts one now
HyprListView {
    id: root

    kind: "execs"
    noun: "commands"

    delegate: FocusScope {
        id: row

        required property int index
        required property int ref
        required property string command

        function focusFirst(): void {
            commandField.focusEnd()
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
                id: commandField

                Layout.fillWidth: true
                text: row.command
                original: root.panel.original("execs", row.ref, "command")
                placeholder: "Command to run when Hyprland starts"
                listRow: "execCommand"
                onTextChanged: root.panel.setField("execs", row.index, "command", text)
            }

            ListButton {
                text: "Run"
                above: root.above
                enabled: row.command.trim() !== ""
                onClicked: root.panel.run(row.command)
            }

            ListButton {
                text: "Remove"
                above: root.above
                onClicked: root.panel.remove("execs", row.index)
            }
        }
    }
}
