pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.settings.data

QtObject {
    id: root

    // Newest first: { uid, appName, summary, body, appIcon, image, timestamp, transient, unread }
    property var entries: []
    property int unread: 0

    function _countUnread(): int {
        let count = 0;
        for (const entry of root.entries) {
            if (entry.unread)
                count++;
        }
        return count;
    }

    // By app, the most recent first: { appName, appIcon, entries }
    readonly property var groups: {
        const byApp = {}
        const out = []
        for (const e of root.entries) {
            const name = e.appName ?? ""
            let group = byApp[name]
            if (!group) {
                group = byApp[name] = { appName: name, appIcon: e.appIcon ?? "", entries: [] }
                out.push(group)
            }
            group.entries.push(e)
        }
        return out
    }

    // Older entries drop off past this
    readonly property int maxEntries: 100
    readonly property int maxBody: 1000
    readonly property bool keep: SettingsData.s.general.keepNotificationHistory

    property bool _loaded: false
    property int _nextUid: 1

    function add(entry): void {
        entry.uid = root._nextUid++
        entry.body = (entry.body ?? "").slice(0, root.maxBody)
        entry.unread = true
        root.entries = [entry].concat(root.entries).slice(0, root.maxEntries)
        root.unread = root._countUnread()
        Qt.callLater(root._save)
    }

    function markRead(): void {
        if (root.unread === 0)
            return;
        root.entries = root.entries.map(e => e.unread ? Object.assign({}, e, { unread: false }) : e)
        root.unread = 0
    }

    function remove(uid: int): void {
        root.entries = root.entries.filter(e => e.uid !== uid)
        root.unread = root._countUnread()
        Qt.callLater(root._save)
    }

    function clearApp(appName: string): void {
        root.entries = root.entries.filter(e => (e.appName ?? "") !== appName)
        root.unread = root._countUnread()
        Qt.callLater(root._save)
    }

    function clear(): void {
        root.entries = []
        root.unread = 0
        Qt.callLater(root._save)
    }

    function countSince(time: real): int {
        return root.entries.filter(e => e.timestamp >= time).length
    }

    function _save(): void {
        // Never overwrite a file that hasn't been read
        if (!root.keep || !root._loaded) return

        const saved = root.entries.filter(e => !e.transient).map(e => ({
            appName: e.appName,
            summary: e.summary,
            body: e.body,
            appIcon: e.appIcon,
            image: e.image,
            timestamp: e.timestamp
        }))
        root._store.setText(JSON.stringify(saved))
    }

    function _load(text: string): void {
        try {
            const saved = JSON.parse(text)
            if (root.keep && Array.isArray(saved)) {
                // Behind anything that arrived while reading
                const older = saved.slice(0, root.maxEntries - root.entries.length)
                    .map(e => Object.assign({ transient: false }, e, { uid: root._nextUid++ }))
                root.entries = root.entries.concat(older)
            }
        } catch (e) {
            console.warn("[notifications] can't parse the saved history:", e)
        }
        root._loaded = true
    }

    // Turning it off takes the text off the disk too
    onKeepChanged: {
        if (root.keep) root._save()
        else root._store.setText("[]")
    }

    // Not in ~/.config/lis, as that goes into .lisc exports
    property FileView _store: FileView {
        path: Quickshell.env("HOME") + "/.local/state/lis/notifications.json"
        blockWrites: true
        printErrors: false

        onLoaded: root._load(text())
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) root._load("[]")
            else console.warn("[notifications] can't read the saved history:", FileViewError.toString(error))
        }
    }
}
