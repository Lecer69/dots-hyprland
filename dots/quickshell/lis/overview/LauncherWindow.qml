import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: win

    property bool isOpen: false
    property string initialQuery: ""

    signal closeRequested()

    // Stays mapped while the card fades out
    visible: isOpen || launcherCard.opacity > 0
    color: "transparent"

    // Same popup namespace as the notification card, so it gets the same blur
    WlrLayershell.namespace: "quickshell:popup"
    // Same layer as the panels, so it covers the one it opens over
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    mask: Region {
        item: isOpen ? launcherCard : null
    }

    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: win.closeRequested()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!win.isOpen) return

            if (event.name === "workspace" || event.name === "activespecial")
                win.closeRequested()
        }
    }

    LauncherCard {
        id: launcherCard
        isOpen: win.isOpen
        initialQuery: win.initialQuery

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 80

        onCloseRequested: win.closeRequested()
    }
}
