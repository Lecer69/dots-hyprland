import qs.common

PanelHost {
    id: root

    name: "network"
    description: "Toggles the network panel"

    // Keeps sampling before the panel's first open
    readonly property var _usage: NetworkUsage

    NetworkPanel {
        anchors.centerIn: parent
        width: 460
        height: Math.min(implicitHeight, parent.height - 80)
        shown: root.panelShown
        onCloseRequested: root.close()
    }
}
