import QtQuick
import Quickshell
import qs.bar
import qs.gamma
import qs.notification
import qs.settings.data

// The shell's panels, toggles and session actions, for the launcher
QtObject {
    id: root

    // Session actions that can't be undone open the power dialog instead
    function _power(): void {
        powerDialog.targetScreen = null
        powerDialog.isOpen = true
    }

    function _global(name: string): void {
        Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.global("quickshell:' + name + '")'])
    }

    readonly property var actions: [
        { label: "Calendar", icon: "calendar", run: () => calendarWindow.shown = true },
        { label: "To-Do", keywords: "todo tasks", icon: "todo", run: () => todoWindow.shown = true },
        { label: "Goals", icon: "goals", run: () => goalsWindow.shown = true },
        { label: "Notes", icon: "notes", run: () => notesWindow.shown = true },
        { label: "Reminders", keywords: "remind pill alarm", icon: "calendar", run: () => reminderWindow.shown = true },
        { label: "Music", keywords: "player songs spotify library playlists downloads", icon: "music", run: () => musicWindow.shown = true },
        { label: "Notification Center", keywords: "notifications history", icon: "notification", run: () => notificationCenterWindow.shown = true },
        { label: "Wellbeing", keywords: "screen time usage", icon: "wellbeing", run: () => wellbeingWindow.shown = true },
        { label: "Internet Usage", keywords: "data traffic", icon: "data", run: () => internetUsageWindow.shown = true },
        { label: "Volume Mixer", keywords: "audio sound speakers microphone", icon: "speaker-high", run: () => audioWindow.shown = true },
        { label: "Phone", icon: "phone", run: () => phoneWindow.shown = true },
        { label: "Bluetooth", icon: "bluetooth", run: () => bluetoothWindow.shown = true },
        { label: "Network", keywords: "wifi internet ethernet", icon: "wifi", run: () => networkWindow.shown = true },
        { label: "Displays", keywords: "monitors screens brightness", icon: "monitor", run: () => displaysWindow.shown = true },
        { label: "Color Settings", keywords: "gamma temperature", icon: "color", run: () => gammaWindow.shown = true },
        { label: "Proton", keywords: "games steam", icon: "gamepad", run: () => protonWindow.shown = true },
        { label: "Hyprland", keywords: "custom keybinds execs env autostart", icon: "file-code", run: () => hyprCustomWindow.shown = true },
        { label: "Task Manager", keywords: "processes", icon: "taskmanager", run: () => taskManagerWindow.shown = true },
        { label: "Battery & Power", keywords: "power profile", icon: "battery", run: () => batteryWindow.shown = true },
        { label: "Keybinds", keywords: "cheatsheet shortcuts", icon: "cheatsheet", run: () => cheatsheetWindow.shown = true },
        { label: "Workspaces", keywords: "overview windows", icon: "windows", run: () => root._global("workspaces") },
        { label: "Settings", icon: "settings", run: () => settingsWindow.shown = true },

        { label: "Night Light", keywords: "toggle", icon: "night-light", state: () => GammaService.nightLight, run: () => GammaService.toggleNightLight() },
        { label: "Do Not Disturb", keywords: "dnd notifications toggle", icon: "notification-off", state: () => NotificationState.dnd, run: () => NotificationState.toggle() },
        { label: "Keep Awake", keywords: "idle inhibit toggle", icon: "sleep-off", state: () => IdleInhibitState.idleInhibited, run: () => IdleInhibitState.toggle() },
        { label: "Game Mode", keywords: "toggle", icon: "gamemode-on", state: () => GameModeState.active, run: () => GameModeState.toggle() },

        { label: "Lock", keywords: "screen", icon: "lock", run: () => root._global("lock") },
        { label: "Suspend", keywords: "sleep", icon: "sleep", run: () => Quickshell.execDetached(["systemctl", "suspend"]) },
        { label: "Reboot", keywords: "restart power", icon: "restart", run: () => root._power() },
        { label: "Shut Down", keywords: "poweroff power", icon: "power", run: () => root._power() },
        { label: "Log Out", keywords: "exit power", icon: "exit", run: () => root._power() }
    ]

    function _score(text: string, q: string, full: int): int {
        if (text.startsWith(q)) return full
        if (text.split(/[\s\-&]+/).some(w => w.startsWith(q))) return full / 2
        return 0
    }

    // { isAction, label, info, icon, tint, run, score }
    function search(query: string): var {
        const q = query.trim().toLowerCase()
        if (q.length < 2) return []

        const out = []
        for (const a of root.actions) {
            const score = Math.max(root._score(a.label.toLowerCase(), q, 90), root._score(a.keywords ?? "", q, 30))
            if (score === 0) continue
            const info = a.state ? (a.state() ? "On" : "Off") : "Shell"
            out.push({ isAction: true, label: a.label, info: info, icon: "../icons/" + a.icon + ".svg", tint: true, run: a.run, score: score })
        }
        for (const page of SettingsIndex.pages) {
            const score = root._score(page.toLowerCase() + " settings", q, 40)
            if (score === 0) continue
            out.push({ isAction: true, label: page + " Settings", info: "Settings", icon: "../icons/settings.svg", tint: true, run: () => settingsWindow.openPage(page), score: score })
        }
        return out.sort((a, b) => b.score - a.score).slice(0, 5)
    }
}
