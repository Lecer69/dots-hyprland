pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.settings.data

// Writes the cursor theme and size to the GTK, Qt, Hyprland and xsettingsd configs and applies them live
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/cursor-config.py")
    readonly property bool scanning: scanner.running
    property var themes: []
    property var _queued: null

    function refreshThemes(): void {
        if (!scanner.running)
            scanner.running = true;
    }

    function _run(mode: string): void {
        const cursor = SettingsData.s.cursor;
        const theme = String(cursor?.theme ?? "");
        if (theme === "")
            return;
        const command = ["python3", root.script, mode, theme, String(cursor?.size ?? 24)];
        if (runner.running) {
            root._queued = command;
            return;
        }
        runner.command = command;
        runner.running = true;
    }

    // Writes the files without touching the running cursor
    function sync(): void {
        root._run("sync");
    }

    function apply(): void {
        root._run("apply");
    }

    Component.onCompleted: {
        root.sync();
        root.refreshThemes();
    }

    Connections {
        target: SettingsData.s.cursor

        function onThemeChanged() { root.apply(); }
        function onSizeChanged() { root.apply(); }
    }

    Process {
        id: runner

        stdout: StdioCollector {
            id: output
        }
        stderr: StdioCollector {
            id: errors
        }
        onExited: code => {
            let result = null;
            try {
                result = JSON.parse(output.text);
            } catch (e) {
                if (code !== 0)
                    console.warn("[cursor]", errors.text.trim() || "cursor-config.py failed");
            }
            if (result?.errors?.length)
                console.warn("[cursor]", result.errors.join("; "));
            if (root._queued !== null) {
                const next = root._queued;
                root._queued = null;
                runner.command = next;
                runner.running = true;
            }
        }
    }

    Process {
        id: scanner

        command: ["python3", root.script, "themes"]

        stdout: StdioCollector {
            id: themeOutput
        }
        stderr: StdioCollector {
            id: themeErrors
        }
        onExited: code => {
            if (code !== 0) {
                console.warn("[cursor] couldn't list themes:", themeErrors.text.trim());
                return;
            }
            try {
                root.themes = JSON.parse(themeOutput.text);
            } catch (e) {
                console.warn("[cursor] unreadable theme list:", e);
            }
        }
    }
}
