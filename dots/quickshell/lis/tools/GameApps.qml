pragma Singleton

import QtQuick
import Quickshell
import qs.settings.data

// Whether a window's app id counts as one of the games in Settings
Singleton {
    id: root

    function isGame(appId: string): bool {
        if (!appId)
            return false;
        const id = appId.toLowerCase();
        return SettingsData.s.gaming.appIds.some(n => id.includes(n.toLowerCase()));
    }
}
