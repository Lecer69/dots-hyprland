import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.settings.components
import qs.tools

ScrollView {
    id: root

    clip: true
    contentWidth: availableWidth

    // Keys from scripts/system-info.sh
    property var info: ({})
    property var gpus: []

    // Read each time the page shows
    readonly property bool open: visible && (QsWindow.window?.visible ?? false)
    onOpenChanged: if (open) reader.running = true

    function ingest(text: string): void {
        const info = {}
        const gpus = []
        for (const line of text.split("\n")) {
            const space = line.indexOf(" ")
            if (space <= 0)
                continue
            const key = line.slice(0, space)
            const value = line.slice(space + 1).trim()
            if (key === "gpu")
                gpus.push(value.match(/\[(.+)\]/)?.[1] ?? value)
            else
                info[key] = value
        }
        root.info = info
        root.gpus = gpus
    }

    Process {
        id: reader

        command: ["sh", Quickshell.shellPath("scripts/system-info.sh")]

        stdout: StdioCollector {
            onStreamFinished: root.ingest(text)
        }
    }

    ColumnLayout {
        width: root.availableWidth
        spacing: 0

        Item { height: 16 }
        SectionHeader { title: "System" }

        ValueRow {
            label: "User"
            value: (root.info.name ? root.info.name + " · " : "") + (root.info.user ?? "")
        }
        ValueRow { label: "Hostname"; value: root.info.host ?? "" }
        ValueRow { label: "Shell"; value: root.info.shell ?? "" }
        ValueRow { label: "Distribution"; value: root.info.os ?? "" }
        ValueRow {
            label: "Uptime"
            value: root.info.uptime ? Format.duration(Number(root.info.uptime)) : ""
        }

        Item { height: 16 }
        SectionHeader { title: "Hardware" }

        ValueRow {
            label: "CPU"
            value: root.info.cpu ? root.info.cpu + (root.info.cores ? " · " + root.info.cores + " threads" : "") : ""
        }
        ValueRow { label: "GPU"; value: root.gpus.join(" · ") }
        ValueRow {
            label: "Memory"
            value: root.info.memory ? Format.bytes(Number(root.info.memory) * 1024) : ""
        }

        Item { height: 16 }
    }
}
