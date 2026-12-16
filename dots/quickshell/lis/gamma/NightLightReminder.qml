import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.settings.data

// Reminds once a day at a fixed time, if the user is not idle and the night light is off
Scope {
    id: root

    readonly property var settings: SettingsData.s.nightLight
    // Missed while the PC was off by more than this is dropped
    readonly property int lateLimit: 30 * 60000

    property var _state: ({ date: "" })
    property bool _stateLoaded: false

    property IdleMonitor _idle: IdleMonitor {
        enabled: root.settings.reminder
        respectInhibitors: false
        timeout: 300
    }

    function _check(): void {
        if (!root._stateLoaded)
            return;

        const now = new Date();
        const today = Qt.formatDate(now, "yyyy-MM-dd");
        if (!root.settings.reminder || root._state.date === today)
            return;

        const minutes = now.getHours() * 60 + now.getMinutes();
        if (minutes < root.settings.reminderTime)
            return;

        // The fixed time has passed, so today's reminder is spent either way
        root._state = { date: today };
        stateFile.setText(JSON.stringify(root._state));

        const scheduled = new Date(now.getFullYear(), now.getMonth(), now.getDate(),
            Math.floor(root.settings.reminderTime / 60), root.settings.reminderTime % 60, 0, 0);
        if (root.settings.enabled || root._idle.isIdle)
            return;
        if (now.getTime() - scheduled.getTime() > root.lateLimit)
            return;

        Quickshell.execDetached([
            "notify-send", "-a", "Night Light",
            "-i", Quickshell.shellPath("icons/night-light.svg"),
            "Night Light", "Turn on night light for the evening"
        ]);
    }

    Timer {
        interval: 20000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root._check()
    }

    FileView {
        id: stateFile

        path: Quickshell.env("HOME") + "/.local/state/lis/night-light-reminder.json"
        blockWrites: true
        printErrors: false

        onLoaded: {
            try {
                const saved = JSON.parse(text());
                root._state = { date: saved.date ?? "" };
            } catch (e) {
                root._state = { date: "" };
            }
            root._stateLoaded = true;
            root._check();
        }
        onLoadFailed: error => {
            root._stateLoaded = true;
            root._check();
        }
    }
}
