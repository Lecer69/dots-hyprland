import QtQuick
import Quickshell
import Quickshell.Io
import qs.settings.data

// Checks dots-hyprland after login and unlock, and notifies when updates are available
Scope {
    id: root

    property bool locked: false

    readonly property bool enabled: SettingsData.s.dotsUpdater.reminder
    readonly property string repo: "Lecer69/dots-hyprland"
    readonly property string webUrl: "https://github.com/" + root.repo
    // The clone dots-check.py fetches and dots-update.sh installs from
    readonly property string clone: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/lis/dots-hyprland"

    property bool _sawLock: false

    PersistentProperties {
        id: persisted

        reloadableId: "dotsUpdateReminder"

        property bool initialDone: false
    }

    Component.onCompleted: {
        root._sawLock = root.locked;
        if (!root.locked && !persisted.initialDone) {
            persisted.initialDone = true;
            root._check();
        }
    }

    onLockedChanged: {
        if (root.locked) {
            root._sawLock = true;
            return;
        }
        if (root._sawLock) {
            root._sawLock = false;
            root._check();
        }
    }

    function _check(): void {
        if (!root.enabled || checker.running)
            return;
        checker.running = true;
    }

    function _notify(info): void {
        const installed = info.installed;
        const behind = info.behind ?? 0;
        let body = "";
        if (installed === null)
            body = "An update is available. Open Settings > Dots Updater.";
        else if (behind > 0)
            body = behind + (behind === 1 ? " new commit is" : " new commits are") + " available. Open Settings > Dots Updater.";
        else if ((installed.differs ?? 0) > 0)
            body = "Your local files differ from the latest commit. Open Settings > Dots Updater.";
        if (body === "")
            return;

        Quickshell.execDetached([
            "notify-send", "-a", "Dots Updater",
            "-i", "software-update-available",
            "dots-hyprland update available", body
        ]);
    }

    Process {
        id: checker

        command: ["python3", Quickshell.shellPath("scripts/dots-check.py"), root.clone, root.webUrl + ".git"]

        stdout: StdioCollector {
            onStreamFinished: {
                let result = null;
                try {
                    result = JSON.parse(text);
                } catch (e) {
                    console.warn("[DotsUpdater] unreadable check output:", e);
                    return;
                }
                if (result === null || result.error) {
                    if (result?.error)
                        console.warn("[DotsUpdater] check failed:", result.error);
                    return;
                }
                root._notify(result);
            }
        }

        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") console.warn("[DotsUpdater]", text.trim())
        }
    }
}
