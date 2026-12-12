import QtQuick
import QtQuick.Layouts
import qs.common
import qs.settings.components

// A game's executables, launch options and compatibility tool, for Steam to read when it next starts
ColumnLayout {
    id: root

    property string gameName: ""
    property string launch: ""
    property string tool: ""
    // { name, label }
    property var tools: []
    property bool steamRunning: false
    property bool steam: false
    property bool direct: false
    property bool hasPrefix: false
    // Non-Steam only
    property bool terminal: false
    // [{ path, exists }], non-Steam only
    property var exes: []
    property string activeExe: ""

    // A tool that's gone stays selected, under its own name
    readonly property var choices: root.tools.some(t => t.name === root.tool)
        ? root.tools : root.tools.concat([{ name: root.tool, label: root.tool }])

    property string active: ""
    property int _browsing: -1

    signal nameEdited(string name)
    signal launchEdited(string options)
    signal toolChosen(string name)
    signal directToggled(bool on)
    signal terminalToggled(bool on)
    signal exesEdited(var paths, string active)
    signal browseRequested
    signal deletePrefixRequested
    signal removeRequested

    Component.onCompleted: {
        for (const exe of (root.exes ?? []))
            exeModel.append({ path: exe.path })
        root.active = root.activeExe || root.firstPath()
    }

    function commit(): void {
        if (nameField.text.trim() !== root.gameName)
            root.nameEdited(nameField.text)
        if (field.text !== root.launch)
            root.launchEdited(field.text)
        for (let i = 0; i < exeModel.count; i++)
            exeRepeater.itemAt(i)?.commitPath()
    }

    function focusFirst(): void {
        field.focusEnd()
    }

    function firstPath(): string {
        for (let i = 0; i < exeModel.count; i++) {
            const path = exeModel.get(i).path.trim()
            if (path !== "")
                return path
        }
        return ""
    }

    function changed(): void {
        const paths = []
        for (let i = 0; i < exeModel.count; i++) {
            const path = exeModel.get(i).path.trim()
            if (path !== "" && !paths.includes(path))
                paths.push(path)
        }
        if (paths.length === 0)
            return
        if (!paths.includes(root.active))
            root.active = paths[0]
        root.exesEdited(paths, root.active)
    }

    function setPath(index: int, path: string): void {
        path = path.trim()
        if (index < 0 || index >= exeModel.count)
            return
        const old = exeModel.get(index).path
        if (path === old)
            return
        exeModel.setProperty(index, "path", path)
        if (root.active === old || root.active === "")
            root.active = path
        root.changed()
    }

    function addPath(): void {
        exeModel.append({ path: "" })
        focusNew.restart()
    }

    function removePath(index: int): void {
        if (index < 0 || index >= exeModel.count || exeModel.count <= 1)
            return
        const removed = exeModel.get(index).path
        exeModel.remove(index)
        if (root.active === removed)
            root.active = root.firstPath()
        root.changed()
    }

    function setActive(path: string): void {
        if (path.trim() === "" || root.active === path)
            return
        root.active = path
        root.changed()
    }

    function browse(index: int): void {
        root._browsing = index
        root.browseRequested()
    }

    function setPicked(path: string): void {
        if (root._browsing < 0)
            return
        const index = root._browsing
        root._browsing = -1
        root.setPath(index, path)
        exeRepeater.itemAt(index)?.focusField()
    }

    ListModel {
        id: exeModel
    }

    Timer {
        id: focusNew

        interval: 30
        onTriggered: exeRepeater.itemAt(exeModel.count - 1)?.focusField()
    }

    spacing: 6

    Text {
        text: "Name"
        font.pixelSize: 12
        color: Theme.textDim
    }

    TextBox {
        id: nameField

        Layout.fillWidth: true
        text: root.gameName
        original: root.gameName
        placeholder: "Game name"
        onEditingFinished: {
            if (text.trim() !== root.gameName)
                root.nameEdited(text)
        }
    }

    Text {
        text: "Launch Options"
        font.pixelSize: 12
        color: Theme.textDim
    }

    TextBox {
        id: field

        Layout.fillWidth: true
        enabled: !root.steamRunning
        text: root.launch
        original: root.launch
        placeholder: "gamemoderun %command%"
        onEditingFinished: root.commit()
    }

    ColumnLayout {
        visible: !root.steam
        Layout.fillWidth: true
        Layout.topMargin: 6
        spacing: 6

        Text {
            text: "Executables"
            font.pixelSize: 12
            color: Theme.textDim
        }

        Repeater {
            id: exeRepeater

            model: exeModel

            RowLayout {
                id: exeRow

                required property string path
                required property int index

                function commitPath(): void {
                    root.setPath(exeRow.index, pathField.text)
                }

                function focusField(): void {
                    pathField.focusEnd()
                }

                Layout.fillWidth: true
                spacing: 6

                TextBox {
                    id: pathField

                    Layout.fillWidth: true
                    enabled: !root.steamRunning
                    text: exeRow.path
                    original: exeRow.path
                    placeholder: "/path/to/game.exe"
                    listRow: "exes"
                    onEditingFinished: exeRow.commitPath()
                }

                ListButton {
                    text: root.active === exeRow.path ? "Default" : "Use"
                    enabled: !root.steamRunning && exeRow.path.trim() !== "" && root.active !== exeRow.path
                    listRow: "exes"
                    onClicked: root.setActive(exeRow.path)
                }

                ListButton {
                    text: "Browse"
                    enabled: !root.steamRunning
                    listRow: "exes"
                    onClicked: root.browse(exeRow.index)
                }

                ListButton {
                    text: "Remove"
                    enabled: !root.steamRunning && exeModel.count > 1
                    listRow: "exes"
                    onClicked: root.removePath(exeRow.index)
                }
            }
        }

        ListButton {
            text: "Add Executable"
            enabled: !root.steamRunning
            onClicked: root.addPath()
        }

        Text {
            visible: exeModel.count > 1
            Layout.fillWidth: true
            text: "Default is what Steam launches; Play can run any of them"
            font.pixelSize: 11
            color: Theme.textDim
            wrapMode: Text.WordWrap
        }
    }

    Text {
        text: "Proton or Wine"
        font.pixelSize: 12
        color: Theme.textDim
        Layout.topMargin: 6
    }

    ChipSelector {
        Layout.fillWidth: true
        enabled: !root.steamRunning
        opacity: enabled ? 1 : 0.4
        options: root.choices.map(t => t.label)
        value: root.choices.find(t => t.name === root.tool)?.label ?? ""
        onSelected: label => root.toolChosen(root.choices.find(t => t.label === label).name)
    }

    // Its own file, so it can change while Steam runs
    CheckRow {
        visible: !root.steam
        Layout.topMargin: 6
        Layout.leftMargin: -16
        Layout.rightMargin: -16
        label: "Run Without Steam"
        description: "Play starts it with its Proton, or natively, and Steam stays closed"
        checked: root.direct
        onToggled: value => root.directToggled(value)
    }

    // Its own file, so it can change while Steam runs
    CheckRow {
        visible: !root.steam
        Layout.topMargin: 2
        Layout.leftMargin: -16
        Layout.rightMargin: -16
        label: "Run in Terminal"
        description: "Play starts it with its Proton in a terminal, kept open when it quits"
        checked: root.terminal
        onToggled: value => root.terminalToggled(value)
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 8
        spacing: 6

        Item {
            Layout.fillWidth: true
        }

        ConfirmButton {
            visible: root.hasPrefix
            enabled: !root.steamRunning
            idleText: "Delete Prefix"
            confirmText: "Click again, saves in it are lost"
            onConfirmed: root.deletePrefixRequested()
        }

        ConfirmButton {
            visible: !root.steam
            enabled: !root.steamRunning
            idleText: "Remove Game"
            confirmText: root.hasPrefix ? "Click again, the prefix stays" : "Click again to remove"
            onConfirmed: root.removeRequested()
        }

        // Steam asks first
        PanelButton {
            visible: root.steam
            text: "Uninstall"
            onClicked: root.removeRequested()
        }
    }
}
