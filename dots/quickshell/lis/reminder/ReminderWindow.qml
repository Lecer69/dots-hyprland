import qs.common

PanelHost {
    id: root

    name: "reminder"
    description: "Toggles the reminders panel"
    closeOnClickOutside: true

    ReminderPanel {
        anchors.centerIn: parent
        width: 440
        height: 560
        onCloseRequested: root.close()
    }
}
