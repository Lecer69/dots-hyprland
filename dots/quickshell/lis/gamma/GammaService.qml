pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.settings.data

// The one wl-gammactl-rust that holds the screens' gamma: Color Settings' values, adjusted by the night light
Singleton {
    id: root

    property real gamma: 1.0
    property real brightness: 1.0
    property real contrast: 1.0
    property real saturation: 1.0
    property real temperature: 6500

    // { id, name, gamma, brightness, contrast, saturation, temperature }
    property var presets: []
    property bool _loaded: false

    readonly property bool nightLight: SettingsData.s.nightLight.enabled

    function toggleNightLight(): void {
        SettingsData.s.nightLight.enabled = !SettingsData.s.nightLight.enabled;
    }

    // Shifts add up in mireds, so the night light's own value shows when Color Settings is at 6500 K
    function _combinedTemperature(night: real): real {
        const mired = 1e6 / root.temperature + 1e6 / night - 1e6 / 6500;
        return Math.round(Math.max(1700, Math.min(25000, 1e6 / mired)));
    }

    function apply(): void {
        const night = root.nightLight ? SettingsData.s.nightLight : { gamma: 1, brightness: 1, contrast: 1, saturation: 1, temperature: 6500 };
        const values = {
            "-g": (root.gamma * night.gamma).toFixed(2),
            "-b": (root.brightness * night.brightness).toFixed(2),
            "-c": (root.contrast * night.contrast).toFixed(2),
            "-s": (root.saturation * night.saturation).toFixed(2),
            "-t": root._combinedTemperature(night.temperature).toString()
        };
        const flags = Object.keys(values);
        applyProc.running = false;
        // Neutral needs no process, and stopping it restores the screens
        if (flags.every(f => Number(values[f]) === (f === "-t" ? 6500 : 1)))
            return;

        applyProc.command = ["wl-gammactl-rust"].concat(...flags.map(f => [f, values[f]]));
        applyProc.running = true;
    }

    function reset(): void {
        root.gamma = 1.0;
        root.brightness = 1.0;
        root.contrast = 1.0;
        root.saturation = 1.0;
        root.temperature = 6500;
        root.apply();
    }

    function addPreset(name: string): void {
        const trimmed = name.trim();
        if (trimmed.length === 0)
            return;

        const preset = {
            id: Date.now() + Math.floor(Math.random() * 1000),
            name: trimmed,
            gamma: root.gamma,
            brightness: root.brightness,
            contrast: root.contrast,
            saturation: root.saturation,
            temperature: root.temperature
        };
        root.presets = [preset].concat(root.presets);
        root.savePresets();
    }

    function removePreset(id: real): void {
        root.presets = root.presets.filter(p => p.id !== id);
        root.savePresets();
    }

    function applyPreset(id: real): void {
        const preset = root.presets.find(p => p.id === id);
        if (!preset)
            return;

        root.gamma = preset.gamma;
        root.brightness = preset.brightness;
        root.contrast = preset.contrast;
        root.saturation = preset.saturation;
        root.temperature = preset.temperature ?? 6500;
        root.apply();
    }

    function savePresets(): void {
        // Never overwrite a file that hasn't been read
        if (!root._loaded)
            return;

        store.setText(JSON.stringify(root.presets));
    }

    function _load(text: string): void {
        try {
            const parsed = JSON.parse(text);
            root.presets = Array.isArray(parsed) ? parsed : [];
        } catch (e) {
            root.presets = [];
        }
        root._loaded = true;
    }

    // Every value the night light uses; a slider writes each step, so it applies once they settle
    readonly property string _nightValues: {
        const n = SettingsData.s.nightLight;
        return [n.enabled, n.gamma, n.brightness, n.contrast, n.saturation, n.temperature].join();
    }

    on_NightValuesChanged: applyTimer.restart()
    // Not at once: on a reload the old process still holds the screens
    Component.onCompleted: if (root.nightLight) applyTimer.restart()

    Timer {
        id: applyTimer

        interval: 120
        onTriggered: root.apply()
    }

    Process {
        id: applyProc
    }

    // Atomic writes, done before setText returns
    FileView {
        id: store

        path: Quickshell.env("HOME") + "/.config/lis/gamma-presets.json"
        blockWrites: true
        printErrors: false

        onLoaded: root._load(text())
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) root._load("[]");
            else console.warn("[gamma] can't read gamma-presets.json:", FileViewError.toString(error));
        }
    }

    IpcHandler {
        target: "nightlight"

        function toggle(): void {
            root.toggleNightLight();
        }

        function enable(): void {
            SettingsData.s.nightLight.enabled = true;
        }

        function disable(): void {
            SettingsData.s.nightLight.enabled = false;
        }
    }

    GlobalShortcut {
        name: "nightlight"
        description: "Toggles the night light"
        onPressed: root.toggleNightLight()
    }
}
