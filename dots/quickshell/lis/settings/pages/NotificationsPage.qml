import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.settings.components
import qs.settings.data
import qs.settings
import qs.notification
import qs.common

ScrollView {
    id: root
    clip: true
    contentWidth: availableWidth

    readonly property var settings: SettingsData.s.notifications

    ColumnLayout {
        width: root.availableWidth
        spacing: 0

        Item { height: 16 }
        SectionHeader { title: "Do Not Disturb" }

        SettingRow {
            label: "Do Not Disturb"
            description: "Popups wait in the notification center; critical ones still show"
            ToggleSwitch {
                id: dndSwitch
                checked: NotificationState.dnd
                onToggled: v => {
                    NotificationState.setDnd(v)
                    // Timers and the schedule change it too
                    dndSwitch.checked = Qt.binding(() => NotificationState.dnd)
                }
            }
        }
        SettingRow {
            label: "Schedule"
            description: "Do Not Disturb every day between the times below"
            ToggleSwitch {
                checked: root.settings.scheduleEnabled
                onToggled: v => {
                    root.settings.scheduleEnabled = v
                    root.settings.scheduleSkipUntil = 0
                }
            }
        }
        SettingRow {
            label: "From"
            description: "When it starts (22:00)"
            available: root.settings.scheduleEnabled
            IntSlider {
                from: 0; to: 1410; stepSize: 30
                format: m => NotificationState.minutesText(m)
                value: root.settings.scheduleFrom
                onChanged: v => root.settings.scheduleFrom = v
            }
        }
        SettingRow {
            label: "To"
            description: "When it ends (07:00)"
            available: root.settings.scheduleEnabled
            IntSlider {
                from: 0; to: 1410; stepSize: 30
                format: m => NotificationState.minutesText(m)
                value: root.settings.scheduleTo
                onChanged: v => root.settings.scheduleTo = v
            }
        }

        Item { height: 16 }
        SectionHeader { title: "Popups" }

        SettingRow {
            label: "Main Monitor Only"
            description: "Show popups on the main (first landscape) monitor instead of the focused one"
            ToggleSwitch {
                checked: SettingsData.s.general.notificationsMainMonitorOnly
                onToggled: v => SettingsData.s.general.notificationsMainMonitorOnly = v
            }
        }
        SettingRow {
            label: "Notification Timeout"
            description: "Auto-dismiss after N seconds (10)"
            IntSlider {
                from: 1; to: 10; stepSize: 1; suffix: "s"
                value: SettingsData.s.general.notificationTimeout
                onChanged: v => SettingsData.s.general.notificationTimeout = v
            }
        }

        Item { height: 16 }
        SectionHeader { title: "History" }

        SettingRow {
            label: "Keep History After Restart"
            description: "Saves notification text to ~/.local/state/lis"
            ToggleSwitch {
                checked: SettingsData.s.general.keepNotificationHistory
                onToggled: v => SettingsData.s.general.keepNotificationHistory = v
            }
        }

        Item { height: 16 }
        SectionHeader { title: "System" }

        SettingRow {
            label: "High Memory Warning"
            description: "A notification when RAM usage goes above the level below"
            ToggleSwitch {
                checked: root.settings.memoryWarning
                onToggled: v => root.settings.memoryWarning = v
            }
        }
        SettingRow {
            label: "Memory Warning Level"
            description: "RAM usage that warns (" + root.settings.memoryWarningPercent + "%)"
            available: root.settings.memoryWarning
            IntSlider {
                from: 50; to: 99; stepSize: 1; suffix: "%"
                value: root.settings.memoryWarningPercent
                onChanged: v => root.settings.memoryWarningPercent = v
            }
        }

        Item { height: 16 }
        SectionHeader { title: "Calendar" }

        SettingRow {
            label: "Reminders"
            description: "A notification at a timed calendar note's time"
            ToggleSwitch {
                checked: SettingsData.s.calendar.reminders
                onToggled: v => SettingsData.s.calendar.reminders = v
            }
        }
        SettingRow {
            label: "Remind Before"
            description: "How early the reminder comes (0 min)"
            available: SettingsData.s.calendar.reminders
            IntSlider {
                from: 0; to: 60; stepSize: 5; suffix: " min"
                value: SettingsData.s.calendar.remindBefore
                onChanged: v => SettingsData.s.calendar.remindBefore = v
            }
        }
        SettingRow {
            label: "Morning Summary"
            description: "Today's notes, once a day after this time and an unlock"
            ToggleSwitch {
                checked: SettingsData.s.calendar.morningSummary
                onToggled: v => SettingsData.s.calendar.morningSummary = v
            }
        }
        SettingRow {
            label: "Summary Time"
            description: "Earliest time for the summary (08:00)"
            available: SettingsData.s.calendar.morningSummary
            IntSlider {
                from: 240; to: 720; stepSize: 30
                format: m => NotificationState.minutesText(m)
                value: SettingsData.s.calendar.summaryTime
                onChanged: v => SettingsData.s.calendar.summaryTime = v
            }
        }

        Item { height: 16 }
        SectionHeader { title: "Apps" }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 6
            wrapMode: Text.Wrap
            text: root.settings.knownApps.length === 0
                ? "Apps show here after their first notification."
                : "Popup Only keeps an app out of the notification center and its saved history. Center Only shows no popup. Off drops its notifications."
            color: Theme.textDim
            font.pixelSize: 12
        }

        Repeater {
            model: root.settings.knownApps

            SettingRow {
                required property string modelData

                label: modelData
                ChipSelector {
                    options: NotificationState.modes.map(m => NotificationState.modeNames[m])
                    value: NotificationState.modeNames[NotificationState.mode(modelData)]
                    onSelected: name => NotificationState.setMode(modelData,
                        NotificationState.modes.find(m => NotificationState.modeNames[m] === name))
                }
            }
        }

        Item { height: 16 }
        SectionHeader { title: "App Buttons" }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 6
            wrapMode: Text.Wrap
            text: root.settings.knownApps.length === 0
                ? "Apps show here after their first notification."
                : "Turn off action and reply buttons for an app. The card still opens on click."
            color: Theme.textDim
            font.pixelSize: 12
        }

        Repeater {
            model: root.settings.knownApps

            SettingRow {
                required property string modelData

                label: modelData
                ToggleSwitch {
                    checked: NotificationState.buttonsEnabled(modelData)
                    onToggled: v => NotificationState.setButtonsEnabled(modelData, v)
                }
            }
        }

        Item { height: 16 }
    }
}
