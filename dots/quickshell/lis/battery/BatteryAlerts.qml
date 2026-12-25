import QtQuick
import Quickshell
import qs.bar
import qs.settings.data

// This machine's own battery: warns once per discharge at each level, and can suspend at the last
Scope {
    id: root

    readonly property var settings: SettingsData.s.battery
    readonly property int percent: BatteryData.percent
    readonly property bool discharging: BatteryData.discharging

    // The lowest level warned at since the charger was last in
    property int _warned: 101
    property bool _suspended: false

    onPercentChanged: root._check()
    onDischargingChanged: root._check()
    Component.onCompleted: root._check()

    function _notify(urgency: string, title: string, body: string): void {
        Quickshell.execDetached(["notify-send", "-a", "Battery", "-u", urgency, "-i", "battery-caution", title, body]);
    }

    function _check(): void {
        if (!root.discharging) {
            root._warned = 101;
            root._suspended = false;
            return;
        }

        const p = root.percent;
        const suspendAt = root.settings.suspendOnLow ? root.settings.suspendLevel : -1;
        if (root.settings.lowWarning) {
            if (p <= 5 && root._warned > 5) {
                root._warned = 5;
                root._notify("critical", "Battery at " + p + "%",
                    suspendAt >= 0 ? "Plug in the charger. It suspends at " + suspendAt + "%." : "Plug in the charger now.");
            } else if (p <= 15 && root._warned > 15) {
                root._warned = 15;
                root._notify("normal", "Battery low", p + "% left");
            }
        }

        if (suspendAt >= 0 && p <= suspendAt && !root._suspended) {
            root._suspended = true;
            screenLock.lock();
            Quickshell.execDetached(["sh", "-c", "sleep 0.3; systemctl suspend"]);
        }
    }
}
