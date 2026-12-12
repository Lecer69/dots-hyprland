import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.settings.components
import qs.settings.data
import qs.settings
import qs.common

// The preview stays above the list, so every change shows in it
Item {
    id: root

    readonly property var pins: SettingsData.s.dock.pinnedApps ?? []
    readonly property Item contentItem: scroll.contentItem

    implicitWidth: scroll.implicitWidth
    implicitHeight: scroll.implicitHeight + preview.height + 36

    Loader {
        id: preview

        anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 28; leftMargin: 16; rightMargin: 16 }
        height: 84
        active: root.visible && (QsWindow.window?.visible ?? false)

        sourceComponent: DockPreview {}
    }

    ScrollView {
        id: scroll

        anchors { top: preview.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; topMargin: 8 }
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
            width: scroll.availableWidth
            spacing: 0

            SectionHeader { title: "Dock" }

            SettingRow {
                label: "Show Dock"
                description: "App dock on the bottom of landscape screens"
                ToggleSwitch {
                    checked: SettingsData.s.dock.enabled
                    onToggled: v => SettingsData.s.dock.enabled = v
                }
            }

            Item { height: 8 }
            SectionHeader { title: "Behavior" }

            SettingRow {
                label: "Auto-hide"
                description: "Hide the dock until the pointer reaches the bottom edge"
                available: SettingsData.s.dock.enabled
                ToggleSwitch {
                    checked: SettingsData.s.dock.hoverToReveal ?? false
                    onToggled: v => SettingsData.s.dock.hoverToReveal = v
                }
            }
            SettingRow {
                label: "Reveal Zone"
                description: "Height of the edge strip that shows the dock"
                available: SettingsData.s.dock.enabled && (SettingsData.s.dock.hoverToReveal ?? false)
                IntSlider {
                    from: 2; to: 24; stepSize: 1; suffix: "px"
                    value: SettingsData.s.dock.hoverRegion ?? 6
                    onChanged: v => SettingsData.s.dock.hoverRegion = v
                }
            }
            SettingRow {
                label: "Hide Delay"
                description: "Time after the pointer leaves before it hides"
                available: SettingsData.s.dock.enabled && (SettingsData.s.dock.hoverToReveal ?? false)
                IntSlider {
                    from: 0; to: 2000; stepSize: 50; suffix: "ms"
                    value: SettingsData.s.dock.hideDelay ?? 400
                    onChanged: v => SettingsData.s.dock.hideDelay = v
                }
            }
            SettingRow {
                label: "Show on All Screens"
                description: "Off shows it only on the first landscape screen"
                available: SettingsData.s.dock.enabled
                ToggleSwitch {
                    checked: SettingsData.s.dock.allScreens ?? true
                    onToggled: v => SettingsData.s.dock.allScreens = v
                }
            }
            SettingRow {
                label: "Show Overview Button"
                description: "The app-grid button at the end of the dock"
                available: SettingsData.s.dock.enabled
                ToggleSwitch {
                    checked: SettingsData.s.dock.showOverviewButton ?? true
                    onToggled: v => SettingsData.s.dock.showOverviewButton = v
                }
            }

            Item { height: 8 }
            SectionHeader { title: "Appearance" }

            SettingRow {
                label: "Icon Size"
                available: SettingsData.s.dock.enabled
                IntSlider {
                    from: 20; to: 40; stepSize: 1; suffix: "px"
                    value: SettingsData.s.dock.iconSize ?? 28
                    onChanged: v => SettingsData.s.dock.iconSize = v
                }
            }
            SettingRow {
                label: "Blur"
                description: "Uses the bar pill's blur, color, border and rounded corners"
                available: SettingsData.s.dock.enabled
                ToggleSwitch {
                    checked: SettingsData.s.bar.pillBlur
                    onToggled: v => SettingsData.s.bar.pillBlur = v
                }
            }

            Item { height: 8 }
            SectionHeader { title: "Pinned Apps" }

            SettingRow {
                label: "Pinned"
                description: root.pins.length === 0
                    ? "Right-click an app in the dock to pin it"
                    : root.pins.length + " pinned · right-click an app to unpin it"
                PanelButton {
                    text: "Clear"
                    enabled: root.pins.length > 0
                    onClicked: SettingsData.s.dock.pinnedApps = []
                }
            }

            Item { height: 16 }
        }
    }
}
