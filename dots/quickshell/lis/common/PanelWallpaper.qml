pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.settings.data

// The image behind every panel, and its file chooser
Singleton {
    id: root

    readonly property var general: SettingsData.s.general
    readonly property bool enabled: root.general.panelWallpaper ?? false
    // "" follows each screen's wallpaper
    readonly property string image: root.general.panelWallpaperImage ?? ""
    readonly property real dim: root.general.panelWallpaperDim ?? 0.75
    readonly property bool blur: root.general.panelWallpaperBlur ?? false
    readonly property int blurRadius: root.general.panelWallpaperBlurRadius ?? 24
    readonly property bool picking: picker.running

    function pick(): void {
        picker.running = true;
    }

    function url(path: string): string {
        return path !== "" ? "file://" + path.split("/").map(encodeURIComponent).join("/") : "";
    }

    // The same size for every panel on a screen, so they share one decoded copy
    function sizeFor(screen: var): size {
        return screen ? Qt.size(screen.width, screen.height) : Qt.size(0, 0);
    }

    Process {
        id: picker

        command: ["python3", Quickshell.shellPath("scripts/pick-image.py"), "Choose the panel wallpaper"]
        stdout: StdioCollector {
            id: picked
        }
        onExited: code => {
            if (code === 0 && picked.text.trim() !== "")
                SettingsData.s.general.panelWallpaperImage = picked.text.trim();
        }
    }
}
