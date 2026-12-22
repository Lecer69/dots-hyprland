import qs.common

PanelHost {
    id: root

    name: "phoneChat"
    description: "Toggles the phone chat panel"

    signal settingsRequested()

    PhoneChatPanel {
        anchors.centerIn: parent
        width: Math.min(480, parent.width - 80)
        height: Math.min(620, parent.height - 80)
        shown: root.panelShown
        onCloseRequested: root.close()
        onSettingsRequested: {
            root.close()
            root.settingsRequested()
        }
    }
}
