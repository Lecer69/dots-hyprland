import QtQuick
import Quickshell
import Quickshell.Io
import qs.tools
import qs.settings.data

// Notifies once when RAM use rises above the configured level, re-arming after it drops back
Scope {
    id: root

    readonly property var settings: SettingsData.s.notifications
    readonly property real usedPercent: ResourceUsage.memoryUsedPercentage * 100

    property bool _ready: false
    property bool _warned: false

    Connections {
        target: ResourceUsage

        function onUpdated(): void {
            root._ready = true;
            root._check();
        }
    }

    Connections {
        target: root.settings

        function onMemoryWarningChanged(): void {
            root._warned = false;
            root._check();
        }

        function onMemoryWarningPercentChanged(): void {
            root._warned = false;
            root._check();
        }
    }

    function _check(): void {
        if (!root._ready)
            return;
        if (!root.settings.memoryWarning) {
            root._warned = false;
            return;
        }

        const threshold = root.settings.memoryWarningPercent;
        // Hysteresis keeps use hovering at the threshold from repeating the warning
        if (root.usedPercent <= threshold - 5) {
            root._warned = false;
            return;
        }
        if (root.usedPercent <= threshold || root._warned)
            return;

        root._warned = true;
        Quickshell.execDetached([
            "notify-send", "-a", "Memory", "-u", "normal",
            "-i", Quickshell.shellPath("icons/memory.svg"),
            "High memory usage",
            Math.round(root.usedPercent) + "% of RAM is in use (warning above " + threshold + "%)"
        ]);
    }
}
