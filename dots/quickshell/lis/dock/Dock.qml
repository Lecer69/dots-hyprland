import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.settings.data
import qs.tools

Scope {
    id: root

    property bool active: true
    property bool locked: false

    readonly property var screens: (SettingsData.s.dock.allScreens ?? true)
        ? Quickshell.screens
        : [Quickshell.screens.find(s => s.width >= s.height) ?? Quickshell.screens[0]]

    Variants {
        model: root.screens

        delegate: PanelWindow {
            id: win

            required property ShellScreen modelData

            readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
            readonly property bool fullscreen: HyprlandData.hasFullscreen(hyprMonitor?.activeWorkspace?.id ?? -1)
            readonly property int gap: SettingsData.s.bar.position === "bottom" ? 37 : 8
            readonly property int panelHeight: (SettingsData.s.dock.iconSize ?? 28) + 24
            readonly property bool autohide: SettingsData.s.dock.hoverToReveal ?? false

            property bool revealed: !autohide
            onAutohideChanged: if (!autohide) revealed = true

            screen: modelData
            color: "transparent"
            visible: root.active && !root.locked && SettingsData.s.dock.enabled
                && modelData.width >= modelData.height && !win.fullscreen
                && DockState.apps.length > 0

            anchors {
                bottom: true
                left: true
                right: true
            }

            implicitHeight: win.panelHeight + win.gap
            exclusiveZone: 0
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "quickshell:dock"
            // Only the panel (or its reveal strip) takes input
            mask: Region {
                item: hoverArea
            }

            Timer {
                id: hideTimer
                interval: SettingsData.s.dock.hideDelay ?? 400
                onTriggered: win.revealed = false
            }

            MouseArea {
                id: hoverArea

                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width: panel.width + 16
                height: win.revealed ? win.height : (SettingsData.s.dock.hoverRegion ?? 6)
                hoverEnabled: true
                acceptedButtons: Qt.NoButton

                Behavior on height {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                onEntered: {
                    hideTimer.stop()
                    win.revealed = true
                }
                onExited: if (win.autohide) hideTimer.restart()

                Item {
                    anchors.fill: parent
                    clip: true

                    DockPanel {
                        id: panel

                        anchors.horizontalCenter: parent.horizontalCenter
                        y: win.revealed ? win.height - panel.height - win.gap : win.height + 2

                        Behavior on y {
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }
        }
    }
}
