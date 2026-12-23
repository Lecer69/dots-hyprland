pragma Singleton

import QtQuick
import Quickshell
import qs.settings.data

// Colors are written as their dark values; light mode keeps each one's contrast against the panel
Singleton {
    id: root

    readonly property bool light: SettingsData.s.general.lightMode ?? false
    // Game Mode turns off blur, so transparent panels would show the desktop raw
    property bool gameMode: false

    // Over the panel wallpaper or a transparent panel, fills are see-through
    readonly property int panelTransparencyPercent: Math.max(0, Math.min(90, SettingsData.s.general.panelTransparencyPercent ?? 20))
    readonly property bool panelTransparent: !root.gameMode && !(SettingsData.s.general.panelWallpaper ?? false)
        && (SettingsData.s.general.panelTransparency ?? false) && root.panelTransparencyPercent > 0
    readonly property bool clear: (SettingsData.s.general.panelWallpaper ?? false) || root.panelTransparent

    readonly property color panel: adapt("#0f0f0f")
    readonly property color panelSurface: root.panelTransparent
        ? Qt.rgba(root.panel.r, root.panel.g, root.panel.b, 1 - root.panelTransparencyPercent / 100) : root.panel
    readonly property color hover: fill("#161616")
    readonly property color border: fill("#1f1f1f")
    readonly property color text: adapt("#e6e6e6")
    readonly property color textDim: adapt("#6b6b6b")
    // App icons tinted to one grey; a dark one would turn them into blobs
    readonly property color appIconTint: light ? "#555555" : "#e8e8e8"

    readonly property real _darkPanel: _luminance(Qt.color("#0f0f0f"))
    readonly property real _lightPanel: _luminance(Qt.color("#f5f5f5"))

    // A grey for a surface on a panel: as it is, or a veil over the panel wallpaper that's as bright over the panel color
    function fill(value): color {
        const c = Qt.color(value);
        if (!root.clear || c.a < 1 || Math.max(c.r, c.g, c.b) - Math.min(c.r, c.g, c.b) > 0.04)
            return root.adapt(value);
        const base = Qt.color("#0f0f0f");
        if (root.light) {
            const target = root.adapt(value);
            const panel = Qt.color("#f5f5f5");
            return Qt.rgba(0, 0, 0, Math.max(0, Math.min(1, 1 - target.r / panel.r)));
        }
        return Qt.rgba(1, 1, 1, Math.max(0, Math.min(1, (c.r - base.r) / (1 - base.r))));
    }

    function _luminance(c: color): real {
        const f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
    }

    function adapt(value): color {
        const c = Qt.color(value);
        if (!root.light)
            return c;

        const y = root._luminance(c);
        const above = y >= root._darkPanel;
        let ratio = above ? (y + 0.05) / (root._darkPanel + 0.05) : (root._darkPanel + 0.05) / (y + 0.05);
        // A strong color turns muddy at text contrast
        if (Math.max(c.r, c.g, c.b) - Math.min(c.r, c.g, c.b) > 0.2)
            ratio = Math.min(ratio, 4.5);
        const target = above ? (root._lightPanel + 0.05) / ratio - 0.05 : Math.min(1, (root._lightPanel + 0.05) * ratio - 0.05);

        // Same hue and saturation, lightness searched for the target luminance
        const hue = Math.max(0, c.hslHue);
        let lo = 0, hi = 1, out = c;
        for (let i = 0; i < 16; i++) {
            const l = (lo + hi) / 2;
            out = Qt.hsla(hue, c.hslSaturation, l, c.a);
            if (root._luminance(out) < target)
                lo = l;
            else
                hi = l;
        }
        return out;
    }
}
