pragma Singleton
import QtQuick
import Quickshell
import qs.settings.data

// Stops hypridle while idle is inhibited; kept across hot reloads
Singleton {
    id: root

    readonly property bool idleInhibited: kept.idleInhibited

    function toggle(): void {
        kept.idleInhibited = !kept.idleInhibited
    }

    PersistentProperties {
        id: kept

        reloadableId: "idleInhibit"

        property bool idleInhibited: SettingsData.s.general.enableIdleInhibitedByDefault
    }
}
