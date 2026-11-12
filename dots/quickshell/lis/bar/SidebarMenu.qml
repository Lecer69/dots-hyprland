import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.common

// Right-edge sidebar; items without a section are pinned to the bottom
Scope {
    id: root

    property list<QtObject> items: [
        QtObject {
            property string section: "Organize"
            property string label: "Calendar"
            property string icon: "../icons/calendar.svg"
            property var action: () => {
                return calendarWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Organize"
            property string label: "To-Do"
            property string icon: "../icons/todo.svg"
            property var action: () => {
                return todoWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Organize"
            property string label: "Goals"
            property string icon: "../icons/goals.svg"
            property var action: () => {
                return goalsWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Organize"
            property string label: "Notes"
            property string icon: "../icons/notes.svg"
            property var action: () => {
                return notesWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Activity"
            property string label: "Notification Center"
            property string icon: "../icons/notification.svg"
            property var action: () => {
                return notificationCenterWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Activity"
            property string label: "Wellbeing"
            property string icon: "../icons/wellbeing.svg"
            property var action: () => {
                return wellbeingWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Activity"
            property string label: "Internet Usage"
            property string icon: "../icons/data.svg"
            property var action: () => {
                return internetUsageWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Devices"
            property string label: "Audio"
            property string icon: "../icons/speaker-high.svg"
            property var action: () => {
                return audioWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Devices"
            property string label: "Phone"
            property string icon: "../icons/phone.svg"
            property var action: () => {
                return phoneWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Devices"
            property string label: "Bluetooth"
            property string icon: "../icons/bluetooth.svg"
            property var action: () => {
                return bluetoothWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Devices"
            property string label: "Network"
            property string icon: "../icons/wifi.svg"
            property var action: () => {
                return networkWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Devices"
            property string label: "Displays"
            property string icon: "../icons/monitor.svg"
            property var action: () => {
                return displaysWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Devices"
            property string label: "Color Settings"
            property string icon: "../icons/color.svg"
            property var action: () => {
                return gammaWindow.shown = true;
            }
        },
        QtObject {
            property string section: "Games"
            property string label: "Proton"
            property string icon: "../icons/gamepad.svg"
            property var action: () => {
                return protonWindow.shown = true;
            }
        },
        QtObject {
            property string section: "System"
            property string label: "Task Manager"
            property string icon: "../icons/taskmanager.svg"
            property var action: () => {
                return taskManagerWindow.shown = true;
            }
        },
        QtObject {
            property string section: "System"
            property string label: "Battery & Power"
            property string icon: "../icons/battery.svg"
            property var action: () => {
                return batteryWindow.shown = true;
            }
        },
        QtObject {
            property string section: "System"
            property string label: "Hyprland"
            property string icon: "../icons/file-code.svg"
            property var action: () => {
                return hyprCustomWindow.shown = true;
            }
        },
        QtObject {
            property string section: "System"
            property string label: "Settings"
            property string icon: "../icons/settings.svg"
            property var action: () => {
                return settingsWindow.shown = true;
            }
        },
        QtObject {
            property string label: "Power"
            property string icon: "../icons/power.svg"
            property var action: () => {
                powerDialog.targetScreen = root.screen;
                powerDialog.isOpen = true;
            }
        }
    ]
    property var targetScreen: null
    property bool isOpen: false
    readonly property var screen: root.targetScreen ?? Quickshell.screens[0]

    readonly property var sections: {
        const seen = []
        for (let i = 0; i < root.items.length; i++) {
            const section = root.items[i].section ?? ""
            if (section !== "" && !seen.includes(section)) seen.push(section)
        }
        return seen
    }

    function itemsIn(section): var {
        const out = []
        for (let i = 0; i < root.items.length; i++) {
            if ((root.items[i].section ?? "") === section) out.push(root.items[i])
        }
        return out
    }

    // Display order, which is also the arrow keys' order
    readonly property var shownItems: {
        let out = []
        for (let i = 0; i < root.sections.length; i++) out = out.concat(root.itemsIn(root.sections[i]))
        return out.concat(root.itemsIn(""))
    }
    // -1 for none
    property int current: -1

    onIsOpenChanged: if (root.isOpen) root.current = -1

    // The first press starts at the top (Down) or the bottom (Up)
    function moveCurrent(step): void {
        const count = root.shownItems.length
        if (count === 0) return
        root.current = root.current < 0
            ? (step > 0 ? 0 : count - 1)
            : (root.current + step + count) % count
    }

    function activate(item): void {
        root.isOpen = false
        item.action()
    }

    function activateCurrent(): void {
        if (root.current >= 0 && root.current < root.shownItems.length)
            root.activate(root.shownItems[root.current])
    }

    function focusedScreen(): var {
        return Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
    }

    // Closes instead when already open on that screen
    function toggle(screen): void {
        if (root.isOpen && root.screen === screen) {
            root.isOpen = false
            return
        }
        root.targetScreen = screen
        root.isOpen = true
    }

    IpcHandler {
        target: "sidebar"

        function toggle(): void {
            root.toggle(root.focusedScreen())
        }

        function close(): void {
            root.isOpen = false
        }
    }

    GlobalShortcut {
        name: "sidebar"
        description: "Toggles the sidebar"
        onPressed: root.toggle(root.focusedScreen())
    }

    // Click-outside catcher, on the top layer so the sidebar stays above it
    PanelWindow {
        screen: root.screen
        visible: root.isOpen
        color: "transparent"
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:sidebarbackdrop"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.isOpen = false
        }
    }

    // Hyprland slides it (rules.lua); a QML slide runs at 60 fps on NVIDIA
    PanelWindow {
        screen: root.screen
        visible: root.isOpen
        color: "transparent"
        implicitWidth: 280
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: keyboard.mode
        WlrLayershell.namespace: "quickshell:sidebar"

        anchors {
            top: true
            bottom: true
            right: true
        }

        margins {
            top: 8
            bottom: 8
            right: 8
        }

        PanelKeyboard {
            id: keyboard
            open: root.isOpen
            initialFocus: sidebarPanel
        }

        Shortcut {
            sequences: ["Escape"]
            onActivated: root.isOpen = false
        }

        Rectangle {
            id: sidebarPanel

            anchors.fill: parent
            radius: 12
            color: Theme.panel
            border.color: Theme.border
            border.width: 1

            // Keys only attach to items
            focus: true
            Keys.onUpPressed: root.moveCurrent(-1)
            Keys.onDownPressed: root.moveCurrent(1)
            Keys.onReturnPressed: root.activateCurrent()
            Keys.onEnterPressed: root.activateCurrent()

            Item {
                id: header

                width: parent.width
                height: 56

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Menu"
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Theme.adapt("#ffffff")
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    text: "✕"
                    font.pixelSize: 12
                    color: closeHover.containsMouse ? Theme.adapt("#dddddd") : Theme.adapt("#666666")

                    MouseArea {
                        id: closeHover

                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.isOpen = false
                    }
                }
            }

            ColumnLayout {
                anchors {
                    top: header.bottom
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                    margins: 12
                    topMargin: 0
                }
                spacing: 2

                Repeater {
                    model: root.sections

                    ColumnLayout {
                        id: group

                        required property string modelData
                        required property int index

                        Layout.fillWidth: true
                        Layout.topMargin: index > 0 ? 16 : 0
                        spacing: 2

                        Text {
                            Layout.leftMargin: 10
                            Layout.bottomMargin: 6
                            text: group.modelData
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.textDim
                        }

                        Repeater {
                            model: root.itemsIn(group.modelData)

                            SidebarItem {}
                        }
                    }
                }

                Item {
                    Layout.fillHeight: true
                }

                Repeater {
                    model: root.itemsIn("")

                    SidebarItem {}
                }
            }
        }
    }

    component SidebarItem: Rectangle {
        id: entry

        required property var modelData
        readonly property int shownIndex: root.shownItems.indexOf(entry.modelData)
        readonly property bool highlighted: root.current === entry.shownIndex

        Layout.fillWidth: true
        implicitHeight: 36
        radius: 8
        color: area.pressed ? Theme.border : entry.highlighted ? Theme.hover : "transparent"

        RowLayout {
            anchors {
                fill: parent
                leftMargin: 10
                rightMargin: 10
            }
            spacing: 12

            Icon {
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                source: entry.modelData.icon
                sourceSize: Qt.size(16, 16)
                fillMode: Image.PreserveAspectFit
                smooth: true
                opacity: entry.highlighted ? 1 : 0.6
            }

            Text {
                Layout.fillWidth: true
                text: entry.modelData.label
                font.pixelSize: 13
                color: entry.highlighted ? Theme.adapt("#ffffff") : Theme.text
                elide: Text.ElideRight
            }
        }

        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            // Hover moves the highlight, so the keys carry on from there
            onEntered: root.current = entry.shownIndex
            onExited: if (root.current === entry.shownIndex) root.current = -1
            onClicked: root.activate(entry.modelData)
        }
    }
}
