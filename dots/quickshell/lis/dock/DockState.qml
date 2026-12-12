pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.settings.data

Singleton {
    id: root

    readonly property var _model: root._buildApps()
    readonly property var apps: _model.apps
    readonly property int pinnedCount: _model.pinnedCount

    function _buildApps(): var {
        const groups = ({})
        for (const toplevel of ToplevelManager.toplevels.values) {
            const appId = toplevel.appId
            if (!appId)
                continue
            const key = appId.toLowerCase()
            if (!groups[key])
                groups[key] = { appId: appId, toplevels: [] }
            groups[key].toplevels.push(toplevel)
        }

        const apps = []
        const seen = ({})
        for (const id of SettingsData.s.dock.pinnedApps ?? []) {
            if (typeof id !== "string" || id.length === 0)
                continue
            const key = id.toLowerCase()
            if (seen[key])
                continue
            seen[key] = true
            const group = groups[key]
            apps.push({ appId: group?.appId ?? id, pinned: true, toplevels: group?.toplevels ?? [] })
        }

        const pinnedCount = apps.length
        const running = Object.keys(groups).filter(key => !seen[key]).sort()
        for (const key of running)
            apps.push({ appId: groups[key].appId, pinned: false, toplevels: groups[key].toplevels })

        return { apps: apps, pinnedCount: pinnedCount }
    }

    function launch(appId): void {
        const entry = DesktopEntries.heuristicLookup(appId)
        if (entry)
            entry.execute()
        else
            Quickshell.execDetached([appId])
    }

    function togglePin(appId): void {
        if (!appId)
            return

        const pinned = SettingsData.s.dock.pinnedApps ?? []
        const key = appId.toLowerCase()
        const index = pinned.findIndex(id => id.toLowerCase() === key)
        if (index >= 0) {
            SettingsData.s.dock.pinnedApps = pinned.slice(0, index).concat(pinned.slice(index + 1))
            return
        }

        const running = root.apps.find(app => app.appId.toLowerCase() === key)
        const canonical = running?.appId ?? DesktopEntries.heuristicLookup(appId)?.id ?? appId
        SettingsData.s.dock.pinnedApps = pinned.concat([canonical])
    }
}
