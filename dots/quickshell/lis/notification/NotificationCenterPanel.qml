import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common

Rectangle {
    id: root

    readonly property Item initialFocus: historyList

    // Groups past this show their newest few until opened
    readonly property int groupPreview: 3
    // appName -> true
    property var openGroups: ({})
    // uid -> true
    property var openEntries: ({})

    // One list for Up/Down: each group's header, its notifications, then "show more"
    readonly property var rows: {
        const out = []
        for (const group of NotificationHistory.groups) {
            const open = root.openGroups[group.appName] === true
            out.push({ key: "g:" + group.appName, kind: "group", group: group })
            const shown = open ? group.entries : group.entries.slice(0, root.groupPreview)
            for (const entry of shown)
                out.push({ key: "e:" + entry.uid, kind: "entry", entry: entry, expanded: root.openEntries[entry.uid] === true })
            if (group.entries.length > root.groupPreview)
                out.push({ key: "m:" + group.appName, kind: "more", group: group, open: open })
        }
        return out
    }

    // The current row follows inserts; start from the newest
    function showNewest(): void {
        historyList.currentIndex = 0
        historyList.positionViewAtBeginning()
    }

    function _flip(map: var, key: var): var {
        const next = Object.assign({}, map)
        if (next[key]) delete next[key]
        else next[key] = true
        return next
    }

    function activate(row: var): void {
        if (row.kind === "entry") root.openEntries = root._flip(root.openEntries, row.entry.uid)
        else if (row.kind === "more" || (row.kind === "group" && row.group.entries.length > root.groupPreview))
            root.openGroups = root._flip(root.openGroups, row.group.appName)
    }

    function remove(row: var): void {
        if (row.kind === "entry") NotificationHistory.remove(row.entry.uid)
        else NotificationHistory.clearApp(row.group.appName)
    }

    signal closeRequested()

    radius: 12
    color: Theme.panelSurface
    clip: true
    border.color: Theme.border
    border.width: 1

    PanelBackdrop {}

    Item {
        id: header

        width: parent.width
        height: 56

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 24
            anchors.verticalCenter: parent.verticalCenter
            text: "Notifications"
            font.pixelSize: 15
            font.weight: Font.DemiBold
            color: Theme.adapt("#ffffff")
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 24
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
                onClicked: root.closeRequested()
            }
        }
    }

    ColumnLayout {
        id: bodyLayout

        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        anchors.topMargin: 0
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: "Do Not Disturb"
                    color: Theme.text
                    font.pixelSize: 13
                }

                Text {
                    text: NotificationState.dndText
                    color: Theme.textDim
                    font.pixelSize: 11
                }
            }

            PanelButton {
                visible: !NotificationState.dnd
                text: "1 Hour"
                onClicked: NotificationState.dndFor(60)
            }

            PanelButton {
                visible: !NotificationState.dnd
                text: "Until " + NotificationState.minutesText(NotificationState.morning)
                onClicked: NotificationState.dndUntilMorning()
            }

            PanelButton {
                text: NotificationState.dnd ? "Turn Off" : "On"
                onClicked: NotificationState.setDnd(!NotificationState.dnd)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.border
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: historyList

                anchors.fill: parent
                spacing: 2
                clip: true
                visible: count > 0
                // Up/Down are the list's own
                activeFocusOnTab: true

                model: ScriptModel {
                    values: root.rows
                    objectProp: "key"
                }

                delegate: Item {
                    id: row

                    required property var modelData
                    required property int index

                    width: historyList.width
                    implicitHeight: loader.implicitHeight
                    height: implicitHeight

                    Keys.onDeletePressed: root.remove(row.modelData)
                    Keys.onReturnPressed: root.activate(row.modelData)
                    Keys.onEnterPressed: root.activate(row.modelData)
                    Keys.onSpacePressed: root.activate(row.modelData)
                    Keys.onPressed: event => {
                        if (!event.matches(StandardKey.Copy))
                            return
                        const text = loader.item?.copyText ?? ""
                        if (text !== "")
                            Quickshell.execDetached(["wl-copy", "--", text])
                        event.accepted = true
                    }

                    Loader {
                        id: loader

                        width: parent.width
                        sourceComponent: row.modelData.kind === "group" ? groupHeader
                            : row.modelData.kind === "more" ? moreRow
                            : entryRow
                    }

                    Component {
                        id: groupHeader

                        Rectangle {
                            implicitHeight: 32
                            radius: 6
                            color: row.activeFocus ? Theme.hover : "transparent"

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.right: clearButton.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: (row.modelData.group.appName || "Unknown") + "  ·  " + row.modelData.group.entries.length
                                color: Theme.adapt("#808080")
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            Text {
                                id: clearButton

                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Clear"
                                color: clearGroupHover.containsMouse ? Theme.text : Theme.textDim
                                font.pixelSize: 12

                                MouseArea {
                                    id: clearGroupHover

                                    anchors.fill: parent
                                    anchors.margins: -6
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.remove(row.modelData)
                                }
                            }
                        }
                    }

                    Component {
                        id: entryRow

                        NotificationCenterItem {
                            entry: row.modelData.entry
                            expanded: row.modelData.expanded
                            focused: row.activeFocus
                            onDismissed: root.remove(row.modelData)
                            onToggled: root.activate(row.modelData)
                            onSelectionStarted: row.forceActiveFocus()
                        }
                    }

                    Component {
                        id: moreRow

                        Rectangle {
                            implicitHeight: 28
                            radius: 6
                            color: moreHover.containsMouse || row.activeFocus ? Theme.hover : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: row.modelData.open ? "Show less"
                                    : "Show " + (row.modelData.group.entries.length - root.groupPreview) + " more"
                                color: Theme.textDim
                                font.pixelSize: 12
                            }

                            MouseArea {
                                id: moreHover

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.activate(row.modelData)
                            }
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                text: "No notifications"
                color: Theme.textDim
                font.pixelSize: 13
                visible: historyList.count === 0
            }
        }

        PanelButton {
            Layout.alignment: Qt.AlignRight
            visible: historyList.count > 0
            text: "Clear all"
            onClicked: NotificationHistory.clear()
        }
    }
}
