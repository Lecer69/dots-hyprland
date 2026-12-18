import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.calendar

// Compact month view in the right sidebar
Rectangle {
    id: root

    property bool open: false
    signal calendarRequested()
    signal remindersRequested()

    radius: 12
    color: Theme.panelSurface
    border.color: Theme.border
    border.width: 1

    PanelBackdrop {}

    CalendarState {
        id: calendarState
    }

    readonly property var monthNames: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property var dayNames: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var dayNamesFull: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    property date today: new Date()
    property int viewYear: today.getFullYear()
    property int viewMonth: today.getMonth()
    property date selectedDate: today

    readonly property string monthLabel: root.monthNames[root.viewMonth] + " " + root.viewYear
    readonly property var selectedNotes: calendarState.notesFor(root.selectedDate)

    readonly property var cells: {
        const first = new Date(root.viewYear, root.viewMonth, 1);
        const startOffset = first.getDay();
        const result = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(root.viewYear, root.viewMonth, 1 - startOffset + i);
            result.push({
                day: d.getDate(),
                inMonth: d.getMonth() === root.viewMonth,
                isToday: d.getFullYear() === root.today.getFullYear()
                    && d.getMonth() === root.today.getMonth()
                    && d.getDate() === root.today.getDate(),
                isSelected: d.getFullYear() === root.selectedDate.getFullYear()
                    && d.getMonth() === root.selectedDate.getMonth()
                    && d.getDate() === root.selectedDate.getDate(),
                date: d
            });
        }
        return result;
    }

    onOpenChanged: {
        if (!root.open)
            return;
        const t = new Date();
        if (root.today.toDateString() !== t.toDateString())
            root.today = t;
        if (root.selectedDate.toDateString() !== t.toDateString())
            root.selectedDate = t;
        if (root.viewYear !== t.getFullYear() || root.viewMonth !== t.getMonth()) {
            root.viewYear = t.getFullYear();
            root.viewMonth = t.getMonth();
        }
    }

    function shiftMonth(delta: int): void {
        let m = root.viewMonth + delta;
        let y = root.viewYear;
        if (m < 0) {
            m = 11;
            y--;
        } else if (m > 11) {
            m = 0;
            y++;
        }
        root.viewMonth = m;
        root.viewYear = y;
    }

    function selectDay(d: date): void {
        root.selectedDate = d;
        root.viewYear = d.getFullYear();
        root.viewMonth = d.getMonth();
    }

    function moveDays(days: int): void {
        const d = new Date(root.selectedDate);
        d.setDate(d.getDate() + days);
        root.selectDay(d);
    }

    function moveMonths(delta: int): void {
        const s = root.selectedDate;
        const lastDay = new Date(s.getFullYear(), s.getMonth() + delta + 1, 0).getDate();
        root.selectDay(new Date(s.getFullYear(), s.getMonth() + delta, Math.min(s.getDate(), lastDay)));
    }

    function goToday(): void {
        const t = new Date();
        root.today = t;
        root.selectDay(t);
    }

    // Moves the "today" highlight at midnight
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: {
            const t = new Date();
            if (t.toDateString() !== root.today.toDateString())
                root.today = t;
        }
    }

    Item {
        id: contentRoot

        anchors.fill: parent
        anchors.topMargin: 10
        anchors.bottomMargin: 12
        anchors.leftMargin: 14
        anchors.rightMargin: 14

        RowLayout {
            id: headerRow

            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 24
            spacing: 2

            NavButton {
                label: "‹"
                onClicked: root.shiftMonth(-1)
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.monthLabel
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.text
            }

            NavButton {
                label: "›"
                onClicked: root.shiftMonth(1)
            }

            Item { width: 4; height: 1 }

            SidebarIconButton {
                icon: "../icons/alarm.svg"
                onClicked: root.remindersRequested()
            }

            SidebarIconButton {
                icon: "../icons/calendar.svg"
                onClicked: root.calendarRequested()
            }
        }

        Row {
            id: weekdaysRow

            anchors.top: headerRow.bottom
            anchors.topMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 3

            Repeater {
                model: root.dayNames

                Item {
                    required property string modelData

                    width: (weekdaysRow.width - 6 * weekdaysRow.spacing) / 7
                    height: 14

                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData
                        font.pixelSize: 10
                        color: Theme.textDim
                    }
                }
            }
        }

        Grid {
            id: dayGrid

            anchors.top: weekdaysRow.bottom
            anchors.topMargin: 4
            anchors.left: parent.left
            anchors.right: parent.right

            columns: 7
            rowSpacing: 3
            columnSpacing: 3

            activeFocusOnTab: true
            Keys.onLeftPressed: root.moveDays(-1)
            Keys.onRightPressed: root.moveDays(1)
            Keys.onUpPressed: root.moveDays(-7)
            Keys.onDownPressed: root.moveDays(7)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_PageUp)
                    root.moveMonths(-1);
                else if (event.key === Qt.Key_PageDown)
                    root.moveMonths(1);
                else if (event.key === Qt.Key_T || event.key === Qt.Key_Home)
                    root.goToday();
                else
                    return;
                event.accepted = true;
            }

            Repeater {
                model: 42

                Rectangle {
                    id: cell

                    required property int index
                    readonly property var info: root.cells[index]

                    width: (dayGrid.width - 6 * dayGrid.columnSpacing) / 7
                    height: 30
                    radius: 6
                    color: info.isToday ? Theme.text
                        : info.isSelected ? (dayGrid.activeFocus ? Theme.fill("#2a2a2a") : Theme.border)
                        : cellHover.containsMouse ? Theme.hover : "transparent"
                    border.width: info.isSelected && dayGrid.activeFocus ? 1 : 0
                    border.color: Theme.textDim

                    Text {
                        anchors.centerIn: parent
                        text: cell.info.day
                        font.pixelSize: 12
                        font.weight: cell.info.isToday ? Font.DemiBold : Font.Normal
                        color: cell.info.isToday
                            ? Theme.panel
                            : cell.info.inMonth ? Theme.text : Theme.adapt("#4a4a4a")
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        width: 3
                        height: 3
                        radius: 1.5
                        visible: calendarState.hasNotes(cell.info.date)
                        color: cell.info.isToday
                            ? Theme.panel
                            : cell.info.inMonth ? Theme.adapt("#808080") : Theme.adapt("#3a3a3a")
                    }

                    MouseArea {
                        id: cellHover

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectDay(cell.info.date)
                    }
                }
            }
        }

        RowLayout {
            id: selectedHeader

            anchors.top: dayGrid.bottom
            anchors.topMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right
            height: 16

            Text {
                Layout.fillWidth: true
                text: root.dayNamesFull[root.selectedDate.getDay()] + ", "
                    + root.selectedDate.getDate() + " "
                    + root.monthNames[root.selectedDate.getMonth()]
                color: Theme.textDim
                font.pixelSize: 11
                font.weight: Font.Medium
            }

            Text {
                text: root.selectedNotes.length > 0
                    ? root.selectedNotes.length + (root.selectedNotes.length === 1 ? " note" : " notes")
                    : ""
                color: Theme.textDim
                font.pixelSize: 11
            }
        }

        Item {
            id: notesArea

            anchors.top: selectedHeader.bottom
            anchors.topMargin: 6
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            Flickable {
                anchors.fill: parent
                visible: root.selectedNotes.length > 0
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
                            height: Math.max(28, noteText.implicitHeight + 10)
                            radius: 6
                            color: "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 4
                                anchors.rightMargin: 4
                                spacing: 8

                                Rectangle {
                                    Layout.preferredWidth: 5
                                    Layout.preferredHeight: 5
                                    radius: 2.5
                                    color: Theme.adapt("#808080")
                                }

                                Text {
                                    visible: (noteRow.modelData.time ?? "") !== ""
                                    text: noteRow.modelData.time ?? ""
                                    color: Theme.textDim
                                    font.pixelSize: 11
                                    font.features: { "tnum": 1 }
                                }

                                Text {
                                    id: noteText

                                    Layout.fillWidth: true
                                    text: noteRow.modelData.text
                                    color: Theme.text
                                    font.pixelSize: 11
                                    wrapMode: Text.Wrap
                                    elide: Text.ElideRight
                                    maximumLineCount: 2
                                }
                            }
                        }
                    }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 6
                visible: root.selectedNotes.length === 0
                text: "No notes"
                color: Theme.textDim
                font.pixelSize: 11
            }
        }
    }

    component NavButton: Item {
        id: button

        property string label: ""
        signal clicked()

        implicitWidth: 24
        implicitHeight: 24
        activeFocusOnTab: true
        Keys.onSpacePressed: button.clicked()
        Keys.onReturnPressed: button.clicked()
        Keys.onEnterPressed: button.clicked()

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: buttonHover.containsMouse || button.activeFocus ? Theme.hover : "transparent"
        }

        Text {
            anchors.centerIn: parent
            text: button.label
            font.pixelSize: 17
            color: buttonHover.containsMouse || button.activeFocus ? Theme.adapt("#ffffff") : Theme.adapt("#808080")
        }

        MouseArea {
            id: buttonHover

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }
}
