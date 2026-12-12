pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.settings.components

// Daily reminders: add one with a time, toggle it, or delete it
PanelFrame {
    id: root

    readonly property Item initialFocus: textInput
    // By time, then in the order they were added
    readonly property var sorted: ReminderService.reminders.slice()
        .sort((a, b) => a.time.localeCompare(b.time) || a.id - b.id)
    readonly property bool canAdd: textInput.text.trim() !== "" && ReminderService.validTime(timeInput.text)

    title: "Reminders"
    subtitle: root.sorted.length > 0 ? root.sorted.length + (root.sorted.length === 1 ? " reminder" : " reminders") : ""

    function add(): void {
        if (!ReminderService.add(textInput.text, timeInput.text))
            return;

        textInput.text = "";
        textInput.forceActiveFocus();
    }

    function commitTime(id: real, field: TextInput, current: string): void {
        if (!ReminderService.validTime(field.text)) {
            field.text = current;
            return;
        }

        ReminderService.setTime(id, field.text);
        field.text = ReminderService.normalizeTime(field.text);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 8
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        anchors.bottomMargin: 24
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 32
                radius: 6
                color: Theme.hover

                TextInput {
                    id: textInput

                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    selectionColor: Theme.fill("#333333")
                    selectedTextColor: Theme.adapt("#ffffff")
                    font.pixelSize: 12
                    clip: true
                    selectByMouse: true
                    activeFocusOnTab: true

                    onAccepted: root.add()
                    Keys.onDownPressed: KeyNav.step(textInput, true, "reminders")

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: textInput.text === ""
                        text: "Reminder"
                        color: Theme.textDim
                        font.pixelSize: 12
                    }
                }
            }

            TextBox {
                id: timeInput

                Layout.preferredWidth: 76
                placeholder: "HH:MM"
                listRow: "reminders"
                onAccepted: {
                    if (ReminderService.validTime(timeInput.text))
                        timeInput.text = ReminderService.normalizeTime(timeInput.text);
                    root.add();
                }
            }

            PanelButton {
                text: "Add"
                enabled: root.canAdd
                activeFocusOnTab: root.canAdd
                onClicked: root.add()
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Flickable {
                id: flick

                anchors.fill: parent
                contentWidth: width
                contentHeight: column.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick

                Column {
                    id: column

                    width: flick.width
                    spacing: 2

                    Repeater {
                        model: ScriptModel {
                            values: root.sorted
                            objectProp: "id"
                        }

                        delegate: Rectangle {
                            id: row

                            required property var modelData

                            width: column.width
                            height: 56
                            radius: 8
                            color: rowArea.containsMouse ? Theme.hover : "transparent"

                            MouseArea {
                                id: rowArea

                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.NoButton
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 4
                                anchors.rightMargin: 4
                                spacing: 10

                                TextInput {
                                    id: timeField

                                    Layout.preferredWidth: 54
                                    text: row.modelData.time
                                    color: row.modelData.enabled ? Theme.text : Theme.textDim
                                    selectionColor: Theme.fill("#333333")
                                    selectedTextColor: Theme.adapt("#ffffff")
                                    font.pixelSize: 17
                                    font.weight: Font.DemiBold
                                    verticalAlignment: TextInput.AlignVCenter
                                    selectByMouse: true
                                    activeFocusOnTab: true
                                    clip: true

                                    onEditingFinished: root.commitTime(row.modelData.id, timeField, row.modelData.time)
                                    Keys.onUpPressed: {
                                        if (!KeyNav.step(timeField, false, "reminders"))
                                            textInput.forceActiveFocus();
                                    }
                                    Keys.onDownPressed: KeyNav.step(timeField, true, "reminders")
                                }

                                TextInput {
                                    id: textField

                                    Layout.fillWidth: true
                                    text: row.modelData.text
                                    color: row.modelData.enabled ? Theme.text : Theme.textDim
                                    selectionColor: Theme.fill("#333333")
                                    selectedTextColor: Theme.adapt("#ffffff")
                                    font.pixelSize: 13
                                    verticalAlignment: TextInput.AlignVCenter
                                    selectByMouse: true
                                    activeFocusOnTab: true
                                    clip: true

                                    onTextEdited: ReminderService.setText(row.modelData.id, textField.text)
                                    onEditingFinished: {
                                        if (textField.text.trim() === "")
                                            textField.text = row.modelData.text;
                                        else
                                            ReminderService.setText(row.modelData.id, textField.text);
                                    }
                                    Keys.onUpPressed: {
                                        if (!KeyNav.step(textField, false, "reminders"))
                                            textInput.forceActiveFocus();
                                    }
                                    Keys.onDownPressed: KeyNav.step(textField, true, "reminders")
                                }

                                ToggleSwitch {
                                    id: enabledSwitch

                                    checked: row.modelData.enabled
                                    onToggled: value => ReminderService.setEnabled(row.modelData.id, value)
                                    Keys.onUpPressed: KeyNav.step(enabledSwitch, false, "reminders")
                                    Keys.onDownPressed: KeyNav.step(enabledSwitch, true, "reminders")
                                }

                                Item {
                                    id: deleteButton

                                    width: 22
                                    height: 22
                                    activeFocusOnTab: true

                                    function remove(): void {
                                        const wasFocused = deleteButton.activeFocus;
                                        ReminderService.remove(row.modelData.id);
                                        if (wasFocused)
                                            textInput.forceActiveFocus();
                                    }

                                    Keys.onReturnPressed: deleteButton.remove()
                                    Keys.onEnterPressed: deleteButton.remove()
                                    Keys.onSpacePressed: deleteButton.remove()
                                    Keys.onUpPressed: {
                                        if (!KeyNav.step(deleteButton, false, "reminders"))
                                            textInput.forceActiveFocus();
                                    }
                                    Keys.onDownPressed: KeyNav.step(deleteButton, true, "reminders")

                                    Text {
                                        anchors.centerIn: parent
                                        text: "✕"
                                        font.pixelSize: 12
                                        color: deleteButton.activeFocus || deleteHover.containsMouse
                                            ? Theme.adapt("#dddddd") : Theme.adapt("#666666")
                                    }

                                    MouseArea {
                                        id: deleteHover

                                        anchors.fill: parent
                                        anchors.margins: -6
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: deleteButton.remove()
                                    }
                                }
                            }

                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.sorted.length === 0
                text: "No reminders yet"
                color: Theme.textDim
                font.pixelSize: 13
            }
        }
    }
}
