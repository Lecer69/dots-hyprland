import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.tools
import qs.common

Rectangle {
    id: root

    // WellbeingState and InternetUsageState, which keep tracking while this is closed
    required property var screenTracker
    required property var netTracker
    // 0 screen time, 1 internet usage
    property int metricMode: 0
    readonly property var tracker: metricMode === 0 ? screenTracker : netTracker
    property string title: ""
    // 0 today, 1 this week, 2 this month
    property int viewMode: 0
    readonly property Item initialFocus: viewTabs
    property var weekDays: []
    property string selectedDayKey: ""
    property var _todaySorted: []
    property var _weekSorted: []
    property var _monthSorted: []
    property var _daySortedCache: ({})
    property var currentList: {
        if (viewMode === 0)
            return _todaySorted;

        if (viewMode === 2)
            return _monthSorted;

        if (selectedDayKey === "")
            return _weekSorted;

        return _daySortedCache[selectedDayKey] || [];
    }
    property real currentMax: currentList.length > 0 ? currentList[0].amount : 1
    property real total: {
        var s = 0;
        for (var i = 0; i < currentList.length; i++) s += currentList[i].amount
        return s;
    }

    signal closeRequested()

    // Per-app colour and icon, so they aren't resolved every tick
    property var _enrichCache: ({})

    // Past either end: the whole week
    function stepDay(direction: int): void {
        const days = root.weekDays.filter(d => d.hasData === true)
        const i = days.findIndex(d => d.key === root.selectedDayKey)
        const next = i < 0 ? (direction > 0 ? 0 : days.length - 1) : i + direction
        root.selectedDayKey = next >= 0 && next < days.length ? days[next].key : ""
    }

    function _staticEnrich(name) {
        var c = root._enrichCache[name];
        if (c)
            return c;

        c = {
            "color": root.tracker.appColor(name),
            "iconName": root._guessIcon(name)
        };
        root._enrichCache[name] = c;
        return c;
    }

    function _enrich(arr) {
        var out = [];
        for (var i = 0; i < arr.length; i++) {
            var item = arr[i];
            var stat = root._staticEnrich(item.name);
            out.push({
                "name": item.name,
                "amount": item.amount,
                "color": stat.color,
                "label": root.tracker.format(item.amount),
                "isActive": item.name === root.tracker.activeApp,
                "iconName": stat.iconName
            });
        }
        return out;
    }

    property bool _todayDirty: true
    property bool _weekDirty: true
    property bool _daysDirty: true
    property bool _monthDirty: true

    function _refreshDays() {
        if (!root.tracker._loaded)
            return ;

        root.weekDays = root.tracker.weekDays();
        var cache = {};
        for (var i = 0; i < root.weekDays.length; i++) {
            var key = root.weekDays[i].key;
            cache[key] = _enrich(root.tracker.sortedApps(root.tracker.dayTotals(key)));
        }
        root._daySortedCache = cache;
        root._daysDirty = false;
    }

    function _refresh() {
        if (!root.tracker._loaded)
            return ;

        if (root.viewMode === 0) {
            _todaySorted = _enrich(root.tracker.sortedApps(root.tracker.todayTotals()));
            _todayDirty = false;
            _weekDirty = true;
            _daysDirty = true;
            _monthDirty = true;
        } else if (root.viewMode === 1) {
            _weekSorted = _enrich(root.tracker.sortedApps(root.tracker.weekTotals()));
            _weekDirty = false;
            _refreshDays();
            _todayDirty = true;
            _monthDirty = true;
        } else {
            _monthSorted = _enrich(root.tracker.sortedApps(root.tracker.monthTotals()));
            _monthDirty = false;
            _todayDirty = true;
            _weekDirty = true;
            _daysDirty = true;
        }
    }

    function _refreshCurrent() {
        if (!root.tracker._loaded)
            return ;

        if (root.viewMode === 0 && _todayDirty)
            _refresh();
        else if (root.viewMode === 1 && (_weekDirty || _daysDirty))
            _refresh();
        else if (root.viewMode === 2 && _monthDirty)
            _refresh();
    }

    onMetricModeChanged: {
        selectedDayKey = "";
        _todayDirty = _weekDirty = _daysDirty = _monthDirty = true;
        if (visible)
            _refreshCurrent();
    }

    onViewModeChanged: {
        if (viewMode === 1)
            selectedDayKey = "";
        if (visible)
            _refreshCurrent();
    }

    onVisibleChanged: {
        if (visible)
            _refreshCurrent();
    }

    function _guessIcon(appClass) {
        if (!appClass || appClass.length === 0)
            return "application-x-executable";

        // A throwing lookup would abort the refresh and empty the list
        try {
            return AppSearch.guessIcon(appClass);
        } catch (e) {
            console.warn("[usage] no icon for " + appClass + ":", e);
            return "application-x-executable";
        }
    }

    radius: 12
    color: Theme.panelSurface
    clip: true
    border.color: Theme.border
    border.width: 1

    PanelBackdrop {}

    Connections {
        function onTriggered() {
            if (root.visible)
                root._refresh();
            else
                root._todayDirty = root._weekDirty = root._daysDirty = root._monthDirty = true; // rebuilt on next show
        }

        target: root.tracker._ticker
    }

    Connections {
        function on_LoadedChanged() {
            if (root.tracker._loaded)
                root._refresh();
        }

        target: root.tracker
    }

    Item {
        id: header

        width: parent.width
        height: 56

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 24
            anchors.verticalCenter: parent.verticalCenter
            text: root.title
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

        Row {
            id: metricTabs

            spacing: 4
            activeFocusOnTab: true
            Keys.onLeftPressed: root.metricMode = Math.max(0, root.metricMode - 1)
            Keys.onRightPressed: root.metricMode = Math.min(1, root.metricMode + 1)

            Repeater {
                model: ["Screen Time", "Internet"]

                Rectangle {
                    width: metricLabel.implicitWidth + 20
                    height: 28
                    radius: 6
                    color: root.metricMode === index ? (metricTabs.activeFocus ? Theme.fill("#333333") : Theme.fill("#262626")) : "transparent"

                    Text {
                        id: metricLabel

                        anchors.centerIn: parent
                        text: modelData
                        font.pixelSize: 12
                        color: root.metricMode === index ? Theme.adapt("#ffffff")
                             : metricMa.containsMouse ? Theme.adapt("#cccccc") : Theme.adapt("#808080")
                    }

                    MouseArea {
                        id: metricMa

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.metricMode = index
                    }
                }
            }
        }

        Row {
            id: viewTabs

            spacing: 4
            activeFocusOnTab: true
            Keys.onLeftPressed: root.viewMode = Math.max(0, root.viewMode - 1)
            Keys.onRightPressed: root.viewMode = Math.min(2, root.viewMode + 1)

            Repeater {
                model: ["Today", "This Week", "This Month"]

                Rectangle {
                    width: tabLabel.implicitWidth + 20
                    height: 28
                    radius: 6
                    color: root.viewMode === index ? (viewTabs.activeFocus ? Theme.fill("#333333") : Theme.fill("#262626")) : "transparent"

                    Text {
                        id: tabLabel

                        anchors.centerIn: parent
                        text: modelData
                        font.pixelSize: 12
                        color: root.viewMode === index ? Theme.adapt("#ffffff")
                             : tabMa.containsMouse ? Theme.adapt("#cccccc") : Theme.adapt("#808080")
                    }

                    MouseArea {
                        id: tabMa

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.viewMode = index
                    }
                }
            }
        }

        Item {
            id: dayPicker

            Layout.fillWidth: true
            height: 46
            visible: root.viewMode === 1

            activeFocusOnTab: true
            Keys.onLeftPressed: root.stepDay(-1)
            Keys.onRightPressed: root.stepDay(1)

            RowLayout {
                anchors.fill: parent
                spacing: 4

                Repeater {
                    model: root.weekDays

                    Rectangle {
                        id: dayCell

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 6
                        property bool selected: root.selectedDayKey === modelData.key
                        property bool enabled_: modelData.hasData === true
                        color: selected ? (dayPicker.activeFocus ? Theme.fill("#333333") : Theme.fill("#262626"))
                            : (dayMa.containsMouse && dayCell.enabled_ ? Theme.hover : "transparent")
                        opacity: dayCell.enabled_ ? 1 : 0.35

                        Column {
                            anchors.centerIn: parent
                            spacing: 1

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                font.pixelSize: 10
                                color: dayCell.selected ? Theme.adapt("#ffffff") : (modelData.isToday ? Theme.adapt("#cccccc") : Theme.textDim)
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.dayNum
                                font.pixelSize: 12
                                font.weight: dayCell.selected || modelData.isToday ? Font.Medium : Font.Normal
                                color: dayCell.selected ? Theme.adapt("#ffffff") : (modelData.isToday ? Theme.text : Theme.adapt("#808080"))
                            }
                        }

                        MouseArea {
                            id: dayMa

                            anchors.fill: parent
                            enabled: dayCell.enabled_
                            hoverEnabled: true
                            cursorShape: dayCell.enabled_ ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.selectedDayKey = dayCell.selected ? "" : modelData.key
                        }

                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true

            Text {
                text: {
                    if (viewMode === 0)
                        return Qt.formatDate(new Date(), "dddd, MMMM d");

                    if (viewMode === 2)
                        return Qt.formatDate(new Date(), "MMMM yyyy");

                    if (selectedDayKey === "")
                        return "Past 7 days";

                    for (var i = 0; i < weekDays.length; i++) {
                        if (weekDays[i].key === selectedDayKey)
                            return Qt.formatDate(weekDays[i].date, "dddd, MMMM d");
                    }
                    return "";
                }
                color: Theme.textDim
                font.pixelSize: 12
                font.weight: Font.Medium
                Layout.fillWidth: true
            }

            Text {
                // format needs the tracker loaded
                text: root.tracker._loaded ? (root.tracker.format(root.total) + " total") : ""
                color: Theme.textDim
                font.pixelSize: 12
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                anchors.centerIn: parent
                visible: root.currentList.length === 0
                text: root.tracker._loaded ? "No usage recorded yet" : "Loading…"
                font.pixelSize: 13
                color: Theme.textDim
            }

            ScrollView {
                anchors.fill: parent
                visible: root.currentList.length > 0
                clip: true
                ScrollBar.vertical.policy: ScrollBar.AlwaysOff

                Column {
                    id: appColumn

                    width: parent.width
                    spacing: 14

                    Repeater {
                        model: root.currentList

                        UsageBar {
                            width: appColumn.width
                            appName: modelData.name
                            amount: modelData.amount
                            maxAmount: root.currentMax
                            isActive: modelData.isActive
                            label: modelData.label
                            iconName: modelData.iconName
                        }
                    }
                }
            }
        }

        Item {
            Layout.fillWidth: true
            height: 28
            visible: root.tracker.activeApp !== "" && root.tracker._loaded

            RowLayout {
                anchors.fill: parent
                spacing: 8

                Item {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    clip: true

                    Image {
                        id: footerIcon

                        anchors.fill: parent
                        sourceSize.width: 16
                        sourceSize.height: 16
                        source: {
                            if (!root.tracker._loaded || root.tracker.activeApp === "")
                                return "";

                            var name = root._guessIcon(root.tracker.activeApp);
                            return Quickshell.iconPath(name, true);
                        }
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        visible: status === Image.Ready
                    }
                }

                Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    visible: !footerIcon.visible && root.tracker.activeApp !== ""
                    color: Theme.adapt("#808080")

                    SequentialAnimation on opacity {
                        running: root.tracker.activeApp !== "" && root.visible
                        loops: Animation.Infinite

                        NumberAnimation {
                            to: 0.2
                            duration: 600
                            easing.type: Easing.InOutSine
                        }

                        NumberAnimation {
                            to: 1
                            duration: 600
                            easing.type: Easing.InOutSine
                        }
                    }
                }

                Text {
                    text: root.metricMode === 0 ? "Now: " : "Latest: "
                    color: Theme.textDim
                    font.pixelSize: 12
                }

                Text {
                    text: root.tracker.activeApp
                    color: Theme.text
                    font.pixelSize: 12
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    text: (root.tracker._loaded && root.tracker.activeApp !== "") ? root.tracker.format(root.tracker.currentAmount) : ""
                    color: Theme.adapt("#999999")
                    font.pixelSize: 12
                }
            }
        }
    }
}
