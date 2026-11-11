pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.settings.data

// The main keyboard's layouts; Hyprland switches every keyboard together
Singleton {
    id: root

    // "us,ir" -> ["us", "ir"]
    property var layouts: []
    property int index: 0
    // "English (US)"
    property string keymap: ""
    readonly property bool multiple: root.layouts.length >= 2
    readonly property string code: root.layouts[root.index] ?? ""
    // Language rather than country where they differ
    readonly property string short: ({ us: "EN", gb: "EN", ir: "FA", af: "PS", ara: "AR", il: "HE", ua: "UK", se: "SV", dk: "DA", jp: "JA", kr: "KO", cn: "ZH", gr: "EL" })[root.code]
        ?? root.code.slice(0, 2).toUpperCase()

    function next(): void {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"]);
    }

    function previous(): void {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "prev"]);
    }

    function _read(text: string): void {
        try {
            const keyboards = JSON.parse(text).keyboards ?? [];
            const kb = keyboards.find(k => k.main) ?? keyboards[0];
            if (!kb)
                return;
            root.layouts = String(kb.layout ?? "").split(",").map(l => l.trim()).filter(l => l !== "");
            root.index = kb.active_layout_index ?? 0;
            root.keymap = kb.active_keymap ?? "";
        } catch (e) {
            // hyprctl prints an error instead of JSON mid-reload
        }
    }

    Process {
        id: reader

        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root._read(text)
        }
    }

    // A switch sends one event per keyboard
    Timer {
        id: settle

        interval: 60
        onTriggered: {
            reader.running = false;
            reader.running = true;
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "activelayout" || event.name === "configreloaded")
                settle.restart();
        }
    }

    // Settings > Devices changes the layouts with hyprctl eval, which sends no event
    readonly property var _overrides: SettingsData.s.devices?.overrides ?? ({})
    on_OverridesChanged: settle.restart()

    Component.onCompleted: settle.restart()
}
