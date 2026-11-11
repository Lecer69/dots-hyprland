import QtQuick
import Quickshell
import Quickshell.Io
import qs.settings.data

// Reminders for timed notes, and the morning summary once a day after unlocking
Scope {
    id: root

    property bool locked: false

    readonly property var settings: SettingsData.s.calendar
    // Past this, a reminder missed while the PC was off is dropped
    readonly property int lateLimit: 30 * 60000

    // Kept across restarts so nothing reminds twice: { summaryDate, fired: ["id@YYYY-MM-DD"] }
    property var _state: ({ summaryDate: "", fired: [] })
    property bool _stateLoaded: false

    onLockedChanged: root._check()

    CalendarState {
        id: calendar
    }

    function _notify(title: string, body: string): void {
        Quickshell.execDetached(["notify-send", "-a", "Calendar", "-i", "x-office-calendar", title, body]);
    }

    function _check(): void {
        if (!root._stateLoaded || !calendar._loaded)
            return;

        const now = new Date();
        const today = calendar.dateKey(now);
        const fired = root._state.fired.slice();
        let changed = false;

        if (root.settings.reminders) {
            const lead = root.settings.remindBefore * 60000;
            // Tomorrow too, for a lead that reaches back past midnight
            for (let offset = 0; offset <= 1; offset++) {
                const day = new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset);
                const dayKey = calendar.dateKey(day);
                for (const note of calendar.notesFor(day)) {
                    if (!note.time)
                        continue;
                    const at = new Date(dayKey + "T" + note.time + ":00").getTime();
                    const key = note.id + "@" + dayKey;
                    const remindAt = at - lead;
                    if (now.getTime() < remindAt || now.getTime() - remindAt > root.lateLimit || fired.includes(key))
                        continue;
                    fired.push(key);
                    changed = true;
                    const minutes = Math.round((at - now.getTime()) / 60000);
                    root._notify(note.text, minutes > 0 ? "In " + minutes + " min, at " + note.time
                        : minutes === 0 ? "Now, " + note.time : "At " + note.time);
                }
            }
        }

        const minutesNow = now.getHours() * 60 + now.getMinutes();
        if (root.settings.morningSummary && !root.locked && root._state.summaryDate !== today
                && minutesNow >= root.settings.summaryTime) {
            const notes = calendar.notesFor(now);
            if (notes.length > 0)
                root._notify("Today", notes.map(n => (n.time ? n.time + "  " : "") + n.text).join("\n"));
            root._state.summaryDate = today;
            changed = true;
        }

        if (changed) {
            // Yesterday's are kept for a lead past midnight
            const yesterday = calendar.dateKey(new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1));
            root._state = {
                summaryDate: root._state.summaryDate,
                fired: fired.filter(k => k.slice(k.indexOf("@") + 1) >= yesterday)
            };
            stateFile.setText(JSON.stringify(root._state));
        }
    }

    Timer {
        interval: 20000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root._check()
    }

    Connections {
        target: calendar

        function on_LoadedChanged() {
            root._check();
        }
    }

    // Not in ~/.config/lis, which syncs and goes into exports
    FileView {
        id: stateFile

        path: Quickshell.env("HOME") + "/.local/state/lis/calendar-reminders.json"
        blockWrites: true
        printErrors: false

        onLoaded: {
            try {
                const saved = JSON.parse(text());
                root._state = { summaryDate: saved.summaryDate ?? "", fired: Array.isArray(saved.fired) ? saved.fired : [] };
            } catch (e) {
                console.warn("[calendar] can't parse the reminder state:", e);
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
