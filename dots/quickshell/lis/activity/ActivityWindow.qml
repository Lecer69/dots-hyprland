import qs.common
import qs.wellbeing
import qs.internet

PanelHost {
    id: root

    name: "activity"
    description: "Toggles the Activity panel"

    property bool locked: false

    readonly property WellbeingState screenTracker: WellbeingState {
        locked: root.locked
    }
    readonly property InternetUsageState netTracker: InternetUsageState {}

    ActivityPanel {
        anchors.centerIn: parent
        width: 500
        height: 610
        visible: root.panelShown
        screenTracker: root.screenTracker
        netTracker: root.netTracker
        title: "Activity"
        onCloseRequested: root.close()
    }
}
