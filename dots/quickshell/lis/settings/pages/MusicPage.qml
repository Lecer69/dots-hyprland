import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.settings.components
import qs.settings.data
import qs.settings
import qs.common
import qs.music

ScrollView {
    id: root

    clip: true
    contentWidth: availableWidth

    ColumnLayout {
        width: root.availableWidth
        spacing: 0

        Item { height: 16 }
        SectionHeader { title: "Accounts & Connection" }

        SettingRow {
            label: "Download Proxy"
            description: SettingsData.s.music.proxyUrl === ""
                ? "Optional HTTP or SOCKS proxy for Spotify lookup and audio search"
                : "Used first for Spotify lookup and audio search"

            TextBox {
                width: 280
                placeholder: "http://127.0.0.1:7890 or socks5://…"
                text: SettingsData.s.music.proxyUrl
                original: SettingsData.s.music.proxyUrl
                onEditingFinished: SettingsData.s.music.proxyUrl = text.trim()
            }
        }

        SettingRow {
            label: "YouTube Login"
            description: "Sign in in the XDG default browser, then retry; Music uses that session for YouTube downloads"

            PanelButton {
                text: "Open browser"
                onClicked: {
                    SettingsData.s.music.youtubeLoginEnabled = true;
                    youtubeLoginOpener.running = true;
                }
            }
        }

        SettingRow {
            label: "Spotify Login"
            description: "Sign in in the XDG default browser; Music uses that session to resolve private Spotify links"

            PanelButton {
                text: "Open browser"
                onClicked: {
                    SettingsData.s.music.spotifyLoginEnabled = true;
                    spotifyLoginOpener.running = true;
                }
            }
        }

        Item { height: 8 }
        SectionHeader { title: "Library" }

        Repeater {
            model: MusicService.roots

            delegate: SettingRow {
                required property string modelData

                label: modelData.split("/").filter(part => part !== "").pop() ?? modelData
                description: modelData

                PanelButton {
                    text: "Remove"
                    onClicked: MusicService.removeRoot(modelData)
                }
            }
        }

        SettingRow {
            label: "Add a Folder"
            description: "Music files in it, and below it, show up in Songs"
            PanelButton {
                text: "Choose…"
                enabled: !picker.running
                onClicked: picker.running = true
            }
        }

        SettingRow {
            label: "Rescan"
            description: MusicService.scanning.running
                ? "Scanning… " + MusicService.scanning.done + " of " + MusicService.scanning.total
                : MusicService.tracks.length + (MusicService.tracks.length === 1 ? " track" : " tracks") + " in the library"
            PanelButton {
                text: "Rescan"
                enabled: !MusicService.scanning.running
                onClicked: MusicService.scan()
            }
        }

        Item { height: 8 }
        SectionHeader { title: "Downloads" }

        SettingRow {
            label: "Download Folder"
            description: MusicService.downloadDir
            Row {
                spacing: 6

                PanelButton {
                    text: "Choose…"
                    enabled: !folderPicker.running
                    onClicked: folderPicker.running = true
                }

                PanelButton {
                    text: "Default"
                    visible: SettingsData.s.music.downloadDir !== ""
                    onClicked: SettingsData.s.music.downloadDir = ""
                }
            }
        }

        SettingRow {
            label: "Format"
            description: "Best keeps the source audio unchanged; MP3 and FLAC convert it."
            ChipSelector {
                options: ["best", "mp3", "flac"]
                value: SettingsData.s.music.downloadFormat
                onSelected: value => SettingsData.s.music.downloadFormat = value
            }
        }

        Item { height: 24 }
    }

    // libadwaita's own indentation
    Process {
        id: picker

        command: ["python3", Quickshell.shellPath("scripts/pick-image.py"), "Add music from a folder", "folder"]

        stdout: StdioCollector {
            id: picked
        }

        onExited: code => {
            if (code === 0 && picked.text.trim() !== "")
                MusicService.addRoot(picked.text.trim());
        }
    }

    Process {
        id: folderPicker

        command: ["python3", Quickshell.shellPath("scripts/pick-image.py"), "Download music to", "folder"]

        stdout: StdioCollector {
            id: pickedFolder
        }

        onExited: code => {
            if (code === 0 && pickedFolder.text.trim() !== "")
                SettingsData.s.music.downloadDir = pickedFolder.text.trim();
        }
    }

    Process {
        id: youtubeLoginOpener

        command: ["xdg-open", "https://accounts.google.com/ServiceLogin?service=youtube"]
    }

    Process {
        id: spotifyLoginOpener

        command: ["xdg-open", "https://accounts.spotify.com/login?continue=https%3A%2F%2Fopen.spotify.com%2F"]
    }
}
