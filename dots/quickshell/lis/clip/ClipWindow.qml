import qs.common

PanelHost {
    id: root

    name: "clip"
    description: "Toggles the clipping panel"
    closeOnClickOutside: true

    ClipPanel {
        anchors.centerIn: parent
        width: 440
        height: Math.min(implicitHeight, parent.height - 80)
        shown: root.panelShown
        onCloseRequested: root.close()
    }
}
