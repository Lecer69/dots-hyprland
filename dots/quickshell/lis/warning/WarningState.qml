pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// The shell's own warnings, shown like the volume popup on the focused screen
Singleton {
    id: root

    property bool visible: false
    property string text: ""
    property string screenName: ""

    function show(text: string): void {
        root.text = text;
        root.screenName = Hyprland.focusedMonitor?.name ?? "";
        root.visible = true;
        timer.interval = Math.max(3000, 1500 + text.length * 60);
        timer.restart();
    }

    Timer {
        id: timer

        onTriggered: root.visible = false
    }

    IpcHandler {
        target: "warning"

        function warn(text: string): void {
            root.show(text);
        }
    }
}
