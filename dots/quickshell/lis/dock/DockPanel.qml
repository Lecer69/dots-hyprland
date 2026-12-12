import QtQuick
import Quickshell
import qs.common
import qs.settings.data

// The dock's surface uses the bar pill's color, border, radius and blur
Rectangle {
    id: root

    readonly property int buttonSize: Math.max(34, Math.min(48, (SettingsData.s.dock.iconSize ?? 28) + 14))

    width: row.implicitWidth + 16
    height: (SettingsData.s.dock.iconSize ?? 28) + 24
    radius: 14
    color: Theme.light ? SettingsData.s.bar.pillColorLight : SettingsData.s.bar.pillColor

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 5

        Repeater {
            model: DockState.apps

            delegate: Row {
                id: entry

                required property var modelData
                required property int index

                spacing: 5

                Item {
                    visible: entry.index === DockState.pinnedCount && DockState.pinnedCount > 0
                    width: 1
                    height: root.buttonSize - 10

                    Rectangle {
                        anchors.centerIn: parent
                        width: 1
                        height: root.buttonSize - 20
                        color: Theme.border
                    }
                }

                DockAppButton {
                    app: entry.modelData
                    size: root.buttonSize
                }
            }
        }

        Item {
            visible: SettingsData.s.dock.showOverviewButton ?? true
            width: 1
            height: root.buttonSize - 10

            Rectangle {
                anchors.centerIn: parent
                width: 1
                height: root.buttonSize - 20
                color: Theme.border
            }
        }

        Rectangle {
            visible: SettingsData.s.dock.showOverviewButton ?? true
            width: root.buttonSize
            height: root.buttonSize
            radius: 10
            color: overviewMouse.containsMouse ? Theme.hover : "transparent"

            Icon {
                anchors.centerIn: parent
                width: 20
                height: 20
                source: "../icons/windows.svg"
                sourceSize: Qt.size(20, 20)
                fillMode: Image.PreserveAspectFit
            }

            MouseArea {
                id: overviewMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.global("quickshell:workspaces")'])
            }
        }
    }

    // Same overlay as BarPill, so a see-through border doesn't show through
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: "transparent"
        border.width: SettingsData.s.bar.pillBorderWidth
        border.color: Theme.light ? SettingsData.s.bar.pillBorderColorLight : SettingsData.s.bar.pillBorderColor
        visible: border.width > 0
    }
}
