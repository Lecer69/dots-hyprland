import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.settings.data
import qs.tools

Variants {
    id: root

    model: Quickshell.screens

    property string focusedAppId: ToplevelManager.activeToplevel?.appId ?? ""
    readonly property bool gameFocused: GameApps.isGame(focusedAppId)
    readonly property bool enabled: SettingsData.s.gaming.backdropOtherMonitors && gameFocused

    delegate: PanelWindow {
        id: backdropWindow

        required property var modelData
        readonly property string focusedMonitorName: Hyprland.focusedMonitor?.name ?? ""
        readonly property bool isFocusedScreen: modelData.name === focusedMonitorName
        readonly property bool shown: root.enabled && !isFocusedScreen

        screen: modelData
        // Stays mapped until it has faded out
        visible: shown || dim.opacity > 0

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusiveZone: -1
        WlrLayershell.namespace: "quickshell:osubackdrop"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region {}

        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        Rectangle {
            id: dim

            anchors.fill: parent
            color: SettingsData.s.gaming.backdropColor
            opacity: backdropWindow.shown ? SettingsData.s.gaming.backdropOpacity : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: SettingsData.s.gaming.backdropFadeDuration
                    easing.type: Easing.InOutQuad
                }
            }
        }
    }
}
