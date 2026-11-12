import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common
import qs.settings.components

// Hyprland's custom env, execs and keybinds; Apply checks the changes, writes the files and reloads Hyprland
PanelFrame {
    id: root

    property bool shown: false
    readonly property Item initialFocus: viewChips
    readonly property string script: Quickshell.shellPath("scripts/hypr-custom.py")
    readonly property var kinds: ["keybinds", "execs", "env"]
    readonly property var views: ({ "keybinds": "Keybinds", "execs": "Execs", "env": "Env" })
    // As the script reads and writes them
    readonly property var fields: ({
        "env": ["name", "value"],
        "execs": ["command"],
        "keybinds": ["keys", "type", "action", "description", "locked", "repeating"]
    })
    readonly property var models: ({ "env": envModel, "execs": execsModel, "keybinds": bindsModel })

    property string kind: "keybinds"
    // The script's read: { env, execs, keybinds }, each { path, shown, hash, entries, skipped, error }
    property var files: null
    property string status: ""
    property bool applying: false
    // Bumped by every edit, for what compares the rows with the files
    property int revision: 0

    readonly property var changed: {
        root.revision
        return root.files ? root.kinds.filter(kind => root.isChanged(kind)) : []
    }
    readonly property bool dirty: root.changed.length > 0
    readonly property string message: root.status !== "" ? root.status
        : root.dirty ? "Not applied yet: " + root.changed.map(kind => root.views[kind]).join(", ") : ""

    title: "Hyprland"
    subtitle: root.files?.[root.kind]?.shown ?? ""

    onShownChanged: {
        if (!root.shown)
            return
        root.status = ""
        // Edits that weren't applied stay
        if (!root.dirty && !root.applying)
            reader.running = true
    }

    function rows(kind: string): var {
        const model = root.models[kind]
        const out = []
        for (let i = 0; i < model.count; i++) {
            const row = model.get(i)
            const entry = { id: row.ref }
            for (const field of root.fields[kind])
                entry[field] = row[field]
            out.push(entry)
        }
        return out
    }

    function isChanged(kind: string): bool {
        return JSON.stringify(root.rows(kind)) !== JSON.stringify(root.files[kind].entries)
    }

    // In place keeps the rows and their focus, for a read that matches them
    function load(files: var, inPlace: bool): void {
        for (const kind of root.kinds) {
            const model = root.models[kind]
            const entries = files[kind].entries
            const keep = inPlace && model.count === entries.length
            if (!keep)
                model.clear()
            for (let i = 0; i < entries.length; i++) {
                const row = { ref: entries[i].id }
                for (const field of root.fields[kind])
                    row[field] = entries[i][field]
                if (!keep) {
                    model.append(row)
                    continue
                }
                for (const role in row) {
                    if (model.get(i)[role] !== row[role])
                        model.setProperty(i, role, row[role])
                }
            }
        }
        root.files = files
        root.revision++
    }

    // The file's value of a row, for Escape to go back to
    function original(kind: string, ref: int, field: string): var {
        return root.files?.[kind]?.entries.find(entry => entry.id === ref)?.[field] ?? ""
    }

    function setField(kind: string, index: int, field: string, value: var): void {
        const model = root.models[kind]
        if (index < 0 || index >= model.count || model.get(index)[field] === value)
            return
        model.setProperty(index, field, value)
        root.status = ""
        root.revision++
    }

    function add(kind: string): void {
        const blank = {
            "env": { ref: -1, name: "", value: "" },
            "execs": { ref: -1, command: "" },
            "keybinds": { ref: -1, keys: "", type: "cmd", action: "", description: "", locked: false, repeating: false }
        }
        root.models[kind].append(blank[kind])
        root.status = ""
        root.revision++
        stack.children[root.kinds.indexOf(kind)].added(root.models[kind].count - 1)
    }

    function remove(kind: string, index: int): void {
        root.models[kind].remove(index)
        root.status = ""
        root.revision++
    }

    function discard(): void {
        if (root.files)
            root.load(root.files, false)
        root.status = ""
        viewChips.forceActiveFocus()
    }

    function apply(): void {
        if (!root.dirty || root.applying)
            return
        const payload = {}
        for (const kind of root.changed)
            payload[kind] = { hash: root.files[kind].hash, entries: root.rows(kind) }
        root.applying = true
        root.status = "Applying…"
        writer.command = ["python3", root.script, "write", JSON.stringify(payload)]
        writer.running = true
    }

    function run(command: string): void {
        root.status = ""
        runner.command = ["python3", root.script, "run", command]
        runner.running = true
    }

    function openFile(): void {
        Quickshell.execDetached(["xdg-open", root.files[root.kind].path])
        root.closeRequested()
    }

    ListModel {
        id: envModel
    }

    ListModel {
        id: execsModel
    }

    ListModel {
        id: bindsModel
    }

    Shortcut {
        sequences: [StandardKey.Save]
        enabled: root.shown
        onActivated: root.apply()
    }

    Process {
        id: reader

        command: ["python3", root.script, "read"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.load(JSON.parse(text), false)
                } catch (e) {
                    root.status = "Couldn't read the files"
                    console.warn("[HyprCustom] unreadable read output:", e)
                }
            }
        }
    }

    Process {
        id: writer

        stdout: StdioCollector {
            id: written
        }

        stderr: StdioCollector {
            id: writeErrors
        }

        onExited: code => {
            root.applying = false
            let result = null
            try {
                result = JSON.parse(written.text)
            } catch (e) {
                root.status = writeErrors.text.trim().split("\n").pop() || "Couldn't apply"
                return
            }
            if (!result.ok) {
                root.status = result.error
                return
            }
            root.load(result.files, true)
            root.status = result.configErrors.length > 0
                ? "Applied, and Hyprland reports:\n" + result.configErrors.join("\n") : "Applied"
        }
    }

    Process {
        id: runner

        stderr: StdioCollector {
            id: runErrors
        }

        onExited: code => root.status = code === 0 ? "Started" : runErrors.text.trim() || "Couldn't start it"
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.bottomMargin: 16
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            spacing: 12

            ChipSelector {
                id: viewChips

                options: root.kinds.map(kind => root.views[kind])
                value: root.views[root.kind]
                onSelected: v => root.kind = root.kinds.find(kind => root.views[kind] === v)
            }

            Item {
                Layout.fillWidth: true
            }

            PanelButton {
                text: ({ "keybinds": "Add Keybind", "execs": "Add Command", "env": "Add Variable" })[root.kind]
                enabled: root.files !== null && root.files[root.kind].error === "" && !root.applying
                onClicked: root.add(root.kind)
            }
        }

        StackLayout {
            id: stack

            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.kinds.indexOf(root.kind)

            HyprBindsView {
                panel: root
                above: viewChips
            }

            HyprExecsView {
                panel: root
                above: viewChips
            }

            HyprEnvView {
                panel: root
                above: viewChips
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            spacing: 6

            Text {
                text: root.message
                font.pixelSize: 12
                color: Theme.textDim
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.rightMargin: 6
            }

            PanelButton {
                text: "Open File"
                enabled: root.files !== null
                Layout.alignment: Qt.AlignBottom
                onClicked: root.openFile()
            }

            PanelButton {
                text: "Discard"
                enabled: root.dirty && !root.applying
                Layout.alignment: Qt.AlignBottom
                onClicked: root.discard()
            }

            PanelButton {
                text: root.applying ? "Applying…" : "Apply"
                enabled: root.dirty && !root.applying
                Layout.alignment: Qt.AlignBottom
                onClicked: root.apply()
            }
        }
    }
}
