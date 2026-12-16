pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.settings.data

// A clock drawn over the wallpaper, behind windows
Scope {
    id: root

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: win

            required property ShellScreen modelData

            readonly property var position: SettingsData.clockPosition(modelData.name)
            readonly property string clockType: SettingsData.s.desktopClock.type === "dots" ? "dots" : "digital"
            readonly property bool showSeconds: SettingsData.s.desktopClock.showSeconds
            readonly property real dialSize: Math.round(240 * SettingsData.s.desktopClock.scale / 100)

            screen: modelData
            visible: SettingsData.s.desktopClock.enabled && SettingsData.clockEnabledOn(modelData.name)
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "quickshell:desktop-clock"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            SystemClock {
                id: clock

                precision: win.clockType === "dots" && win.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
            }

            readonly property date shownDate: new Date(clock.date.getTime() + (SettingsData.s.general.clockOffset ?? 0) * 60000)

            Component {
                id: dotsFace

                DesktopClockDots {
                    now: win.shownDate
                    dialSize: win.dialSize
                    showSeconds: win.showSeconds
                }
            }

            Column {
                id: content

                x: Math.max(0, Math.min(Math.max(0, parent.width - width),
                    Math.round(parent.width * win.position.x / 100 - width / 2)))
                y: Math.max(0, Math.min(Math.max(0, parent.height - height),
                    Math.round(parent.height * win.position.y / 100 - height / 2)))
                spacing: win.clockType === "digital" ? 2 : 8

                DesktopClockDigital {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: win.clockType === "digital"
                    now: win.shownDate
                    fontSize: Math.round(90 * SettingsData.s.desktopClock.scale / 100)
                }

                Loader {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: win.clockType === "dots"
                    active: win.clockType === "dots"
                    width: win.dialSize
                    height: win.dialSize
                    sourceComponent: dotsFace
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: SettingsData.s.desktopClock.showDate
                    text: Qt.formatDate(win.shownDate, "dddd, MMMM d")
                    color: "#ffffff"
                    style: Text.Raised
                    styleColor: "#99000000"
                    font.pixelSize: Math.max(12, Math.round(18 * SettingsData.s.desktopClock.scale / 100))
                    font.letterSpacing: 1
                }
            }
        }
    }
}
