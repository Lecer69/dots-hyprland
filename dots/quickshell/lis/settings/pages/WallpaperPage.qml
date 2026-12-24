import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.settings.components
import qs.settings.data
import qs.settings
import qs.common
import qs.wallpaper

ScrollView {
    id: root

    clip: true
    contentWidth: availableWidth

    readonly property var settings: SettingsData.s.wallpaper ?? ({})
    readonly property var presetTitles: WallpaperService.enabledPresets.map(e => e.title)
    readonly property var selectedSlideshow: {
        const list = root.settings.slideshowPresets ?? [];
        if (!Array.isArray(list))
            return [];
        return list;
    }

    function sizeText(bytes: int): string {
        if (bytes >= 1024 * 1024)
            return (bytes / (1024 * 1024)).toFixed(1) + " MB";
        if (bytes >= 1024)
            return Math.round(bytes / 1024) + " KB";
        return bytes + " bytes";
    }

    function slideshowIncluded(title: string): bool {
        const list = root.selectedSlideshow;
        return list.length === 0 || list.includes(title);
    }

    function toggleSlideshow(title: string, on: bool): void {
        const all = root.presetTitles;
        let list = root.selectedSlideshow.slice();
        if (list.length === 0)
            list = all.slice();
        if (on) {
            if (!list.includes(title))
                list.push(title);
        } else {
            list = list.filter(t => t !== title);
        }
        if (list.length === all.length)
            list = [];
        SettingsData.s.wallpaper.slideshowPresets = list;
    }

    ColumnLayout {
        width: root.availableWidth
        spacing: 0

        Item { height: 16 }
        SectionHeader { title: "Carousel" }

        SettingRow {
            label: "Deck Size"
            description: "Height of the cards relative to the screen"
            ChipSelector {
                options: ["small", "medium", "large"]
                labels: ({ small: "S", medium: "M", large: "L" })
                value: root.settings.deckSize ?? "medium"
                onSelected: v => SettingsData.s.wallpaper.deckSize = v
            }
        }
        SettingRow {
            label: "Skew"
            description: "Slant of the cards and slices, as a percent of their height"
            IntSlider {
                from: 0; to: 45; stepSize: 1; suffix: "%"
                value: root.settings.skewPercent ?? 25
                onChanged: v => SettingsData.s.wallpaper.skewPercent = v
            }
        }
        SettingRow {
            label: "Corner Radius"
            IntSlider {
                from: 0; to: 24; stepSize: 1; suffix: "px"
                value: root.settings.cornerRadius ?? 6
                onChanged: v => SettingsData.s.wallpaper.cornerRadius = v
            }
        }
        SettingRow {
            label: "Slices per Side"
            description: "How many neighbor cards can fan out on each side"
            IntSlider {
                from: 1; to: 8; stepSize: 1
                value: root.settings.visibleSlices ?? 6
                onChanged: v => SettingsData.s.wallpaper.visibleSlices = v
            }
        }
        SettingRow {
            label: "Transition"
            IntSlider {
                from: 100; to: 500; stepSize: 25; suffix: " ms"
                value: root.settings.transitionMs ?? 260
                onChanged: v => SettingsData.s.wallpaper.transitionMs = v
            }
        }

        Item { height: 16 }
        SectionHeader { title: "Slideshow" }

        SettingRow {
            label: "Shuffle on a Timer"
            description: "Picks a random preset every so often, paused while fullscreen"
            available: WallpaperService.enabledPresets.length > 0
            ToggleSwitch {
                checked: root.settings.slideshowEnabled ?? false
                onToggled: v => SettingsData.s.wallpaper.slideshowEnabled = v
            }
        }
        SettingRow {
            label: "Interval"
            available: (root.settings.slideshowEnabled ?? false) && WallpaperService.enabledPresets.length > 0
            IntSlider {
                from: 1; to: 120; stepSize: 1; suffix: " min"
                value: root.settings.slideshowMinutes ?? 15
                onChanged: v => SettingsData.s.wallpaper.slideshowMinutes = v
            }
        }
        SettingRow {
            label: "No Presets"
            description: WallpaperService.presets.length > 0
                ? "Enable a preset in the wallpaper selector first"
                : "Create a preset in the wallpaper selector first"
            available: (root.settings.slideshowEnabled ?? false) && WallpaperService.enabledPresets.length === 0
        }

        Repeater {
            model: ScriptModel {
                values: (root.settings.slideshowEnabled ?? false) ? WallpaperService.enabledPresets : []
                objectProp: "path"
            }

            delegate: SettingRow {
                required property var modelData

                label: modelData.title
                description: root.slideshowIncluded(modelData.title) ? "In the slideshow" : "Skipped by the slideshow"
                ToggleSwitch {
                    checked: root.slideshowIncluded(modelData.title)
                    onToggled: v => root.toggleSlideshow(modelData.title, v)
                }
            }
        }

        Item { height: 16 }
        SectionHeader { title: "Library Cleanup" }

        SettingRow {
            label: "Unused Images"
            description: WallpaperService.unusedMedia.length === 0
                ? "Every library image is used by a preset or the current desktop"
                : WallpaperService.unusedMedia.length + " image" + (WallpaperService.unusedMedia.length === 1 ? "" : "s") + " not used by any preset"
        }

        Repeater {
            model: ScriptModel {
                values: WallpaperService.unusedMedia
                objectProp: "path"
            }

            delegate: SettingRow {
                required property var modelData

                label: modelData.title || modelData.name
                icon: WallpaperService.previewUrl(modelData.path)
                iconFallback: true
                description: root.sizeText(modelData.size ?? 0) + " · " + modelData.name
                PanelButton {
                    text: "Remove"
                    onClicked: WallpaperService.removeMedia([modelData.path])
                }
            }
        }

        Item { height: 16 }
    }
}
