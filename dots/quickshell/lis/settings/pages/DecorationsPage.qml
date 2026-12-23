import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.settings.components
import qs.settings.data
import qs.settings
import qs.common

ScrollView {
    id: root
    clip: true
    contentWidth: availableWidth

    readonly property var glassVariants: ["aurora", "drops", "heat_shimmer", "prism"]
    readonly property string blurVariant: SettingsData.s.blur.variant ?? "kawase"
    readonly property bool glassAvailable: root.glassVariants.includes(root.blurVariant)
    readonly property var cursorThemes: {
        const themes = CursorService.themes ?? [];
        const current = SettingsData.s.cursor?.theme ?? "";
        return current !== "" && !themes.includes(current) ? [current, ...themes] : themes;
    }
    readonly property var cursorSizes: {
        const current = String(SettingsData.s.cursor?.size ?? 24);
        const sizes = ["24", "32", "48", "64"];
        return sizes.includes(current) ? sizes : [current, ...sizes];
    }
    readonly property var variantNotes: ({
        kawase: "default smooth blur",
        acrylic: "similar to liquid glass",
        aurora: "aurora-like light streaks",
        drops: "rain on a window pane",
        fluid_jar: "2D fluid simulation",
        frost: "cracked ice",
        haze: "diffused pearlescent sheen",
        heat_shimmer: "small shimmer with aberration",
        prism: "triangular refraction mask",
        ripple: "ripple on click",
        water: "ripple done with a heightmap"
    })

    ColumnLayout {
        width: root.availableWidth
        spacing: 0

        Item { height: 16 }
        SectionHeader { title: "Cursor" }

        ColumnLayout {
            id: cursorThemeBlock
            property string label: "Cursor Theme"
            property string description: "Xcursor theme used by Hyprland, GTK, Qt and XWayland"

            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                spacing: 2

                Text {
                    text: cursorThemeBlock.label
                    font.pixelSize: 13
                    color: Theme.text
                }
                Text {
                    text: cursorThemeBlock.description
                    font.pixelSize: 12
                    color: Theme.textDim
                }
            }

            ChipSelector {
                Layout.fillWidth: true
                Layout.leftMargin: 6
                Layout.rightMargin: 16
                options: root.cursorThemes
                value: SettingsData.s.cursor.theme
                onSelected: v => SettingsData.s.cursor.theme = v
            }
        }

        SettingRow {
            label: "Refresh Cursor Themes"
            description: "Scan for newly installed cursor packs"
            PanelButton {
                text: CursorService.scanning ? "Scanning…" : "Refresh"
                enabled: !CursorService.scanning
                onClicked: CursorService.refreshThemes()
            }
        }

        SettingRow {
            label: "Cursor Size"
            description: "Pixel size used by the cursor theme (24)"
            ChipSelector {
                options: root.cursorSizes
                value: String(SettingsData.s.cursor.size)
                onSelected: v => SettingsData.s.cursor.size = Number(v)
            }
        }

        Item { height: 8 }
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
        SectionHeader { title: "Window Blur" }

        SettingRow {
            label: "Blur Desktop Apps"
            description: "Uses Hyprland rules to blur and make every desktop app transparent"
            ToggleSwitch {
                checked: SettingsData.s.blur.desktopApps
                onToggled: v => SettingsData.s.blur.desktopApps = v
            }
        }
        SettingRow {
            label: "App Transparency Percentage"
            description: "How much of the desktop shows through desktop apps (8%)"
            available: SettingsData.s.blur.desktopApps
            IntSlider {
                from: 0; to: 90; stepSize: 1; suffix: "%"
                value: SettingsData.s.blur.desktopAppTransparencyPercent
                onChanged: v => SettingsData.s.blur.desktopAppTransparencyPercent = v
            }
        }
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

        Item { height: 8 }
        SectionHeader { title: "Blur Variant" }

        ColumnLayout {
            id: variantBlock
            property string label: "Blur Variant"
            property string description: "Hyprland's blur pattern: " + (root.variantNotes[root.blurVariant] ?? "")

            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                spacing: 2

                Text {
                    text: variantBlock.label
                    font.pixelSize: 13
                    color: Theme.text
                }
                Text {
                    text: variantBlock.description
                    font.pixelSize: 12
                    color: Theme.textDim
                }
            }

            ChipSelector {
                Layout.fillWidth: true
                Layout.leftMargin: 6
                Layout.rightMargin: 16
                options: ["kawase", "acrylic", "aurora", "drops", "fluid_jar", "frost", "haze", "heat_shimmer", "prism", "ripple", "water"]
                value: root.blurVariant
                onSelected: v => SettingsData.s.blur.variant = v
            }
        }

        SettingRow {
            label: "Acrylic Aberration"
            description: "Chromatic separation in the acrylic lens (0.025)"
            available: root.blurVariant === "acrylic"
            FloatSlider {
                from: 0; to: 0.25; stepSize: 0.005; decimals: 3
                value: SettingsData.s.blur.acrylicAberration
                onChanged: v => SettingsData.s.blur.acrylicAberration = v
            }
        }
        SettingRow {
            label: "Acrylic Bulb"
            description: "Width of the curved acrylic edge (48 px)"
            available: root.blurVariant === "acrylic"
            FloatSlider {
                from: 4; to: 256; stepSize: 1; decimals: 0
                value: SettingsData.s.blur.acrylicBulb
                onChanged: v => SettingsData.s.blur.acrylicBulb = v
            }
        }
        SettingRow {
            label: "Acrylic Clarity"
            description: "Sharp backdrop passing through the lens (0.82)"
            available: root.blurVariant === "acrylic"
            FloatSlider {
                from: 0; to: 1; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.acrylicClarity
                onChanged: v => SettingsData.s.blur.acrylicClarity = v
            }
        }
        SettingRow {
            label: "Acrylic Refraction"
            description: "Maximum acrylic lens displacement (24 px)"
            available: root.blurVariant === "acrylic"
            FloatSlider {
                from: 0; to: 48; stepSize: 0.5; decimals: 1
                value: SettingsData.s.blur.acrylicRefraction
                onChanged: v => SettingsData.s.blur.acrylicRefraction = v
            }
        }
        SettingRow {
            label: "Acrylic Tint"
            description: "Tint color; alpha controls absorption"
            available: root.blurVariant === "acrylic"
            ColorPicker {
                value: SettingsData.s.blur.acrylicTint
                defaultValue: "#14EEF5FF"
                onSelected: v => SettingsData.s.blur.acrylicTint = v
            }
        }
        SettingRow {
            label: "Aurora Color 1"
            description: "First curtain color; alpha controls contribution"
            available: root.blurVariant === "aurora"
            ColorPicker {
                value: SettingsData.s.blur.auroraColor1
                defaultValue: "#29F0A0FF"
                onSelected: v => SettingsData.s.blur.auroraColor1 = v
            }
        }
        SettingRow {
            label: "Aurora Color 2"
            description: "Second curtain color; alpha controls contribution"
            available: root.blurVariant === "aurora"
            ColorPicker {
                value: SettingsData.s.blur.auroraColor2
                defaultValue: "#7A4DFFFF"
                onSelected: v => SettingsData.s.blur.auroraColor2 = v
            }
        }
        SettingRow {
            label: "Aurora Intensity"
            description: "Strength of the aurora color (0.35)"
            available: root.blurVariant === "aurora"
            FloatSlider {
                from: 0; to: 1; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.auroraIntensity
                onChanged: v => SettingsData.s.blur.auroraIntensity = v
            }
        }
        SettingRow {
            label: "Aurora Speed"
            description: "Animation speed, 0 freezes it (1.0)"
            available: root.blurVariant === "aurora"
            FloatSlider {
                from: 0; to: 10; stepSize: 0.1; decimals: 1
                value: SettingsData.s.blur.auroraSpeed
                onChanged: v => SettingsData.s.blur.auroraSpeed = v
            }
        }
        SettingRow {
            label: "Drops Speed"
            description: "Animation speed, 0 disables it (3.0)"
            available: root.blurVariant === "drops"
            FloatSlider {
                from: 0; to: 10; stepSize: 0.1; decimals: 1
                value: SettingsData.s.blur.dropsSpeed
                onChanged: v => SettingsData.s.blur.dropsSpeed = v
            }
        }
        SettingRow {
            label: "Fluid Jar Color"
            description: "Color of the fluid"
            available: root.blurVariant === "fluid_jar"
            ColorPicker {
                value: SettingsData.s.blur.fluidJarColor
                defaultValue: "#CC3399FF"
                onSelected: v => SettingsData.s.blur.fluidJarColor = v
            }
        }
        SettingRow {
            label: "Fluid Jar Distortion"
            description: "Refraction distortion multiplier (8.0)"
            available: root.blurVariant === "fluid_jar"
            FloatSlider {
                from: 0; to: 10; stepSize: 0.1; decimals: 1
                value: SettingsData.s.blur.fluidJarDistortion
                onChanged: v => SettingsData.s.blur.fluidJarDistortion = v
            }
        }
        SettingRow {
            label: "Fluid Jar Fill Amount"
            description: "Fill level of the fluid (0.50)"
            available: root.blurVariant === "fluid_jar"
            FloatSlider {
                from: 0; to: 1; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.fluidJarFillAmount
                onChanged: v => SettingsData.s.blur.fluidJarFillAmount = v
            }
        }
        SettingRow {
            label: "Fluid Jar Mass"
            description: "Inertial mass of the fluid (1.4)"
            available: root.blurVariant === "fluid_jar"
            FloatSlider {
                from: 0.1; to: 10; stepSize: 0.1; decimals: 1
                value: SettingsData.s.blur.fluidJarMass
                onChanged: v => SettingsData.s.blur.fluidJarMass = v
            }
        }
        SettingRow {
            label: "Fluid Jar Precision"
            description: "Simulation precision; 4x is expensive (2.0)"
            available: root.blurVariant === "fluid_jar"
            FloatSlider {
                from: 0.5; to: 8; stepSize: 0.5; decimals: 1
                value: SettingsData.s.blur.fluidJarPrecision
                onChanged: v => SettingsData.s.blur.fluidJarPrecision = v
            }
        }
        SettingRow {
            label: "Fluid Jar Speed"
            description: "Animation speed (3.7)"
            available: root.blurVariant === "fluid_jar"
            FloatSlider {
                from: 0; to: 10; stepSize: 0.1; decimals: 1
                value: SettingsData.s.blur.fluidJarSpeed
                onChanged: v => SettingsData.s.blur.fluidJarSpeed = v
            }
        }
        SettingRow {
            label: "Fluid Jar Turbulence"
            description: "Interior fluid turbulence (1.2)"
            available: root.blurVariant === "fluid_jar"
            FloatSlider {
                from: 0; to: 5; stepSize: 0.1; decimals: 1
                value: SettingsData.s.blur.fluidJarTurbulence
                onChanged: v => SettingsData.s.blur.fluidJarTurbulence = v
            }
        }
        SettingRow {
            label: "Glass Refraction"
            description: "Maximum glass refraction displacement (20 px)"
            available: root.glassAvailable
            FloatSlider {
                from: 0; to: 20; stepSize: 0.5; decimals: 1
                value: SettingsData.s.blur.glassRefraction
                onChanged: v => SettingsData.s.blur.glassRefraction = v
            }
        }
        SettingRow {
            label: "Glass Roughness"
            description: "Strength of the glass relief shading (1.00)"
            available: root.glassAvailable
            FloatSlider {
                from: 0; to: 1; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.glassRoughness
                onChanged: v => SettingsData.s.blur.glassRoughness = v
            }
        }
        SettingRow {
            label: "Glass Size"
            description: "Pattern size for the glass (40 px)"
            available: root.glassAvailable
            FloatSlider {
                from: 4; to: 512; stepSize: 1; decimals: 0
                value: SettingsData.s.blur.glassSize
                onChanged: v => SettingsData.s.blur.glassSize = v
            }
        }
        SettingRow {
            label: "Haze Intensity"
            description: "Strength of the pearlescent sheen (0.35)"
            available: root.blurVariant === "haze"
            FloatSlider {
                from: 0; to: 1; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.hazeIntensity
                onChanged: v => SettingsData.s.blur.hazeIntensity = v
            }
        }
        SettingRow {
            label: "Haze Iridescence"
            description: "Strength of the pearlescent color shift (0.70)"
            available: root.blurVariant === "haze"
            FloatSlider {
                from: 0; to: 1; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.hazeIridescence
                onChanged: v => SettingsData.s.blur.hazeIridescence = v
            }
        }
        SettingRow {
            label: "Heat Shimmer Speed"
            description: "Animation speed, 0 disables it (1.0)"
            available: root.blurVariant === "heat_shimmer"
            FloatSlider {
                from: 0; to: 10; stepSize: 0.1; decimals: 1
                value: SettingsData.s.blur.heatShimmerSpeed
                onChanged: v => SettingsData.s.blur.heatShimmerSpeed = v
            }
        }
        SettingRow {
            label: "Ripple Duration"
            description: "Duration of click ripples (0.45 s)"
            available: root.blurVariant === "ripple"
            FloatSlider {
                from: 0.05; to: 5; stepSize: 0.05; decimals: 2
                value: SettingsData.s.blur.rippleDuration
                onChanged: v => SettingsData.s.blur.rippleDuration = v
            }
        }
        SettingRow {
            label: "Ripple Radius"
            description: "Maximum radius of click ripples (400 px)"
            available: root.blurVariant === "ripple"
            FloatSlider {
                from: 1; to: 1000; stepSize: 1; decimals: 0
                value: SettingsData.s.blur.rippleRadius
                onChanged: v => SettingsData.s.blur.rippleRadius = v
            }
        }
        SettingRow {
            label: "Ripple Strength"
            description: "Maximum refraction displacement (30 px)"
            available: root.blurVariant === "ripple"
            FloatSlider {
                from: 0; to: 32; stepSize: 0.5; decimals: 1
                value: SettingsData.s.blur.rippleStrength
                onChanged: v => SettingsData.s.blur.rippleStrength = v
            }
        }
        SettingRow {
            label: "Ripple Width"
            description: "Width of click ripple waves (32 px)"
            available: root.blurVariant === "ripple"
            FloatSlider {
                from: 1; to: 200; stepSize: 1; decimals: 0
                value: SettingsData.s.blur.rippleWidth
                onChanged: v => SettingsData.s.blur.rippleWidth = v
            }
        }
        SettingRow {
            label: "Water Damping"
            description: "Decay damping of the water effect (0.95)"
            available: root.blurVariant === "water"
            FloatSlider {
                from: 0; to: 1; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.waterDamping
                onChanged: v => SettingsData.s.blur.waterDamping = v
            }
        }
        SettingRow {
            label: "Water Duration"
            description: "Maximum animation duration (12.0 s)"
            available: root.blurVariant === "water"
            FloatSlider {
                from: 0.5; to: 60; stepSize: 0.5; decimals: 1
                value: SettingsData.s.blur.waterDuration
                onChanged: v => SettingsData.s.blur.waterDuration = v
            }
        }
        SettingRow {
            label: "Water Radius"
            description: "Pointer radius for the water effect (20 px)"
            available: root.blurVariant === "water"
            FloatSlider {
                from: 1; to: 1000; stepSize: 1; decimals: 0
                value: SettingsData.s.blur.waterRadius
                onChanged: v => SettingsData.s.blur.waterRadius = v
            }
        }
        SettingRow {
            label: "Water Speed"
            description: "Propagation speed (0.76)"
            available: root.blurVariant === "water"
            FloatSlider {
                from: 0; to: 10; stepSize: 0.01; decimals: 2
                value: SettingsData.s.blur.waterSpeed
                onChanged: v => SettingsData.s.blur.waterSpeed = v
            }
        }
        SettingRow {
            label: "Water Strength"
            description: "Maximum displacement and injection strength (32 px)"
            available: root.blurVariant === "water"
            FloatSlider {
                from: 0; to: 32; stepSize: 0.5; decimals: 1
                value: SettingsData.s.blur.waterStrength
                onChanged: v => SettingsData.s.blur.waterStrength = v
            }
        }

        Item { height: 8 }
        SectionHeader { title: "Shadow" }

        SettingRow {
            label: "Shadow"
            description: "Draws a shadow around windows"
            ToggleSwitch {
                checked: SettingsData.s.shadow.enabled
                onToggled: v => SettingsData.s.shadow.enabled = v
            }
        }
        SettingRow {
            label: "Shadow Range"
            description: "Size of the shadow (8 px)"
            available: SettingsData.s.shadow.enabled
            IntSlider {
                from: 0; to: 100; stepSize: 1; suffix: "px"
                value: SettingsData.s.shadow.range
                onChanged: v => SettingsData.s.shadow.range = v
            }
        }
        SettingRow {
            label: "Shadow Render Power"
            description: "Falloff steepness, higher falls off faster (4)"
            available: SettingsData.s.shadow.enabled
            IntSlider {
                from: 1; to: 4; stepSize: 1
                value: SettingsData.s.shadow.renderPower
                onChanged: v => SettingsData.s.shadow.renderPower = v
            }
        }
        SettingRow {
            label: "Shadow Offset X"
            description: "Horizontal offset of the shadow (0 px)"
            available: SettingsData.s.shadow.enabled
            IntSlider {
                from: -100; to: 100; stepSize: 1; suffix: "px"
                value: SettingsData.s.shadow.offsetX
                onChanged: v => SettingsData.s.shadow.offsetX = v
            }
        }
        SettingRow {
            label: "Shadow Offset Y"
            description: "Vertical offset of the shadow (0 px)"
            available: SettingsData.s.shadow.enabled
            IntSlider {
                from: -100; to: 100; stepSize: 1; suffix: "px"
                value: SettingsData.s.shadow.offsetY
                onChanged: v => SettingsData.s.shadow.offsetY = v
            }
        }
        SettingRow {
            label: "Shadow Color"
            description: "Color of the active window's shadow"
            available: SettingsData.s.shadow.enabled
            ColorPicker {
                value: SettingsData.s.shadow.color
                defaultValue: "#BF050505"
                onSelected: v => SettingsData.s.shadow.color = v
            }
        }
        SettingRow {
            label: "Inactive Shadow Color"
            description: "Color of the shadow on inactive windows"
            available: SettingsData.s.shadow.enabled
            ColorPicker {
                value: SettingsData.s.shadow.colorInactive
                defaultValue: "#BF050505"
                onSelected: v => SettingsData.s.shadow.colorInactive = v
            }
        }
        SettingRow {
            label: "Shadow Scale"
            description: "Scale of the shadow (1.00)"
            available: SettingsData.s.shadow.enabled
            FloatSlider {
                from: 0.01; to: 2; stepSize: 0.01; decimals: 2
                value: SettingsData.s.shadow.scale
                onChanged: v => SettingsData.s.shadow.scale = v
            }
        }
        SettingRow {
            label: "Sharp Shadow"
            description: "Sharp edges instead of a soft falloff"
            available: SettingsData.s.shadow.enabled
            ToggleSwitch {
                checked: SettingsData.s.shadow.sharp
                onToggled: v => SettingsData.s.shadow.sharp = v
            }
        }

        Item { height: 8 }
        SectionHeader { title: "Glow" }

        SettingRow {
            label: "Glow"
            description: "Draws an inner glow around windows"
            ToggleSwitch {
                checked: SettingsData.s.glow.enabled
                onToggled: v => SettingsData.s.glow.enabled = v
            }
        }
        SettingRow {
            label: "Glow Range"
            description: "Size of the glow (10 px)"
            available: SettingsData.s.glow.enabled
            IntSlider {
                from: 0; to: 100; stepSize: 1; suffix: "px"
                value: SettingsData.s.glow.range
                onChanged: v => SettingsData.s.glow.range = v
            }
        }
        SettingRow {
            label: "Glow Render Power"
            description: "Falloff steepness, higher falls off faster (3)"
            available: SettingsData.s.glow.enabled
            IntSlider {
                from: 1; to: 4; stepSize: 1
                value: SettingsData.s.glow.renderPower
                onChanged: v => SettingsData.s.glow.renderPower = v
            }
        }
        SettingRow {
            label: "Glow Color"
            description: "Color of the active window's glow"
            available: SettingsData.s.glow.enabled
            ColorPicker {
                value: SettingsData.s.glow.color
                defaultValue: "#EE33CCFF"
                onSelected: v => SettingsData.s.glow.color = v
            }
        }
        SettingRow {
            label: "Inactive Glow Color"
            description: "Color of the glow on inactive windows"
            available: SettingsData.s.glow.enabled
            ColorPicker {
                value: SettingsData.s.glow.colorInactive
                defaultValue: "#EE33CCFF"
                onSelected: v => SettingsData.s.glow.colorInactive = v
            }
        }

        Item { height: 8 }
        SectionHeader { title: "Motion Blur" }

        SettingRow {
            label: "Motion Blur"
            description: "Blurs moving and resizing windows"
            ToggleSwitch {
                checked: SettingsData.s.motionBlur.enabled
                onToggled: v => SettingsData.s.motionBlur.enabled = v
            }
        }
        SettingRow {
            label: "Motion Blur Samples"
            description: "Samples rendered, more is clearer (7)"
            available: SettingsData.s.motionBlur.enabled
            IntSlider {
                from: 1; to: 64; stepSize: 1
                value: SettingsData.s.motionBlur.samples
                onChanged: v => SettingsData.s.motionBlur.samples = v
            }
        }

        Item { height: 8 }
        SectionHeader { title: "Wobble" }

        SettingRow {
            label: "Wobble"
            description: "Deforms windows while moving or resizing"
            ToggleSwitch {
                checked: SettingsData.s.wobble.enabled
                onToggled: v => SettingsData.s.wobble.enabled = v
            }
        }
        SettingRow {
            label: "Wobble Mesh"
            description: "Vertices per edge of the wobble mesh (32)"
            available: SettingsData.s.wobble.enabled
            IntSlider {
                from: 2; to: 32; stepSize: 1
                value: SettingsData.s.wobble.mesh
                onChanged: v => SettingsData.s.wobble.mesh = v
            }
        }
        SettingRow {
            label: "Wobble Stiffness"
            description: "Spring stiffness of the wobble (400.0)"
            available: SettingsData.s.wobble.enabled
            FloatSlider {
                from: 0.1; to: 1000; stepSize: 0.1; decimals: 1
                value: SettingsData.s.wobble.stiffness
                onChanged: v => SettingsData.s.wobble.stiffness = v
            }
        }
        SettingRow {
            label: "Wobble Damping"
            description: "Spring damping of the wobble (20.0)"
            available: SettingsData.s.wobble.enabled
            FloatSlider {
                from: 0; to: 1000; stepSize: 0.1; decimals: 1
                value: SettingsData.s.wobble.damping
                onChanged: v => SettingsData.s.wobble.damping = v
            }
        }
        SettingRow {
            label: "Wobble Mass"
            description: "Spring mass of the wobble (0.75)"
            available: SettingsData.s.wobble.enabled
            FloatSlider {
                from: 0.1; to: 1000; stepSize: 0.01; decimals: 2
                value: SettingsData.s.wobble.mass
                onChanged: v => SettingsData.s.wobble.mass = v
            }
        }
        SettingRow {
            label: "Wobble Intensity"
            description: "Deformation impulse multiplier (0.20)"
            available: SettingsData.s.wobble.enabled
            FloatSlider {
                from: 0; to: 2; stepSize: 0.01; decimals: 2
                value: SettingsData.s.wobble.intensity
                onChanged: v => SettingsData.s.wobble.intensity = v
            }
        }
        SettingRow {
            label: "Wobble Value Epsilon"
            description: "Position below which wobble is stable (0.25)"
            available: SettingsData.s.wobble.enabled
            FloatSlider {
                from: 0; to: 100; stepSize: 0.01; decimals: 2
                value: SettingsData.s.wobble.valueEpsilon
                onChanged: v => SettingsData.s.wobble.valueEpsilon = v
            }
        }
        SettingRow {
            label: "Wobble Velocity Epsilon"
            description: "Velocity below which wobble is stable (2.0)"
            available: SettingsData.s.wobble.enabled
            FloatSlider {
                from: 0; to: 1000; stepSize: 0.1; decimals: 1
                value: SettingsData.s.wobble.velocityEpsilon
                onChanged: v => SettingsData.s.wobble.velocityEpsilon = v
            }
        }

        Item { height: 16 }
    }
}
