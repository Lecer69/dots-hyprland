import qs.common

PanelHost {
    id: root

    name: "music"
    description: "Toggles the music player"

    MusicPanel {
        anchors.centerIn: parent
        width: Math.min(1120, parent.width - 120)
        height: Math.min(720, parent.height - 100)
        shown: root.panelShown
        onCloseRequested: root.close()
    }
}
