import qs.common

PanelHost {
    id: root

    name: "displays"
    description: "Toggles the display settings"

    // Stays open while the new settings wait to be kept
    toggle: () => {
        if (!root.item?.confirming) root.shown = !root.shown;
    }
    open: () => {
        root.shown = true;
    }
    close: () => {
        if (!root.item?.confirming) root.shown = false;
    }

    DisplaysPanel {
        anchors.centerIn: parent
        width: 736
        height: Math.min(implicitHeight, parent.height - 80)
        shown: root.panelShown
        onCloseRequested: root.close()
    }
}
