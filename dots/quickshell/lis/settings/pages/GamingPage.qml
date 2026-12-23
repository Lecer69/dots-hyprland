import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.settings.components
import qs.settings.data
import qs.settings
import qs.common

ScrollView {
    id: root
    clip: true
    contentWidth: availableWidth

    ColumnLayout {
        width: root.availableWidth
        spacing: 0

        Item { height: 16 }
        SectionHeader { title: "Games" }

        SettingRow {
            available: SettingsData.s.gaming.appIds.length === 0
            label: "No games yet"
            description: "Add one below"
        }

        Repeater {
            model: SettingsData.s.gaming.appIds

            delegate: SettingRow {
                required property string modelData

                label: modelData
                description: "Matched against the focused window's app id"

                PanelButton {
                    text: "Remove"
                    onClicked: SettingsData.s.gaming.appIds = SettingsData.s.gaming.appIds.filter(a => a !== modelData)
                }
            }
        }

        SettingRow {
            label: "Add a game"
            description: "Window app id, like osu! or steam_app_1234"

            Row {
                spacing: 6

                TextBox {
                    id: newAppId

                    width: 200
                    placeholder: "osu!"

                    Keys.onReturnPressed: addButton.clicked()
                    Keys.onEnterPressed: addButton.clicked()
                }

                PanelButton {
                    id: addButton

                    enabled: newAppId.text.trim() !== ""
                    text: "Add"
                    onClicked: {
                        const id = newAppId.text.trim();
                        if (id === "" || SettingsData.s.gaming.appIds.includes(id))
                            return;
                        SettingsData.s.gaming.appIds = SettingsData.s.gaming.appIds.concat([id]);
                        newAppId.text = "";
                    }
                }
            }
        }

        Item { height: 16 }
        SectionHeader { title: "In-Game Settings" }

        SettingRow {
            label: "Disable Notifications"
            description: "Disables notifications while a game is focused"
            ToggleSwitch {
                checked: SettingsData.s.gaming.disableNotifications
                onToggled: v => SettingsData.s.gaming.disableNotifications = v
            }
        }
        SettingRow {
            label: "Backdrop Other Monitors"
            description: "Makes other monitors darker"
            ToggleSwitch {
                checked: SettingsData.s.gaming.backdropOtherMonitors
                onToggled: v => SettingsData.s.gaming.backdropOtherMonitors = v
            }
        }
        SettingRow {
            label: "Backdrop Opacity"
            description: "Opacity for backdrop"
            FloatSlider {
                from: 0.01; to: 1.00; stepSize: 0.01; decimals: 2
                value: SettingsData.s.gaming.backdropOpacity
                onChanged: v => SettingsData.s.gaming.backdropOpacity = v
            }
        }
        SettingRow {
            label: "Backdrop Fade"
            description: "How long the backdrop takes to fade in and out"
            IntSlider {
                from: 0; to: 2000; stepSize: 50; suffix: " ms"
                value: SettingsData.s.gaming.backdropFadeDuration
                onChanged: v => SettingsData.s.gaming.backdropFadeDuration = v
            }
        }

        Item { height: 16 }
        SectionHeader { title: "Power" }

        SettingRow {
            label: "Performance While Gaming"
            description: "Switches to Performance when gamemoderun starts a game, and restores the previous profile when it stops"
            ToggleSwitch {
                checked: SettingsData.s.gaming.autoPowerProfile
                onToggled: v => SettingsData.s.gaming.autoPowerProfile = v
            }
        }
        SettingRow {
            label: "Power Profile Warning"
            description: "Warns when gamemoderun starts a game while the power profile isn't Performance"
            available: !SettingsData.s.gaming.autoPowerProfile
            ToggleSwitch {
                checked: SettingsData.s.gaming.warnPowerProfile
                onToggled: v => SettingsData.s.gaming.warnPowerProfile = v
            }
        }

        Item { height: 16 }
        SectionHeader { title: "Clipping" }

        SettingRow {
            label: "Start Vice with Games"
            description: "Starts Vice when gamemoderun starts a game; it keeps running after the game exits"
            ToggleSwitch {
                checked: SettingsData.s.gaming.startVice
                onToggled: v => SettingsData.s.gaming.startVice = v
            }
        }

        Item { height: 16 }
    }
}
