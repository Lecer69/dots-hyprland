import QtQuick
import QtQuick.Layouts
import qs.common

Rectangle {
    id: root

    signal closeRequested()

    radius: 12
    color: Theme.panelSurface
    clip: true
    border.color: Theme.border
    border.width: 1

    PanelBackdrop {}

    readonly property var monthNames: ["January","February","March","April","May","June","July","August","September","October","November","December"]
    readonly property var dayNames: ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]
    readonly property var dayNamesFull: ["Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"]

    property date today: new Date()
    property int viewYear: today.getFullYear()
    property int viewMonth: today.getMonth()
    property date selectedDate: today

    readonly property string monthLabel: monthNames[viewMonth] + " " + viewYear
    readonly property var selectedNotes: calendarState.notesFor(selectedDate)

    property string newNoteRepeat: "none"

    CalendarState {
        id: calendarState
    }

    function cycleNewRepeat(): void {
        const repeats = calendarState.repeats
        root.newNoteRepeat = repeats[(repeats.indexOf(root.newNoteRepeat) + 1) % repeats.length]
    }

    function addNote(): void {
        const time = calendarState.parseTime(timeInput.text)
        if (timeInput.text.trim() !== "" && time === "") {
            timeInput.forceActiveFocus()
            timeInput.selectAll()
            return
        }
        if (noteInput.text.trim() === "") return
        calendarState.addNote(selectedDate, noteInput.text, newNoteRepeat, time)
        noteInput.text = ""
        timeInput.text = ""
        newNoteRepeat = "none"
        noteInput.forceActiveFocus()
    }

    readonly property var cells: {
        const first = new Date(viewYear, viewMonth, 1)
        const startOffset = first.getDay()
        const result = []
        for (let i = 0; i < 42; i++) {
            const d = new Date(viewYear, viewMonth, 1 - startOffset + i)
            result.push({
                day: d.getDate(),
                inMonth: d.getMonth() === viewMonth,
                isToday: d.getFullYear() === today.getFullYear()
                    && d.getMonth() === today.getMonth()
                    && d.getDate() === today.getDate(),
                isSelected: d.getFullYear() === selectedDate.getFullYear()
                    && d.getMonth() === selectedDate.getMonth()
                    && d.getDate() === selectedDate.getDate(),
                date: d
            })
        }
        return result
    }

    function shiftMonth(delta: int): void {
        let m = viewMonth + delta
        let y = viewYear
        if (m < 0) {
            m = 11
            y--
        } else if (m > 11) {
            m = 0
            y++
        }
        viewMonth = m
        viewYear = y
    }

    readonly property Item initialFocus: dayGrid

    function selectDay(d: date): void {
        root.selectedDate = d
        root.viewYear = d.getFullYear()
        root.viewMonth = d.getMonth()
    }

    function moveDays(days: int): void {
        const d = new Date(root.selectedDate)
        d.setDate(d.getDate() + days)
        root.selectDay(d)
    }

    // The same day, or the month's last day when that's shorter
    function moveMonths(delta: int): void {
        const s = root.selectedDate
        const lastDay = new Date(s.getFullYear(), s.getMonth() + delta + 1, 0).getDate()
        root.selectDay(new Date(s.getFullYear(), s.getMonth() + delta, Math.min(s.getDate(), lastDay)))
    }

    function goToday(): void {
        const t = new Date()
        today = t
        selectedDate = t
        viewYear = t.getFullYear()
        viewMonth = t.getMonth()
    }

    // Moves the "today" highlight at midnight
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: {
            const t = new Date()
            if (t.toDateString() !== root.today.toDateString())
                root.today = t
        }
    }

    // Click shield, so the backdrop doesn't close the window; the header is left for dragging
    MouseArea {
        anchors.fill: parent
        anchors.topMargin: header.height
        onClicked: mouse.accepted = true
    }

    Item {
        id: header

        width: parent.width
        height: 56

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 24
            anchors.verticalCenter: parent.verticalCenter
            text: "Calendar"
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
        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        anchors.topMargin: 8
        spacing: 14

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 28

            Item {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28

                activeFocusOnTab: true
                Keys.onSpacePressed: root.shiftMonth(-1)
                Keys.onReturnPressed: root.shiftMonth(-1)
                Keys.onEnterPressed: root.shiftMonth(-1)

                Text {
                    anchors.centerIn: parent
                    text: "‹"
                    font.pixelSize: 18
                    color: prevHover.containsMouse || parent.activeFocus ? Theme.adapt("#ffffff") : Theme.adapt("#808080")
                }

                MouseArea {
                    id: prevHover

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.shiftMonth(-1)
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                text: root.monthLabel
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: Theme.text
            }

            Rectangle {
                id: todayButton

                anchors.right: nextBtn.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: todayLabel.implicitWidth + 20
                height: 28
                radius: 6
                color: todayHover.pressed ? Theme.fill("#333333") : todayHover.containsMouse || todayButton.activeFocus ? Theme.fill("#2a2a2a") : Theme.border

                activeFocusOnTab: true
                Keys.onSpacePressed: root.goToday()
                Keys.onReturnPressed: root.goToday()
                Keys.onEnterPressed: root.goToday()

                Text {
                    id: todayLabel

                    anchors.centerIn: parent
                    text: "Today"
                    color: Theme.text
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: todayHover

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.goToday()
                }
            }

            Item {
                id: nextBtn

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28

                activeFocusOnTab: true
                Keys.onSpacePressed: root.shiftMonth(1)
                Keys.onReturnPressed: root.shiftMonth(1)
                Keys.onEnterPressed: root.shiftMonth(1)

                Text {
                    anchors.centerIn: parent
                    text: "›"
                    font.pixelSize: 18
                    color: nextHover.containsMouse || nextBtn.activeFocus ? Theme.adapt("#ffffff") : Theme.adapt("#808080")
                }

                MouseArea {
                    id: nextHover

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.shiftMonth(1)
                }
            }
        }

        Row {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: root.dayNames

                Item {
                    required property string modelData

                    width: (dayGrid.width - 6 * 4) / 7
                    height: 16

                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData
                        font.pixelSize: 11
                        color: Theme.textDim
                    }
                }
            }
        }

        Grid {
            id: dayGrid

            Layout.fillWidth: true
            columns: 7
            rowSpacing: 4
            columnSpacing: 4

            // One Tab stop for the whole month
            activeFocusOnTab: true
            Keys.onLeftPressed: root.moveDays(-1)
            Keys.onRightPressed: root.moveDays(1)
            Keys.onUpPressed: root.moveDays(-7)
            Keys.onDownPressed: root.moveDays(7)
            Keys.onReturnPressed: noteInput.forceActiveFocus()
            Keys.onEnterPressed: noteInput.forceActiveFocus()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_PageUp)
                    root.moveMonths(-1)
                else if (event.key === Qt.Key_PageDown)
                    root.moveMonths(1)
                else if (event.key === Qt.Key_T || event.key === Qt.Key_Home)
                    root.goToday()
                else
                    return
                event.accepted = true
            }

            Repeater {
                model: root.cells

                Rectangle {
                    id: cell

                    required property var modelData

                    width: (dayGrid.width - 6 * dayGrid.columnSpacing) / 7
                    height: 44
                    radius: 8
                    color: modelData.isToday ? Theme.text
                        : modelData.isSelected ? (dayGrid.activeFocus ? Theme.adapt("#2a2a2a") : Theme.border)
                        : cellHover.containsMouse ? Theme.hover : "transparent"
                    // The keyboard's day, even when it's today
                    border.width: modelData.isSelected && dayGrid.activeFocus ? 1 : 0
                    border.color: Theme.textDim

                    Text {
                        anchors.centerIn: parent
                        text: cell.modelData.day
                        font.pixelSize: 13
                        font.weight: cell.modelData.isToday ? Font.DemiBold : Font.Normal
                        color: cell.modelData.isToday
                            ? Theme.panel
                            : cell.modelData.inMonth ? Theme.text : Theme.adapt("#4a4a4a")
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        width: 4
                        height: 4
                        radius: 2
                        visible: calendarState.hasNotes(cell.modelData.date)
                        color: cell.modelData.isToday
                            ? Theme.panel
                            : cell.modelData.inMonth ? Theme.adapt("#808080") : Theme.adapt("#3a3a3a")
                    }

                    MouseArea {
                        id: cellHover

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectedDate = cell.modelData.date
                    }
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 18

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: root.dayNamesFull[root.selectedDate.getDay()] + ", "
                    + root.selectedDate.getDate() + " "
                    + root.monthNames[root.selectedDate.getMonth()] + " "
                    + root.selectedDate.getFullYear()
                color: Theme.textDim
                font.pixelSize: 12
                font.weight: Font.Medium
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.selectedNotes.length > 0
                    ? root.selectedNotes.length + (root.selectedNotes.length === 1 ? " note" : " notes")
                    : ""
                color: Theme.textDim
                font.pixelSize: 12
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Flickable {
                anchors.fill: parent
                contentWidth: width
                contentHeight: notesColumn.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick

                Column {
                    id: notesColumn

                    width: parent.width
                    spacing: 4

                    Repeater {
                        model: root.selectedNotes

                        Rectangle {
                            id: noteRow

                            required property var modelData

                            width: notesColumn.width
                            height: Math.max(36, noteText.implicitHeight + 16)
                            radius: 8
                            color: noteHover.hovered || noteRow.activeFocus ? Theme.hover : "transparent"

                            readonly property bool listRow: true
                            activeFocusOnTab: true
                            Keys.onUpPressed: KeyNav.step(noteRow, false)
                            Keys.onDownPressed: KeyNav.step(noteRow, true)
                            Keys.onSpacePressed: calendarState.cycleRepeat(noteRow.modelData.id)
                            Keys.onDeletePressed: {
                                if (!KeyNav.step(noteRow, true) && !KeyNav.step(noteRow, false))
                                    dayGrid.forceActiveFocus()
                                calendarState.removeNote(noteRow.modelData.id)
                            }

                            HoverHandler {
                                id: noteHover
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 6
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 6
                                    Layout.preferredHeight: 6
                                    radius: 3
                                    color: Theme.adapt("#808080")
                                }

                                Text {
                                    visible: (noteRow.modelData.time ?? "") !== ""
                                    text: noteRow.modelData.time ?? ""
                                    color: Theme.textDim
                                    font.pixelSize: 13
                                    font.features: { "tnum": 1 }
                                }

                                Text {
                                    id: noteText

                                    Layout.fillWidth: true
                                    text: noteRow.modelData.text
                                    color: Theme.text
                                    font.pixelSize: 13
                                    wrapMode: Text.Wrap
                                }

                                // Shown when set or on hover; a click steps through the repeats
                                Rectangle {
                                    readonly property string repeat: calendarState.repeatOf(noteRow.modelData)

                                    Layout.preferredWidth: repeatLabel.implicitWidth + 16
                                    Layout.preferredHeight: 22
                                    radius: 6
                                    opacity: repeat !== "none" || noteHover.hovered || noteRow.activeFocus ? 1 : 0
                                    color: repeat !== "none" ? Theme.fill("#262626") : "transparent"

                                    Text {
                                        id: repeatLabel

                                        anchors.centerIn: parent
                                        text: parent.repeat === "none" ? "Repeat" : calendarState.repeatNames[parent.repeat]
                                        font.pixelSize: 11
                                        color: parent.repeat !== "none" ? Theme.adapt("#ffffff")
                                             : repeatHover.containsMouse ? Theme.adapt("#cccccc") : Theme.adapt("#808080")
                                    }

                                    MouseArea {
                                        id: repeatHover

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: calendarState.cycleRepeat(noteRow.modelData.id)
                                    }
                                }

                                Item {
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26

                                    Text {
                                        anchors.centerIn: parent
                                        text: "✕"
                                        font.pixelSize: 11
                                        color: delHover.containsMouse ? Theme.adapt("#dddddd") : Theme.adapt("#666666")
                                    }

                                    MouseArea {
                                        id: delHover

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: calendarState.removeNote(noteRow.modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.selectedNotes.length === 0
                text: "No notes for this day"
                color: Theme.textDim
                font.pixelSize: 13
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            radius: 8
            color: Theme.hover

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                TextInput {
                    id: noteInput

                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    color: Theme.text
                    font.pixelSize: 13
                    clip: true
                    selectByMouse: true
                    activeFocusOnTab: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Add a note…"
                        color: Theme.textDim
                        font.pixelSize: 13
                        visible: noteInput.text.length === 0
                    }

                    Keys.onReturnPressed: root.addNote()
                    Keys.onEnterPressed: root.addNote()
                }

                // Optional; a timed note reminds
                TextInput {
                    id: timeInput

                    Layout.preferredWidth: 44
                    Layout.alignment: Qt.AlignVCenter
                    color: timeInput.text.trim() === "" || calendarState.parseTime(timeInput.text) !== "" ? Theme.text : Theme.textDim
                    font.pixelSize: 13
                    font.features: { "tnum": 1 }
                    maximumLength: 5
                    clip: true
                    selectByMouse: true
                    activeFocusOnTab: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Time"
                        color: Theme.textDim
                        font.pixelSize: 13
                        visible: timeInput.text.length === 0
                    }

                    Keys.onReturnPressed: root.addNote()
                    Keys.onEnterPressed: root.addNote()
                }

                Rectangle {
                    id: newRepeat

                    readonly property bool set: root.newNoteRepeat !== "none"

                    Layout.preferredWidth: newRepeatLabel.implicitWidth + 16
                    Layout.preferredHeight: 22
                    radius: 6
                    color: newRepeat.set ? (newRepeat.activeFocus ? Theme.fill("#333333") : Theme.fill("#262626"))
                        : newRepeat.activeFocus ? Theme.border : "transparent"

                    activeFocusOnTab: true
                    Keys.onSpacePressed: root.cycleNewRepeat()
                    Keys.onReturnPressed: root.cycleNewRepeat()
                    Keys.onEnterPressed: root.cycleNewRepeat()

                    Text {
                        id: newRepeatLabel

                        anchors.centerIn: parent
                        text: newRepeat.set ? calendarState.repeatNames[root.newNoteRepeat] : "Repeat"
                        font.pixelSize: 11
                        color: newRepeat.set ? Theme.adapt("#ffffff")
                             : newRepeatHover.containsMouse ? Theme.adapt("#cccccc") : Theme.adapt("#808080")
                    }

                    MouseArea {
                        id: newRepeatHover

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.cycleNewRepeat()
                    }
                }

                Text {
                    text: "+"
                    font.pixelSize: 16
                    color: addHover.containsMouse ? Theme.adapt("#ffffff") : Theme.adapt("#808080")

                    MouseArea {
                        id: addHover

                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.addNote()
                    }
                }
            }
        }

    }

}