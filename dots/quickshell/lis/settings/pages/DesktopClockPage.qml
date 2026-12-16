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
    readonly property var settings: SettingsData.s.desktopClock
    property string monitor: ""
    readonly property string selectedMonitor: {
        const screens = Quickshell.screens
        if (screens.some(s => s.name === root.monitor))
            return root.monitor
        return (screens.find(s => s.width >= s.height) ?? screens[0])?.name ?? ""
    }

    implicitWidth: scroll.implicitWidth
    implicitHeight: scroll.implicitHeight + preview.height + 36

    Loader {
        id: preview

        anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 28; leftMargin: 16; rightMargin: 16 }
        height: 200
        active: root.visible && (QsWindow.window?.visible ?? false)

        sourceComponent: DesktopClockPreview {
            monitor: root.selectedMonitor
        }
    }

    ScrollView {
        id: scroll

        anchors { top: preview.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; topMargin: 8 }
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
            width: scroll.availableWidth
            spacing: 0

            SectionHeader { title: "Desktop Clock" }

            SettingRow {
                label: "Enabled"
                description: "Show a clock on the desktop behind windows"
                ToggleSwitch {
                    checked: root.settings.enabled
                    onToggled: v => root.settings.enabled = v
                }
            }
            SettingRow {
                label: "Clock Type"
                description: "Face style shown on the desktop"
                available: root.settings.enabled
                ChipSelector {
                    options: ["digital", "dots"]
                    labels: ({
                        digital: "Digital",
                        dots: "Analog Dots"
                    })
                    value: root.settings.type
                    onSelected: v => root.settings.type = v
                }
            }
            SettingRow {
                label: "Show Date"
                description: "Show the date under the clock"
                available: root.settings.enabled
                ToggleSwitch {
                    checked: root.settings.showDate
                    onToggled: v => root.settings.showDate = v
                }
            }
            SettingRow {
                label: "Seconds Hand"
                description: "Show the seconds hand on the analog clock"
                available: root.settings.enabled && root.settings.type === "dots"
                ToggleSwitch {
                    checked: root.settings.showSeconds
                    onToggled: v => root.settings.showSeconds = v
                }
            }
            SettingRow {
                label: "Size"
                description: "Scale of the clock (" + root.settings.scale + "%)"
                available: root.settings.enabled
                IntSlider {
                    from: 50; to: 200; stepSize: 5; suffix: "%"
                    value: root.settings.scale
                    onChanged: v => root.settings.scale = v
                }
            }

            Item { height: 8 }
            SectionHeader { title: "Per Monitor" }

            SettingRow {
                label: "Monitor"
                description: "Monitor whose clock visibility and position are edited"
                available: root.settings.enabled
                ChipSelector {
                    options: Quickshell.screens.map(s => s.name)
                    value: root.selectedMonitor
                    onSelected: v => root.monitor = v
                }
            }
            SettingRow {
                label: "Enabled on Monitor"
                description: "Show the clock on this monitor"
                available: root.settings.enabled
                ToggleSwitch {
                    id: monitorToggle
                    checked: SettingsData.clockEnabledOn(root.selectedMonitor)
                    onToggled: v => {
                        SettingsData.setClockEnabledOn(root.selectedMonitor, v);
                        monitorToggle.checked = Qt.binding(() => SettingsData.clockEnabledOn(root.selectedMonitor));
                    }
                }
            }
            SettingRow {
                label: "Position"
                description: "Drag the clock in the preview above"
                available: root.settings.enabled
                PanelButton {
                    text: "Reset"
                    onClicked: SettingsData.resetClockPosition(root.selectedMonitor)
                }
            }

            Item { height: 16 }
        }
    }
}
