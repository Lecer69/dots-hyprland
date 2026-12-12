pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Daily reminders in ~/.config/lis/reminders.json, each fired once a day
Singleton {
    id: root

    // { id, text, time ("HH:MM"), enabled, lastFired ("YYYY-MM-DD") }
    property var reminders: []
    property bool loaded: false

    property real _lastId: 0
    property bool _dirty: false
    // What the file holds as far as this knows, as saving fires the watcher too
    property string _fileText: ""
    // The edit still being typed, done again over a change from elsewhere
    property var _typing: null

    readonly property var _timePattern: /^([01]?[0-9]|2[0-3]):[0-5][0-9]$/

    // Atomic writes
    FileView {
        id: store

        path: Quickshell.env("HOME") + "/.config/lis/reminders.json"
        blockWrites: true
        printErrors: false
        watchChanges: true

        onFileChanged: reload()
        onLoaded: root._load(text())
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                console.warn("[reminder] can't read reminders.json:", FileViewError.toString(error));
            else if (!root.loaded)
                root._load("");
        }
    }

    Timer {
        id: saveTimer

        interval: 400
        onTriggered: root.save()
    }

    Timer {
        interval: 30000
        running: root.loaded
        repeat: true
        triggeredOnStart: true
        onTriggered: root._check()
    }

    function _load(text: string): void {
        if (root.loaded && text === root._fileText)
            return;

        root._fileText = text;
        const typing = root._typing;
        let parsed = null;
        if (text !== "") {
            try {
                parsed = JSON.parse(text);
            } catch (e) {
                // Nothing is saved over a file that didn't parse
                console.warn("[reminder] reminders.json isn't valid JSON, so nothing will be saved:", e);
                return;
            }
        }

        const saved = Array.isArray(parsed?.reminders) ? parsed.reminders : [];
        root._lastId = Math.max(0, ...saved.map(r => Number(r?.id) || 0));
        root.reminders = saved
            .filter(r => typeof r?.text === "string" && root._clean(r.text) !== "")
            .map(r => ({
                id: Number(r.id) > 0 ? Number(r.id) : root._newId(),
                text: root._clean(r.text),
                time: root.validTime(r.time) ? root.normalizeTime(r.time) : "09:00",
                enabled: r.enabled !== false,
                lastFired: typeof r.lastFired === "string" ? r.lastFired : ""
            }));
        root.loaded = true;
        root._check();
        if (typing)
            typing();
    }

    // Unique even within a millisecond
    function _newId(): real {
        root._lastId = Math.max(Date.now(), root._lastId + 1);
        return root._lastId;
    }

    // A reminder is one line
    function _clean(text: string): string {
        return String(text ?? "").replace(/[\r\n]+/g, " ").trim();
    }

    function validTime(time: string): bool {
        return root._timePattern.test(String(time ?? "").trim());
    }

    function normalizeTime(time: string): string {
        const parts = String(time).trim().split(":");
        return (parts[0].length === 1 ? "0" : "") + parts[0] + ":" + parts[1];
    }

    function _today(now: date): string {
        const pad = value => (value < 10 ? "0" : "") + value;
        return now.getFullYear() + "-" + pad(now.getMonth() + 1) + "-" + pad(now.getDate());
    }

    function _set(reminders: var): void {
        root.reminders = reminders;
        root._dirty = true;
        root.save();
    }

    function add(text: string, time: string): bool {
        const clean = root._clean(text);
        if (!root.loaded || clean === "" || !root.validTime(time))
            return false;

        root._set(root.reminders.concat([{
            id: root._newId(),
            text: clean,
            time: root.normalizeTime(time),
            enabled: true,
            lastFired: ""
        }]));
        return true;
    }

    function remove(id: real): void {
        root._set(root.reminders.filter(r => r.id !== id));
    }

    // Saved once the typing pauses
    function setText(id: real, text: string): void {
        const clean = root._clean(text);
        if (clean === "")
            return;

        root._typing = () => root.setText(id, text);
        root.reminders = root.reminders.map(r => r.id === id ? Object.assign({}, r, { text: clean }) : r);
        root._dirty = true;
        saveTimer.restart();
    }

    function setTime(id: real, time: string): void {
        if (!root.validTime(time))
            return;

        root._set(root.reminders.map(r => r.id === id ? Object.assign({}, r, { time: root.normalizeTime(time) }) : r));
    }

    function setEnabled(id: real, enabled: bool): void {
        root._set(root.reminders.map(r => r.id === id ? Object.assign({}, r, { enabled: enabled }) : r));
    }

    function save(): void {
        saveTimer.stop();
        // Never overwrite a file that hasn't been read
        if (!root.loaded || !root._dirty)
            return;

        root._dirty = false;
        root._typing = null;
        root._fileText = JSON.stringify({ reminders: root.reminders });
        store.setText(root._fileText);
    }

    function _fire(text: string): void {
        Quickshell.execDetached(["notify-send", "-a", "Reminders", "-i", "appointment-soon", "-u", "critical", "Reminder", text]);
        Quickshell.execDetached(["sh", "-c",
            "canberra-gtk-play -i alarm-clock-elapsed 2>/dev/null || paplay /usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga 2>/dev/null"]);
    }

    function _check(): void {
        if (!root.loaded)
            return;

        const now = new Date();
        const today = root._today(now);
        const pad = value => (value < 10 ? "0" : "") + value;
        const time = pad(now.getHours()) + ":" + pad(now.getMinutes());
        const due = root.reminders.filter(r => r.enabled && r.time === time && r.lastFired !== today);
        if (due.length === 0)
            return;

        // Saved before firing, so a reload in the same minute doesn't repeat it
        root.reminders = root.reminders.map(r =>
            due.some(d => d.id === r.id) ? Object.assign({}, r, { lastFired: today }) : r);
        root._dirty = true;
        root.save();
        for (const reminder of due)
            root._fire(reminder.text);
    }

    Component.onDestruction: root.save()
}
