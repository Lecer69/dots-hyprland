import QtQuick
import Quickshell
import Quickshell.Io
import qs.settings.data

// Warns when gamemoderun starts a game while the power profile isn't performance
Scope {
    id: root

    property real _lastWarn: 0

    Process {
        id: monitor

        command: ["gdbus", "monitor", "--session", "--dest", "com.feralinteractive.GameMode", "--object-path", "/com/feralinteractive/GameMode"]
        running: SettingsData.s.gaming.warnPowerProfile
        stdout: SplitParser {
            onRead: line => {
                if (line.includes(".GameRegistered ("))
                    profile.running = true;
            }
        }
        onExited: restart.start()
    }

    Timer {
        id: restart

        interval: 10000
        running: !monitor.running && SettingsData.s.gaming.warnPowerProfile
        onTriggered: monitor.running = true
    }

    // Silences the warning without stopping the monitor
    Connections {
        target: SettingsData.s.gaming

        function onWarnPowerProfileChanged(): void {
            monitor.running = SettingsData.s.gaming.warnPowerProfile;
        }
    }

    Process {
        id: profile

        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const current = text.trim();
                // One game can register several processes
                if (current === "" || current === "performance" || Date.now() - root._lastWarn < 15000)
                    return;
                root._lastWarn = Date.now();
                WarningState.show("Game started on " + (current === "power-saver" ? "Power Saver" : "Balanced") + ", not Performance");
            }
        }
    }
}
