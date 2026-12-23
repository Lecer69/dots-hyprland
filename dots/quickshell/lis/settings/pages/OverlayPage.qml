import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.settings.components
import qs.settings.data
import qs.settings
import qs.common

Item {
    id: root

    readonly property Item contentItem: scroll.contentItem
    readonly property var settings: SettingsData.s.overlay

    function monitorName(): string {
        const screens = Quickshell.screens
        if (screens.some(s => s.name === root.settings.monitor))
            return root.settings.monitor
        return (screens.find(s => s.width >= s.height) ?? screens[0])?.name ?? ""
    }

    implicitWidth: scroll.implicitWidth
    implicitHeight: scroll.implicitHeight + preview.height + 36

    Loader {
        id: preview

        anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 28; leftMargin: 16; rightMargin: 16 }
        height: 190
        active: root.visible && (QsWindow.window?.visible ?? false)

        sourceComponent: OverlayPreview {}
    }

    ScrollView {
        id: scroll

        anchors { top: preview.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; topMargin: 8 }
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
            width: scroll.availableWidth
            spacing: 0

            SectionHeader { title: "Overlay" }

            SettingRow {
                label: "Enabled"
                description: "Shows the overlay on the selected monitor"
                ToggleSwitch {
                    checked: root.settings.enabled
                    onToggled: v => root.settings.enabled = v
                }
            }
            SettingRow {
                label: "Fullscreen Only"
                description: "Show only while a fullscreen app is on the selected monitor's workspace"
                available: root.settings.enabled
                ToggleSwitch {
                    checked: root.settings.fullscreenOnly
                    onToggled: v => root.settings.fullscreenOnly = v
                }
            }
            SettingRow {
                label: "Monitor"
                description: "The single monitor the overlay is shown on"
                available: root.settings.enabled
                ChipSelector {
                    options: Quickshell.screens.map(s => s.name)
                    value: root.monitorName()
                    onSelected: v => root.settings.monitor = v
                }
            }

            Item { height: 8 }
            SectionHeader { title: "Elements" }

            SettingRow {
                label: "Microphone"
                description: "Adds the microphone icon to the overlay"
                available: root.settings.enabled
                ToggleSwitch {
                    checked: root.settings.showMic
                    onToggled: v => root.settings.showMic = v
                }
            }
            SettingRow {
                label: "Show Unmuted Microphone"
                description: "Keep showing the microphone icon while it is not muted"
                available: root.settings.enabled && root.settings.showMic
                ToggleSwitch {
                    checked: root.settings.showMicAlways
                    onToggled: v => root.settings.showMicAlways = v
                }
            }
            SettingRow {
                label: "Notifications"
                description: "Adds the notification icon and unread count"
                available: root.settings.enabled
                ToggleSwitch {
                    checked: root.settings.showNotifications
                    onToggled: v => root.settings.showNotifications = v
                }
            }
            SettingRow {
                label: "Recording"
                description: "Adds a white camera icon while Vice's replay buffer is recording"
                available: root.settings.enabled
                ToggleSwitch {
                    checked: root.settings.showRecording
                    onToggled: v => root.settings.showRecording = v
                }
            }

            Item { height: 8 }
            SectionHeader { title: "Appearance" }

            SettingRow {
                label: "Position"
                description: "Drag the overlay in the preview above"
                available: root.settings.enabled
                PanelButton {
                    text: "Reset"
                    onClicked: {
                        root.settings.positionX = 50;
                        root.settings.positionY = 98;
                    }
                }
            }
            SettingRow {
                label: "Vertical"
                description: "Vertical white line with the icons beside it"
                available: root.settings.enabled
                ToggleSwitch {
                    checked: root.settings.vertical
                    onToggled: v => root.settings.vertical = v
                }
            }
            SettingRow {
                label: "Flip"
                description: "Put the white line on the top or left side of the icons"
                available: root.settings.enabled
                ToggleSwitch {
                    checked: root.settings.flip
                    onToggled: v => root.settings.flip = v
                }
            }
            SettingRow {
                label: "Line Width"
                description: "Length of the white line (120px)"
                available: root.settings.enabled
                IntSlider {
                    from: 40; to: 240; stepSize: 10; suffix: "px"
                    value: root.settings.lineWidth
                    onChanged: v => root.settings.lineWidth = v
                }
            }
            SettingRow {
                label: "Scale"
                description: "Size of the line and icons (100%)"
                available: root.settings.enabled
                IntSlider {
                    from: 50; to: 180; stepSize: 5; suffix: "%"
                    value: root.settings.scale
                    onChanged: v => root.settings.scale = v
                }
            }
            SettingRow {
                label: "Opacity"
                description: "Transparency of the whole overlay (0.90)"
                available: root.settings.enabled
                FloatSlider {
                    from: 0.3; to: 1.0; stepSize: 0.05; decimals: 2
                    value: root.settings.opacity
                    onChanged: v => root.settings.opacity = v
                }
            }

            Item { height: 8 }
            SectionHeader { title: "Inactivity" }

            SettingRow {
                label: "Inactive After"
                description: "Seconds without input before fading (10)"
                available: root.settings.enabled
                IntSlider {
                    from: 1; to: 30; stepSize: 1; suffix: "s"
                    value: root.settings.inactiveAfter
                    onChanged: v => root.settings.inactiveAfter = v
                }
            }
            SettingRow {
                label: "Inactive Opacity"
                description: "Opacity percentage while inactive (30%)"
                available: root.settings.enabled
                IntSlider {
                    from: 0; to: 100; stepSize: 5; suffix: "%"
                    value: root.settings.inactiveOpacity
                    onChanged: v => root.settings.inactiveOpacity = v
                }
            }
            SettingRow {
                label: "Inactive Scale"
                description: "Scale percentage while inactive (90%)"
                available: root.settings.enabled
                IntSlider {
                    from: 50; to: 180; stepSize: 5; suffix: "%"
                    value: root.settings.inactiveScale
                    onChanged: v => root.settings.inactiveScale = v
                }
            }

            Item { height: 16 }
        }
    }
}
