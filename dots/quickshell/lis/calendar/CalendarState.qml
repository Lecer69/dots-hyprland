import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    // { id, date: "YYYY-MM-DD", text, time?: "HH:MM", repeat?: "weekly" | "monthly" | "yearly", yearly }
    // yearly mirrors repeat for older copies of the phone app; repeat wins when both are there
    property var notes: []
    property bool _loaded: false
    // What the file holds as far as this knows, as saving fires the watcher too
    property string _fileText: ""

    readonly property var repeats: ["none", "weekly", "monthly", "yearly"]
    readonly property var repeatNames: ({ none: "Once", weekly: "Weekly", monthly: "Monthly", yearly: "Yearly" })

    // Atomic writes, done before setText returns
    property FileView _store: FileView {
        path: Quickshell.env("HOME") + "/.config/lis/calendar.json"
        blockWrites: true
        printErrors: false
        // Phone Sync replaces it
        watchChanges: true

        onFileChanged: reload()
        onLoaded: root._load(text())
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) console.warn("[calendar] can't read calendar.json:", FileViewError.toString(error))
            else if (!root._loaded) root._load("[]")
        }
    }

    function _load(text) {
        if (root._loaded && text === root._fileText)
            return;

        root._fileText = text;
        try {
            var parsed = JSON.parse(text);
            root.notes = Array.isArray(parsed) ? parsed : [];
        } catch (e) {
            root.notes = [];
        }
        root._loaded = true;
    }

    function save(): void {
        // Never overwrite a file that hasn't been read
        if (!root._loaded)
            return ;

        root._fileText = JSON.stringify(root.notes);
        root._store.setText(root._fileText);
    }

    function _pad(n: int): string {
        return n < 10 ? "0" + n : "" + n;
    }

    function dateKey(d: date): string {
        return d.getFullYear() + "-" + _pad(d.getMonth() + 1) + "-" + _pad(d.getDate());
    }

    function _isLeap(y: int): bool {
        return (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
    }

    function repeatOf(note: var): string {
        return root.repeats.includes(note.repeat) ? note.repeat : note.yearly ? "yearly" : "none";
    }

    // "9", "930", "9:30" -> "09:30"; "" when it isn't a time
    function parseTime(text: string): string {
        const m = /^\s*(\d{1,2})(?::?(\d{2}))?\s*$/.exec(text);
        if (!m)
            return "";
        const h = Number(m[1]);
        const min = Number(m[2] ?? 0);
        return h < 24 && min < 60 ? _pad(h) + ":" + _pad(min) : "";
    }

    function _matches(note: var, d: date): bool {
        const key = dateKey(d);
        if (note.date === key)
            return true;
        const repeat = root.repeatOf(note);
        if (repeat === "none")
            return false;
        if (repeat === "yearly") {
            const md = note.date.slice(5);
            if (md === key.slice(5))
                return true;
            // Yearly Feb 29 notes show on Feb 28 in other years
            return md === "02-29" && key.slice(5) === "02-28" && !_isLeap(d.getFullYear());
        }
        // Weekly and monthly ones start on their own day
        if (key < note.date)
            return false;
        const start = new Date(note.date + "T00:00:00");
        if (repeat === "weekly")
            return start.getDay() === d.getDay();
        // The 31st falls on a shorter month's last day
        const lastDay = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
        return Math.min(start.getDate(), lastDay) === d.getDate();
    }

    // All-day notes first, then by time
    function notesFor(d: date): var {
        return root.notes.filter(n => _matches(n, d))
            .sort((a, b) => (a.time ?? "").localeCompare(b.time ?? ""));
    }

    function hasNotes(d: date): bool {
        return root.notes.some(n => _matches(n, d));
    }

    function addNote(d: date, text: string, repeat: string, time: string): void {
        const trimmed = text.trim();
        if (trimmed.length === 0) {
            return;
        }
        const newNote = {
            id: Date.now() + Math.floor(Math.random() * 1000),
            date: dateKey(d),
            text: trimmed,
            yearly: repeat === "yearly"
        };
        if (repeat !== "none")
            newNote.repeat = repeat;
        if (time !== "")
            newNote.time = time;
        root.notes = root.notes.concat([newNote]);
        save();
    }

    // Once, weekly, monthly, yearly, once
    function cycleRepeat(id: real): void {
        root.notes = root.notes.map(n => {
            if (n.id !== id)
                return n;
            const next = root.repeats[(root.repeats.indexOf(root.repeatOf(n)) + 1) % root.repeats.length];
            const changed = Object.assign({}, n, { yearly: next === "yearly" });
            if (next === "none")
                delete changed.repeat;
            else
                changed.repeat = next;
            return changed;
        });
        save();
    }

    function removeNote(id: real): void {
        root.notes = root.notes.filter(n => n.id !== id);
        save();
    }
}
