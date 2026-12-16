pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.bar
import qs.common
import qs.phone
import qs.todo

// Daily tasks and undone important ones, over the panel shortcuts and device status
Item {
    id: root

    property bool shown: false

    readonly property var daily: TodoService.listed(TodoService.dailyList)
    // Daily ones are listed already
    readonly property var important: TodoService.tasks.filter(t => t.important && !t.done && t.list !== TodoService.dailyList)
    // Arrows start from here, as nothing is picked on opening
    readonly property Item initialFocus: root

    signal todoRequested()
    signal closeRequested()

    onShownChanged: {
        if (root.shown) {
            todayPanel.subtitle = Qt.formatDate(new Date(), "dddd, d MMMM");
            flick.contentY = 0;
            powerPlan.running = true;
        }
    }

    Keys.onDownPressed: KeyNav.step(root, true, "sidebarTasks")
    Keys.onUpPressed: KeyNav.step(root, false, "sidebarTasks")
    Keys.onLeftPressed: tileRow.focusFromOutside()
    Keys.onRightPressed: tileRow.focusFromOutside()

    // Stays empty without power-profiles-daemon
    Process {
        id: powerPlan

        property string name: ""

        command: ["sh", "-c", "powerprofilesctl get 2>/dev/null"]

        stdout: StdioCollector {
            onStreamFinished: powerPlan.name = text.trim()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        PanelFrame {
            id: todayPanel

            Layout.fillWidth: true
            Layout.fillHeight: true
            title: "Today"
            onCloseRequested: root.closeRequested()

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.bottomMargin: 16
                spacing: 12

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Flickable {
                        id: flick

                        anchors.fill: parent
                        contentWidth: width
                        contentHeight: tasks.height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.VerticalFlick

                        Column {
                            id: tasks

                            width: flick.width
                            spacing: 2

                            SectionTitle {
                                width: tasks.width
                                visible: root.daily.length > 0
                                title: "Daily"
                                count: root.daily.filter(t => t.done).length + "/" + root.daily.length
                            }

                            Repeater {
                                // Keyed, so a ticked row keeps the keyboard
                                model: ScriptModel {
                                    values: root.daily
                                    objectProp: "id"
                                }

                                delegate: TaskRow {
                                    required property var modelData

                                    width: tasks.width
                                    task: modelData
                                }
                            }

                            SectionTitle {
                                width: tasks.width
                                visible: root.important.length > 0
                                topPadding: root.daily.length > 0 ? 14 : 0
                                title: "Important"
                                count: root.important.length
                            }

                            Repeater {
                                model: ScriptModel {
                                    values: root.important
                                    objectProp: "id"
                                }

                                delegate: TaskRow {
                                    required property var modelData

                                    width: tasks.width
                                    task: modelData
                                    leavesWhenDone: true
                                    fallback: root
                                }
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: root.daily.length === 0 && root.important.length === 0
                        text: "Nothing for today"
                        color: Theme.textDim
                        font.pixelSize: 13
                    }
                }

                Text {
                    Layout.leftMargin: 8
                    text: "Open To-do"
                    color: todoArea.containsMouse || activeFocus ? Theme.adapt("#dddddd") : Theme.adapt("#666666")
                    font.pixelSize: 12

                    activeFocusOnTab: true
                    Keys.onSpacePressed: root.todoRequested()
                    Keys.onReturnPressed: root.todoRequested()
                    Keys.onEnterPressed: root.todoRequested()

                    MouseArea {
                        id: todoArea

                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.todoRequested()
                    }
                }
            }
        }

        Rectangle {
            id: panelsPanel

            Layout.fillWidth: true
            implicitHeight: panelsContent.implicitHeight + 26
            radius: 12
            color: Theme.panelSurface
            border.color: Theme.border
            border.width: 1

            PanelBackdrop {}

            ColumnLayout {
                id: panelsContent

                anchors {
                    fill: parent
                    leftMargin: 16
                    rightMargin: 16
                    topMargin: 10
                    bottomMargin: 16
                }
                spacing: 6

                SectionTitle {
                    Layout.fillWidth: true
                    title: "Panels"
                }

                GridLayout {
                    id: tileRow

                    readonly property var tiles: [musicTile, phoneTile, protonTile, powerTile, todoTile, goalsTile, notesTile, activityTile]

                    columns: 4
                    columnSpacing: 8
                    rowSpacing: 8
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8

                    function focusTile(index: int): void {
                        if (index >= 0 && index < tileRow.tiles.length)
                            tileRow.tiles[index].forceActiveFocus();
                    }

                    function focusFromOutside(): void {
                        if (!tileRow.tiles.some(t => t.activeFocus))
                            tileRow.focusTile(0);
                    }

                    function moveTile(from: Item, dx: int, dy: int): void {
                        const i = tileRow.tiles.indexOf(from);
                        if (i < 0) return;
                        tileRow.focusTile(i + dx + dy * 4);
                    }

                    QuickTile {
                        id: musicTile

                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        label: "Music"
                        icon: "../icons/music.svg"
                        Keys.onLeftPressed: tileRow.moveTile(musicTile, -1, 0)
                        Keys.onRightPressed: tileRow.moveTile(musicTile, 1, 0)
                        Keys.onUpPressed: tileRow.moveTile(musicTile, 0, -1)
                        Keys.onDownPressed: tileRow.moveTile(musicTile, 0, 1)
                        onClicked: {
                            root.closeRequested();
                            musicWindow.shown = true;
                        }
                    }

                    QuickTile {
                        id: phoneTile

                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        label: "Phone"
                        icon: "../icons/phone.svg"
                        Keys.onLeftPressed: tileRow.moveTile(phoneTile, -1, 0)
                        Keys.onRightPressed: tileRow.moveTile(phoneTile, 1, 0)
                        Keys.onUpPressed: tileRow.moveTile(phoneTile, 0, -1)
                        Keys.onDownPressed: tileRow.moveTile(phoneTile, 0, 1)
                        onClicked: {
                            root.closeRequested();
                            phoneWindow.shown = true;
                        }
                    }

                    QuickTile {
                        id: protonTile

                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        label: "Proton"
                        icon: "../icons/gamepad.svg"
                        Keys.onLeftPressed: tileRow.moveTile(protonTile, -1, 0)
                        Keys.onRightPressed: tileRow.moveTile(protonTile, 1, 0)
                        Keys.onUpPressed: tileRow.moveTile(protonTile, 0, -1)
                        Keys.onDownPressed: tileRow.moveTile(protonTile, 0, 1)
                        onClicked: {
                            root.closeRequested();
                            protonWindow.shown = true;
                        }
                    }

                    QuickTile {
                        id: powerTile

                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        label: "Power"
                        icon: "../icons/battery.svg"
                        Keys.onLeftPressed: tileRow.moveTile(powerTile, -1, 0)
                        Keys.onRightPressed: tileRow.moveTile(powerTile, 1, 0)
                        Keys.onUpPressed: tileRow.moveTile(powerTile, 0, -1)
                        Keys.onDownPressed: tileRow.moveTile(powerTile, 0, 1)
                        onClicked: {
                            root.closeRequested();
                            batteryWindow.shown = true;
                        }
                    }

                    QuickTile {
                        id: todoTile

                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        label: "To-Do"
                        icon: "../icons/todo.svg"
                        Keys.onLeftPressed: tileRow.moveTile(todoTile, -1, 0)
                        Keys.onRightPressed: tileRow.moveTile(todoTile, 1, 0)
                        Keys.onUpPressed: tileRow.moveTile(todoTile, 0, -1)
                        Keys.onDownPressed: tileRow.moveTile(todoTile, 0, 1)
                        onClicked: root.todoRequested()
                    }

                    QuickTile {
                        id: goalsTile

                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        label: "Goals"
                        icon: "../icons/goals.svg"
                        Keys.onLeftPressed: tileRow.moveTile(goalsTile, -1, 0)
                        Keys.onRightPressed: tileRow.moveTile(goalsTile, 1, 0)
                        Keys.onUpPressed: tileRow.moveTile(goalsTile, 0, -1)
                        Keys.onDownPressed: tileRow.moveTile(goalsTile, 0, 1)
                        onClicked: {
                            root.closeRequested();
                            goalsWindow.shown = true;
                        }
                    }

                    QuickTile {
                        id: notesTile

                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        label: "Notes"
                        icon: "../icons/notes.svg"
                        Keys.onLeftPressed: tileRow.moveTile(notesTile, -1, 0)
                        Keys.onRightPressed: tileRow.moveTile(notesTile, 1, 0)
                        Keys.onUpPressed: tileRow.moveTile(notesTile, 0, -1)
                        Keys.onDownPressed: tileRow.moveTile(notesTile, 0, 1)
                        onClicked: {
                            root.closeRequested();
                            notesWindow.shown = true;
                        }
                    }

                    QuickTile {
                        id: activityTile

                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        label: "Activity"
                        icon: "../icons/wellbeing.svg"
                        Keys.onLeftPressed: tileRow.moveTile(activityTile, -1, 0)
                        Keys.onRightPressed: tileRow.moveTile(activityTile, 1, 0)
                        Keys.onUpPressed: tileRow.moveTile(activityTile, 0, -1)
                        Keys.onDownPressed: tileRow.moveTile(activityTile, 0, 1)
                        onClicked: {
                            root.closeRequested();
                            activityWindow.shown = true;
                        }
                    }
                }
            }
        }

        Rectangle {
            id: infoPanel

            readonly property bool hasInfo: powerPlan.name !== ""
                || BatteryData.available
                || (PhoneService.enabled && PhoneService.phone !== null)

            Layout.fillWidth: true
            visible: infoPanel.hasInfo
            implicitHeight: infoContent.implicitHeight + 24
            radius: 12
            color: Theme.panelSurface
            border.color: Theme.border
            border.width: 1

            PanelBackdrop {}

            ColumnLayout {
                id: infoContent

                anchors {
                    fill: parent
                    leftMargin: 16
                    rightMargin: 16
                    topMargin: 12
                    bottomMargin: 12
                }
                spacing: 8

                InfoRow {
                    id: powerRow

                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    visible: powerPlan.name !== ""
                    label: "Power Plan"
                    value: ({ "performance": "Performance", "balanced": "Balanced", "power-saver": "Power Saver" })[powerPlan.name] ?? powerPlan.name
                }

                InfoRow {
                    id: batteryRow

                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    visible: BatteryData.available
                    label: "Battery"
                    value: BatteryData.percent + "%" + (BatteryData.charging ? " · Charging" : "")
                }

                InfoRow {
                    id: phoneRow

                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    visible: PhoneService.enabled && PhoneService.phone !== null
                    label: "Phone"
                    value: {
                        if (!PhoneService.connected)
                            return "Not connected";
                        const stats = PhoneService.stats;
                        return stats ? stats.battery_percent + "%" + (stats.charging ? " · Charging" : "") + " · " + stats.network : "Connected";
                    }
                }
            }
        }
    }
}
