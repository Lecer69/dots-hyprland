import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.settings.data

// Hyprland layer blur: switches the rules from rules.lua and applies the Blur settings at runtime
Scope {
    id: root

    // One hyprctl at a time, so toggles stay in order
    property bool _again: false

    function _panelBlur(): bool {
        const g = SettingsData.s.general;
        return !(g.panelWallpaper ?? false) && (g.panelTransparency ?? false)
            && (g.panelTransparencyPercent ?? 20) > 0 && (g.panelBlur ?? false);
    }

    function _bool(value): string {
        return value ? "true" : "false";
    }

    function _num(value, fallback): string {
        return String(Number(value ?? fallback));
    }

    function _code(): string {
        const b = SettingsData.s.blur ?? {};
        const pill = SettingsData.s.bar.pillBlur ?? false;
        const panel = root._panelBlur();
        const active = pill || panel;
        const fields = 'size = ' + Math.round(Number(b.size ?? 8)) + ', '
            + 'passes = ' + Math.round(Number(b.passes ?? 1)) + ', '
            + 'noise = ' + root._num(b.noise, 0.01) + ', '
            + 'contrast = ' + root._num(b.contrast, 0.89) + ', '
            + 'brightness = ' + root._num(b.brightness, 1) + ', '
            + 'vibrancy = ' + root._num(b.vibrancy, 0.17) + ', '
            + 'vibrancy_darkness = ' + root._num(b.vibrancyDarkness, 0) + ', '
            + 'xray = ' + root._bool(b.xray ?? false) + ', '
            + 'special = ' + root._bool(b.special ?? false) + ', '
            + 'new_optimizations = ' + root._bool(b.newOptimizations ?? true) + ', '
            + 'popups = ' + root._bool(b.popups ?? false) + ', '
            + 'popups_ignorealpha = ' + root._num(b.popupsIgnoreAlpha, 0.2) + ', '
            + 'input_methods = ' + root._bool(b.inputMethods ?? false) + ', '
            + 'input_methods_ignorealpha = ' + root._num(b.inputMethodsIgnoreAlpha, 0.2) + ', ';
        const toggle = active
            ? 'if lis_blur_was == nil then lis_blur_was = hl.get_config("decoration.blur.enabled") end '
                + 'hl.config({ decoration = { blur = { enabled = true, ' + fields + '} } })'
            : 'local was = lis_blur_was if was == nil then was = hl.get_config("decoration.blur.enabled") end '
                + 'hl.config({ decoration = { blur = { enabled = was, ' + fields + '} } }) '
                + 'lis_blur_was = nil';
        return 'local function set(rules, on) if rules ~= nil then for _, rule in ipairs(rules) do rule:set_enabled(on) end end end '
            + 'set(lis_blur_pill_rules, ' + root._bool(pill) + ') '
            + 'set(lis_blur_panel_rules, ' + root._bool(panel) + ') '
            + toggle;
    }

    function apply(): void {
        if (runner.running) {
            root._again = true;
            return;
        }
        runner.command = ["hyprctl", "eval", root._code()];
        runner.running = true;
    }

    Component.onCompleted: apply()

    Process {
        id: runner

        onExited: {
            if (!root._again) return;
            root._again = false;
            root.apply();
        }
    }

    Connections {
        target: SettingsData.s.bar

        function onPillBlurChanged() { root.apply(); }
    }

    Connections {
        target: SettingsData.s.general

        function onPanelWallpaperChanged() { root.apply(); }
        function onPanelTransparencyChanged() { root.apply(); }
        function onPanelTransparencyPercentChanged() { root.apply(); }
        function onPanelBlurChanged() { root.apply(); }
    }

    Connections {
        target: SettingsData.s.blur

        function onSizeChanged() { root.apply(); }
        function onPassesChanged() { root.apply(); }
        function onNoiseChanged() { root.apply(); }
        function onContrastChanged() { root.apply(); }
        function onBrightnessChanged() { root.apply(); }
        function onVibrancyChanged() { root.apply(); }
        function onVibrancyDarknessChanged() { root.apply(); }
        function onXrayChanged() { root.apply(); }
        function onSpecialChanged() { root.apply(); }
        function onNewOptimizationsChanged() { root.apply(); }
        function onPopupsChanged() { root.apply(); }
        function onPopupsIgnoreAlphaChanged() { root.apply(); }
        function onInputMethodsChanged() { root.apply(); }
        function onInputMethodsIgnoreAlphaChanged() { root.apply(); }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "configreloaded") root.apply();
        }
    }
}
