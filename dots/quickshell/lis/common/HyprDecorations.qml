import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.settings.data

// Hyprland decorations: switches the blur rules from rules.lua and applies the Decoration settings at runtime
Scope {
    id: root

    // One hyprctl at a time, so toggles stay in order
    property bool _again: false

    function _panelBlur(): bool {
        const g = SettingsData.s.general;
        return !Theme.gameMode && !(g.panelWallpaper ?? false) && (g.panelTransparency ?? false)
            && (g.panelTransparencyPercent ?? 20) > 0 && (g.panelBlur ?? false);
    }

    function _bool(value): string {
        return value ? "true" : "false";
    }

    function _num(value, fallback): string {
        return String(Number(value ?? fallback));
    }

    function _color(value, fallback): string {
        let hex = String(value ?? fallback).replace("#", "").trim();
        if (hex.length === 6) hex = "ff" + hex;
        if (!/^[0-9a-fA-F]{8}$/.test(hex))
            hex = String(fallback).replace("#", "");
        return '"0x' + hex.toLowerCase() + '"';
    }

    function _variant(value): string {
        const variants = ["kawase", "acrylic", "aurora", "drops", "fluid_jar", "frost",
            "haze", "heat_shimmer", "prism", "ripple", "water"];
        return variants.includes(value) ? value : "kawase";
    }

    function _code(): string {
        const b = SettingsData.s.blur ?? {};
        const pill = !Theme.gameMode && (SettingsData.s.bar.pillBlur ?? false);
        const panel = root._panelBlur();
        const apps = !Theme.gameMode && (b.desktopApps ?? false);
        const appTransparency = Math.max(0, Math.min(90, Math.round(Number(b.desktopAppTransparencyPercent ?? 8))));
        const active = pill || panel || apps;
        const effects = !Theme.gameMode;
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
            + 'input_methods_ignorealpha = ' + root._num(b.inputMethodsIgnoreAlpha, 0.2) + ', '
            + 'variant = "' + root._variant(b.variant ?? "kawase") + '", '
            + 'acrylic = { aberration = ' + root._num(b.acrylicAberration, 0.025)
            + ', bulb = ' + root._num(b.acrylicBulb, 48)
            + ', clarity = ' + root._num(b.acrylicClarity, 0.82)
            + ', refraction = ' + root._num(b.acrylicRefraction, 24)
            + ', tint = ' + root._color(b.acrylicTint, "#14EEF5FF") + ' }, '
            + 'aurora = { color1 = ' + root._color(b.auroraColor1, "#29F0A0FF")
            + ', color2 = ' + root._color(b.auroraColor2, "#7A4DFFFF")
            + ', intensity = ' + root._num(b.auroraIntensity, 0.35)
            + ', speed = ' + root._num(b.auroraSpeed, 1) + ' }, '
            + 'drops = { speed = ' + root._num(b.dropsSpeed, 3) + ' }, '
            + 'fluid_jar = { color = ' + root._color(b.fluidJarColor, "#CC3399FF")
            + ', distortion = ' + root._num(b.fluidJarDistortion, 8)
            + ', fill_amount = ' + root._num(b.fluidJarFillAmount, 0.5)
            + ', mass = ' + root._num(b.fluidJarMass, 1.4)
            + ', precision = ' + root._num(b.fluidJarPrecision, 2)
            + ', speed = ' + root._num(b.fluidJarSpeed, 3.7)
            + ', turbulence = ' + root._num(b.fluidJarTurbulence, 1.2) + ' }, '
            + 'glass = { refraction = ' + root._num(b.glassRefraction, 20)
            + ', roughness = ' + root._num(b.glassRoughness, 1)
            + ', size = ' + root._num(b.glassSize, 40) + ' }, '
            + 'haze = { intensity = ' + root._num(b.hazeIntensity, 0.35)
            + ', iridescence = ' + root._num(b.hazeIridescence, 0.7) + ' }, '
            + 'heat_shimmer = { speed = ' + root._num(b.heatShimmerSpeed, 1) + ' }, '
            + 'ripple = { duration = ' + root._num(b.rippleDuration, 0.45)
            + ', radius = ' + root._num(b.rippleRadius, 400)
            + ', strength = ' + root._num(b.rippleStrength, 30)
            + ', width = ' + root._num(b.rippleWidth, 32) + ' }, '
            + 'water = { damping = ' + root._num(b.waterDamping, 0.95)
            + ', duration = ' + root._num(b.waterDuration, 12)
            + ', radius = ' + root._num(b.waterRadius, 20)
            + ', speed = ' + root._num(b.waterSpeed, 0.76)
            + ', strength = ' + root._num(b.waterStrength, 32) + ' }, ';
        const sh = SettingsData.s.shadow ?? {};
        const gl = SettingsData.s.glow ?? {};
        const mb = SettingsData.s.motionBlur ?? {};
        const wb = SettingsData.s.wobble ?? {};
        const decorations = 'shadow = { enabled = ' + root._bool(effects && (sh.enabled ?? true))
            + ', range = ' + Math.round(Number(sh.range ?? 8))
            + ', render_power = ' + Math.round(Number(sh.renderPower ?? 4))
            + ', offset = {' + Math.round(Number(sh.offsetX ?? 0)) + ', ' + Math.round(Number(sh.offsetY ?? 0)) + '}'
            + ', color = ' + root._color(sh.color, "#BF050505")
            + ', color_inactive = ' + root._color(sh.colorInactive, "#BF050505")
            + ', scale = ' + root._num(sh.scale, 1)
            + ', sharp = ' + root._bool(sh.sharp ?? false)
            + ' }, '
            + 'glow = { enabled = ' + root._bool(effects && (gl.enabled ?? false))
            + ', range = ' + Math.round(Number(gl.range ?? 10))
            + ', render_power = ' + Math.round(Number(gl.renderPower ?? 3))
            + ', color = ' + root._color(gl.color, "#EE33CCFF")
            + ', color_inactive = ' + root._color(gl.colorInactive, "#EE33CCFF")
            + ' }, '
            + 'motion_blur = { enabled = ' + root._bool(effects && (mb.enabled ?? false))
            + ', samples = ' + Math.round(Number(mb.samples ?? 7))
            + ' }, '
            + 'wobble = { enabled = ' + root._bool(effects && (wb.enabled ?? true))
            + ', mesh = ' + Math.round(Number(wb.mesh ?? 32))
            + ', stiffness = ' + root._num(wb.stiffness, 400)
            + ', damping = ' + root._num(wb.damping, 20)
            + ', mass = ' + root._num(wb.mass, 0.75)
            + ', intensity = ' + root._num(wb.intensity, 0.2)
            + ', value_epsilon = ' + root._num(wb.valueEpsilon, 0.25)
            + ', velocity_epsilon = ' + root._num(wb.velocityEpsilon, 2)
            + ' }';
        const toggle = !effects
            ? 'hl.config({ decoration = { blur = { enabled = false, ' + fields + '}, ' + decorations + ' } })'
            : active
            ? 'if lis_blur_was == nil then lis_blur_was = hl.get_config("decoration.blur.enabled") end '
                + 'hl.config({ decoration = { blur = { enabled = true, ' + fields + '}, ' + decorations + ' } })'
            : 'local was = lis_blur_was if was == nil then was = hl.get_config("decoration.blur.enabled") end '
                + 'hl.config({ decoration = { blur = { enabled = was, ' + fields + '}, ' + decorations + ' } }) '
                + 'lis_blur_was = nil';
        return 'local function set(rules, on) if rules ~= nil then for _, rule in ipairs(rules) do rule:set_enabled(on) end end end '
            + 'set(lis_blur_pill_rules, ' + root._bool(pill) + ') '
            + 'set(lis_blur_panel_rules, ' + root._bool(panel) + ') '
            + 'if lis_blur_app_rules ~= nil then for i, rule in ipairs(lis_blur_app_rules) do '
            + 'local on = ' + root._bool(apps) + ' and i == ' + (appTransparency + 1) + ' '
            + 'if rule:is_enabled() ~= on then rule:set_enabled(on) end end end '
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
        function onVariantChanged() { root.apply(); }
        function onAcrylicAberrationChanged() { root.apply(); }
        function onAcrylicBulbChanged() { root.apply(); }
        function onAcrylicClarityChanged() { root.apply(); }
        function onAcrylicRefractionChanged() { root.apply(); }
        function onAcrylicTintChanged() { root.apply(); }
        function onAuroraColor1Changed() { root.apply(); }
        function onAuroraColor2Changed() { root.apply(); }
        function onAuroraIntensityChanged() { root.apply(); }
        function onAuroraSpeedChanged() { root.apply(); }
        function onDropsSpeedChanged() { root.apply(); }
        function onFluidJarColorChanged() { root.apply(); }
        function onFluidJarDistortionChanged() { root.apply(); }
        function onFluidJarFillAmountChanged() { root.apply(); }
        function onFluidJarMassChanged() { root.apply(); }
        function onFluidJarPrecisionChanged() { root.apply(); }
        function onFluidJarSpeedChanged() { root.apply(); }
        function onFluidJarTurbulenceChanged() { root.apply(); }
        function onGlassRefractionChanged() { root.apply(); }
        function onGlassRoughnessChanged() { root.apply(); }
        function onGlassSizeChanged() { root.apply(); }
        function onHazeIntensityChanged() { root.apply(); }
        function onHazeIridescenceChanged() { root.apply(); }
        function onHeatShimmerSpeedChanged() { root.apply(); }
        function onRippleDurationChanged() { root.apply(); }
        function onRippleRadiusChanged() { root.apply(); }
        function onRippleStrengthChanged() { root.apply(); }
        function onRippleWidthChanged() { root.apply(); }
        function onWaterDampingChanged() { root.apply(); }
        function onWaterDurationChanged() { root.apply(); }
        function onWaterRadiusChanged() { root.apply(); }
        function onWaterSpeedChanged() { root.apply(); }
        function onWaterStrengthChanged() { root.apply(); }
        function onDesktopAppsChanged() { root.apply(); }
        function onDesktopAppTransparencyPercentChanged() { root.apply(); }
    }

    Connections {
        target: SettingsData.s.shadow

        function onEnabledChanged() { root.apply(); }
        function onRangeChanged() { root.apply(); }
        function onRenderPowerChanged() { root.apply(); }
        function onOffsetXChanged() { root.apply(); }
        function onOffsetYChanged() { root.apply(); }
        function onColorChanged() { root.apply(); }
        function onColorInactiveChanged() { root.apply(); }
        function onScaleChanged() { root.apply(); }
        function onSharpChanged() { root.apply(); }
    }

    Connections {
        target: SettingsData.s.glow

        function onEnabledChanged() { root.apply(); }
        function onRangeChanged() { root.apply(); }
        function onRenderPowerChanged() { root.apply(); }
        function onColorChanged() { root.apply(); }
        function onColorInactiveChanged() { root.apply(); }
    }

    Connections {
        target: SettingsData.s.motionBlur

        function onEnabledChanged() { root.apply(); }
        function onSamplesChanged() { root.apply(); }
    }

    Connections {
        target: SettingsData.s.wobble

        function onEnabledChanged() { root.apply(); }
        function onMeshChanged() { root.apply(); }
        function onStiffnessChanged() { root.apply(); }
        function onDampingChanged() { root.apply(); }
        function onMassChanged() { root.apply(); }
        function onIntensityChanged() { root.apply(); }
        function onValueEpsilonChanged() { root.apply(); }
        function onVelocityEpsilonChanged() { root.apply(); }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "configreloaded") root.apply();
        }
    }

    Connections {
        target: Theme

        function onGameModeChanged() { root.apply(); }
    }
}
