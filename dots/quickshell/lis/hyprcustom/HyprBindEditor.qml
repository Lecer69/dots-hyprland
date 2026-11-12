import QtQuick
import QtQuick.Layouts
import qs.common
import qs.settings.components

// A keybind's keys, what it does and its options
ColumnLayout {
    id: root

    required property var panel
    required property int index
    required property int ref
    required property string keys
    required property string type
    required property string action
    required property string description
    required property bool locked
    required property bool repeating

    readonly property var types: ({ "cmd": "Command", "lua": "Lua", "unbind": "Unbind" })

    function focusFirst(): void {
        keysField.focusEnd()
    }

    function set(field: string, value: var): void {
        root.panel.setField("keybinds", root.index, field, value)
    }

    function original(field: string): var {
        return root.panel.original("keybinds", root.ref, field)
    }

    spacing: 6

    Text {
        text: "Keys"
        font.pixelSize: 12
        color: Theme.textDim
    }

    TextBox {
        id: keysField

        Layout.fillWidth: true
        text: root.keys
        original: root.original("keys")
        placeholder: "SUPER + SHIFT + K"
        onTextChanged: root.set("keys", text)
    }

    Text {
        text: "Action"
        font.pixelSize: 12
        color: Theme.textDim
        Layout.topMargin: 6
    }

    ChipSelector {
        Layout.fillWidth: true
        options: ["Command", "Lua", "Unbind"]
        value: root.types[root.type]
        onSelected: label => root.set("type", Object.keys(root.types).find(type => root.types[type] === label))
    }

    TextBox {
        visible: root.type !== "unbind"
        Layout.fillWidth: true
        text: root.action
        original: root.original("action")
        placeholder: root.type === "cmd" ? "kitty -e btop" : "hl.dsp.global(\"quickshell:todo\")"
        onTextChanged: root.set("action", text)
    }

    Text {
        visible: root.type !== "unbind"
        text: "Description"
        font.pixelSize: 12
        color: Theme.textDim
        Layout.topMargin: 6
    }

    TextBox {
        visible: root.type !== "unbind"
        Layout.fillWidth: true
        text: root.description
        original: root.original("description")
        placeholder: "Category: what it does"
        onTextChanged: root.set("description", text)
    }

    CheckRow {
        visible: root.type !== "unbind"
        Layout.topMargin: 4
        Layout.leftMargin: -16
        label: "Works on the lock screen"
        checked: root.locked
        onToggled: value => root.set("locked", value)
    }

    CheckRow {
        visible: root.type !== "unbind"
        Layout.leftMargin: -16
        label: "Repeats while held"
        checked: root.repeating
        onToggled: value => root.set("repeating", value)
    }
}
