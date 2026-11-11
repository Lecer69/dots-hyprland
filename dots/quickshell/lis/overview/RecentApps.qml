pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Desktop entry ids of the apps last opened from the launcher, newest first
Singleton {
    id: root

    readonly property int limit: 5
    property var ids: []
    property bool _loaded: false

    function entries(idList) {
        const apps = DesktopEntries.applications?.values ?? []
        return idList.map(id => apps.find(e => e.id === id)).filter(e => e !== undefined)
    }

    function record(entry) {
        const id = entry?.id ?? ""
        if (id === "" || !root._loaded) return
        root.ids = [id, ...root.ids.filter(i => i !== id)].slice(0, root.limit)
        store.setText(JSON.stringify(root.ids))
    }

    function _load(text) {
        try {
            const parsed = JSON.parse(text)
            root.ids = Array.isArray(parsed) ? parsed.filter(i => typeof i === "string").slice(0, root.limit) : []
        } catch (e) {
            root.ids = []
        }
        root._loaded = true
    }

    FileView {
        id: store

        path: Quickshell.env("HOME") + "/.config/lis/recent-apps.json"
        blockWrites: true
        printErrors: false

        onLoaded: root._load(text())
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) root._load("[]")
            else console.warn("[launcher] can't read recent-apps.json:", FileViewError.toString(error))
        }
    }
}
