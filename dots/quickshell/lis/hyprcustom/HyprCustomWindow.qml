import qs.common

PanelHost {
    id: root

    name: "hyprcustom"
    description: "Toggles the Hyprland panel"

    HyprCustomPanel {
        anchors.centerIn: parent
        width: 720
        height: Math.min(720, parent.height - 80)
        shown: root.panelShown
        onCloseRequested: root.close()
    }
}
