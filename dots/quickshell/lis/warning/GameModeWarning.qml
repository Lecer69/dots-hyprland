import QtQuick
import Quickshell
import Quickshell.Io
import qs.settings.data
import qs.tools

// Watches gamemoderun's registrations: warns on the wrong power profile, switches performance, or starts Vice
Scope {
    id: root

    property real _lastWarn: 0
    readonly property bool _watch: SettingsData.s.gaming.warnPowerProfile
        || SettingsData.s.gaming.autoPowerProfile || SettingsData.s.gaming.startVice

    PersistentProperties {
        id: kept

        reloadableId: "gameModePower"

        property int games: 0
        property string previousProfile: ""
    }

    function _setProfile(name: string): void {
        if (name === "") return;
        setProfile.command = ["powerprofilesctl", "set", name];
        setProfile.running = false;
        setProfile.running = true;
    }

    function _restoreProfile(): void {
        if (kept.previousProfile === "") return;
        const previous = kept.previousProfile;
        kept.previousProfile = "";
        root._setProfile(previous);
    }

    function _syncMonitor(): void {
        if (!root._watch) {
            restart.stop();
            monitor.running = false;
            return;
        }
        if (!monitor.running)
            monitor.running = true;
    }

    Component.onCompleted: root._syncMonitor()

    Connections {
        target: SettingsData.s.gaming

        function onWarnPowerProfileChanged(): void {
            root._syncMonitor();
        }

        function onAutoPowerProfileChanged(): void {
            if (!SettingsData.s.gaming.autoPowerProfile)
                root._restoreProfile();
            root._syncMonitor();
        }

        function onStartViceChanged(): void {
            root._syncMonitor();
        }
    }

    Process {
        id: monitor

        command: ["gdbus", "monitor", "--session", "--dest", "com.feralinteractive.GameMode", "--object-path", "/com/feralinteractive/GameMode"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                if (line.includes(".GameRegistered (")) {
                    const first = kept.games === 0;
                    kept.games += 1;
                    if (first) {
                        profileQuery.running = false;
                        profileQuery.running = true;
                    }
                    if (SettingsData.s.gaming.startVice && !ViceState.running)
                        ViceState.start();
                } else if (line.includes(".GameUnregistered (")) {
                    if (kept.games > 0)
                        kept.games -= 1;
                    if (kept.games === 0)
                        root._restoreProfile();
                }
            }
        }
        onExited: if (root._watch) restart.restart()
    }

    Timer {
        id: restart

        interval: 10000
        onTriggered: if (root._watch) monitor.running = true
    }

    Process {
        id: profileQuery

        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const current = text.trim();
                if (current === "" || kept.games === 0) return;
                if (SettingsData.s.gaming.autoPowerProfile) {
                    if (current !== "performance") {
                        kept.previousProfile = current;
                        root._setProfile("performance");
                    }
                    return;
                }
                if (!SettingsData.s.gaming.warnPowerProfile || current === "performance" || Date.now() - root._lastWarn < 15000)
                    return;
                root._lastWarn = Date.now();
                WarningState.show("Game started on " + (current === "power-saver" ? "Power Saver" : "Balanced") + ", not Performance");
            }
        }
    }

    Process {
        id: setProfile

        command: []
    }
}
