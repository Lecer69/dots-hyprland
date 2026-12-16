import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.settings.components
import qs.settings.data
import qs.settings

ScrollView {
    id: root
    clip: true
    contentWidth: availableWidth

    ColumnLayout {
        width: root.availableWidth
        spacing: 0

        Item { height: 16 }
        SectionHeader { title: "Panels" }

        SettingRow {
            label: "Panel Blur"
            description: "Blurs what's behind the transparent panels"
            available: !SettingsData.s.general.panelWallpaper && SettingsData.s.general.panelTransparency
            ToggleSwitch {
                checked: SettingsData.s.general.panelBlur
                onToggled: v => SettingsData.s.general.panelBlur = v
            }
        }
        SettingRow {
            label: "Panel Wallpaper Blur"
            description: "Blurs the image behind panels"
            available: SettingsData.s.general.panelWallpaper
            ToggleSwitch {
                checked: SettingsData.s.general.panelWallpaperBlur
                onToggled: v => SettingsData.s.general.panelWallpaperBlur = v
            }
        }
        SettingRow {
            label: "Wallpaper Blur Strength"
            description: "Strength of the panel wallpaper blur"
            available: SettingsData.s.general.panelWallpaper && SettingsData.s.general.panelWallpaperBlur
            IntSlider {
                from: 1; to: 64; stepSize: 1
                value: SettingsData.s.general.panelWallpaperBlurRadius
                onChanged: v => SettingsData.s.general.panelWallpaperBlurRadius = v
            }
        }

        Item { height: 8 }
        SectionHeader { title: "Bar & Dock" }

        SettingRow {
            label: "Pill Blur"
            description: "Blurs what's behind the bar's pills, the dock and popups"
            ToggleSwitch {
                checked: SettingsData.s.bar.pillBlur
                onToggled: v => SettingsData.s.bar.pillBlur = v
            }
        }

        Item { height: 8 }
        SectionHeader { title: "Hyprland" }

        SettingRow {
            label: "Blur Size"
            description: "Blur radius (8)"
            IntSlider {
                from: 1; to: 30; stepSize: 1
                value: SettingsData.s.blur.size
                onChanged: v => SettingsData.s.blur.size = v
            }
        }
        SettingRow {
            label: "Blur Passes"
            description: "More passes give a smoother blur (1)"
            IntSlider {
                from: 1; to: 8; stepSize: 1
                value: SettingsData.s.blur.passes
                onChanged: v => SettingsData.s.blur.passes = v
            }
        }
        SettingRow {
            label: "Noise"
            description: "Grain added to the blur (0.01)"
            FloatSlider {
                from: 0; to: 0.2; stepSize: 0.005; decimals: 3
                value: SettingsData.s.blur.noise
                onChanged: v => SettingsData.s.blur.noise = v
            }
        }
        SettingRow {
            label: "Contrast"
            description: "Contrast of the blur (0.89)"
            FloatSlider {
                from: 0.5; to: 1.2; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.contrast
                onChanged: v => SettingsData.s.blur.contrast = v
            }
        }
        SettingRow {
            label: "Brightness"
            description: "Brightness of the blur (1.00)"
            FloatSlider {
                from: 0.5; to: 1.5; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.brightness
                onChanged: v => SettingsData.s.blur.brightness = v
            }
        }
        SettingRow {
            label: "Vibrancy"
            description: "Color vibrancy of the blur (0.17)"
            FloatSlider {
                from: 0; to: 1; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.vibrancy
                onChanged: v => SettingsData.s.blur.vibrancy = v
            }
        }
        SettingRow {
            label: "Vibrancy Darkness"
            description: "How dark the vibrancy gets (0.00)"
            FloatSlider {
                from: 0; to: 1; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.vibrancyDarkness
                onChanged: v => SettingsData.s.blur.vibrancyDarkness = v
            }
        }
        SettingRow {
            label: "Xray"
            description: "Shows the blur through translucent windows"
            ToggleSwitch {
                checked: SettingsData.s.blur.xray
                onToggled: v => SettingsData.s.blur.xray = v
            }
        }
        SettingRow {
            label: "Special"
            description: "Hyprland's special blur mode"
            ToggleSwitch {
                checked: SettingsData.s.blur.special
                onToggled: v => SettingsData.s.blur.special = v
            }
        }
        SettingRow {
            label: "New Optimizations"
            description: "Uses Hyprland's newer blur optimizations"
            ToggleSwitch {
                checked: SettingsData.s.blur.newOptimizations
                onToggled: v => SettingsData.s.blur.newOptimizations = v
            }
        }
        SettingRow {
            label: "Blur Popups"
            description: "Blurs behind popups"
            ToggleSwitch {
                checked: SettingsData.s.blur.popups
                onToggled: v => SettingsData.s.blur.popups = v
            }
        }
        SettingRow {
            label: "Popup Ignore Alpha"
            description: "Alpha below which popups are not blurred (0.20)"
            available: SettingsData.s.blur.popups
            FloatSlider {
                from: 0; to: 1; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.popupsIgnoreAlpha
                onChanged: v => SettingsData.s.blur.popupsIgnoreAlpha = v
            }
        }
        SettingRow {
            label: "Input Methods"
            description: "Blurs behind input method popups"
            ToggleSwitch {
                checked: SettingsData.s.blur.inputMethods
                onToggled: v => SettingsData.s.blur.inputMethods = v
            }
        }
        SettingRow {
            label: "Input Method Ignore Alpha"
            description: "Alpha below which input methods are not blurred (0.20)"
            available: SettingsData.s.blur.inputMethods
            FloatSlider {
                from: 0; to: 1; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.inputMethodsIgnoreAlpha
                onChanged: v => SettingsData.s.blur.inputMethodsIgnoreAlpha = v
            }
        }

        Item { height: 16 }
    }
}
