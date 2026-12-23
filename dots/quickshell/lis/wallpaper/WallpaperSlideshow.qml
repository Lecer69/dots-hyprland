import QtQuick
import Quickshell
import qs.settings.data
import qs.tools

// Applies a random preset on a timer, paused while a fullscreen window is active
Scope {
    id: root

    readonly property var settings: SettingsData.s.wallpaper ?? ({})
    readonly property bool enabled: root.settings.slideshowEnabled ?? false
    readonly property int minutes: Math.max(1, root.settings.slideshowMinutes ?? 15)
    readonly property var titles: root.settings.slideshowPresets ?? []

    function fullscreenActive(): bool {
        const list = HyprlandData.windowList ?? [];
        for (let i = 0; i < list.length; i++) {
            if (((list[i].fullscreen ?? 0) & 2) !== 0)
                return true;
        }
        return false;
    }

    function tick(): void {
        if (!root.enabled || WallpaperService.browsing)
            return;
        if (root.fullscreenActive())
            return;
        WallpaperService.applyPresetList(root.titles, true);
    }

    Timer {
        id: timer

        interval: root.minutes * 60000
        repeat: true
        running: root.enabled && !WallpaperService.browsing
        onTriggered: root.tick()
    }

    Connections {
        target: WallpaperService

        function onWallpapersChanged() {
            if (timer.running)
                timer.restart();
        }
    }
}
