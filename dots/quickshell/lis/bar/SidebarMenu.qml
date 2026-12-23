import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io
import qs.common
import qs.notification
import qs.settings.data

// Right-edge sidebar: quick settings, notifications, compact calendar and pinned panels
Scope {
    id: root

    property list<QtObject> items: [
        QtObject {
            property string label: "Audio"
            property string icon: "../icons/speaker-high.svg"
            property var action: () => {
                return audioWindow.shown = true;
            }
        },
        QtObject {
            property string label: "Displays"
            property string icon: "../icons/monitor.svg"
            property var action: () => {
                return displaysWindow.shown = true;
            }
        },
        QtObject {
            property string label: "Wallpaper"
            property string icon: "../icons/wallpaper.svg"
            property var action: () => {
                wallpaperWindow.open();
            }
        },
        QtObject {
            property string label: "Color Settings"
            property string icon: "../icons/color.svg"
            property var action: () => {
                return gammaWindow.shown = true;
            }
        },
        QtObject {
            property string label: "Task Manager"
            property string icon: "../icons/taskmanager.svg"
            property var action: () => {
                return taskManagerWindow.shown = true;
            }
        },
        QtObject {
            property string label: "Hyprland"
            property string icon: "../icons/file-code.svg"
            property var action: () => {
                return hyprCustomWindow.shown = true;
            }
        },
        QtObject {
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
    readonly property var screen: root.targetScreen
        ?? Quickshell.screens.find(s => s.name === screenState.targetName)
        ?? Quickshell.screens.find(s => s.name === screenState.startName)
        ?? Quickshell.screens[0]
    readonly property bool cached: SettingsData.s.general.cacheSidebars ?? true
    readonly property var pinnedItems: root.items

    PersistentProperties {
        id: screenState
        reloadableId: "sidebarScreen"
        property string targetName: ""
        property string startName: ""
    }

    onTargetScreenChanged: screenState.targetName = root.targetScreen?.name ?? ""

    // -1 for none
    property int current: -1
    property int lastPinnedIndex: -1
    onCurrentChanged: if (root.current >= 0) root.lastPinnedIndex = root.current

    property real now: Date.now()
    property real notificationHeight: SettingsData.s.sidebar.notificationsHeight ?? 280
    readonly property real minNotificationHeight: 100
    readonly property real minCalendarHeight: 250

    function clampNotificationHeight(h: real): real {
        const top = quickPanel.height + 8
        const maxHeight = actionsPanel.y - 8 - root.minCalendarHeight - top
        return Math.max(root.minNotificationHeight, Math.min(h, Math.max(root.minNotificationHeight, maxHeight)))
    }

    readonly property var recentNotifications: {
        const cutoff = root.now - 10 * 60 * 1000
        return NotificationHistory.entries.filter(e => (e.timestamp ?? 0) >= cutoff)
    }

    Timer {
        interval: 10000
        repeat: true
        running: root.isOpen
        onTriggered: root.now = Date.now()
    }

    Timer {
        id: pinnedHoverTimer

        property int shownIndex: -1

        interval: 200
        onTriggered: {
            if (root.current === pinnedHoverTimer.shownIndex)
                root.current = -1;
            pinnedHoverTimer.shownIndex = -1;
        }
    }

    onIsOpenChanged: {
        root.current = -1
        root.now = Date.now()
    }

    Component.onCompleted: {
        if (screenState.startName === "")
            screenState.startName = (root.focusedScreen() ?? Quickshell.screens[0])?.name ?? "";
    }

    function movePinned(step: int): void {
        const count = root.pinnedItems.length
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
        if (root.current >= 0 && root.current < root.pinnedItems.length)
            root.activate(root.pinnedItems[root.current])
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

    // Cached windows stay mapped, so they slide in QML; Hyprland slides uncached ones
    PanelWindow {
        screen: root.screen
        visible: root.isOpen || root.cached
        color: "transparent"
        implicitWidth: 340
        exclusiveZone: 0
        mask: Region {
            width: root.isOpen ? sidebarPanel.width : 0
            height: root.isOpen ? sidebarPanel.height : 0
        }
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
            enabled: root.isOpen
            onActivated: root.isOpen = false
        }

        Item {
            id: sidebarPanel

            property real slide: !root.cached ? 0 : (root.isOpen ? 0 : width + 8)

            anchors.fill: parent
            opacity: !root.cached ? 1 : (root.isOpen ? 1 : 0)
            enabled: root.isOpen
            transform: Translate { x: sidebarPanel.slide }

            Behavior on opacity {
                enabled: root.cached
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            Behavior on slide {
                enabled: root.cached
                NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
            }

            // Keys only attach to items
            focus: true
            Keys.onLeftPressed: root.movePinned(-1)
            Keys.onUpPressed: root.movePinned(-1)
            Keys.onRightPressed: root.movePinned(1)
            Keys.onDownPressed: root.movePinned(1)
            Keys.onReturnPressed: root.activateCurrent()
            Keys.onEnterPressed: root.activateCurrent()

            SidebarQuickSettings {
                id: quickPanel

                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                }
                height: implicitHeight
                screen: root.screen
                open: root.isOpen
                onCloseRequested: root.isOpen = false
            }

            Rectangle {
                id: notificationsPanel

                anchors {
                    top: quickPanel.bottom
                    topMargin: 8
                    left: parent.left
                    right: parent.right
                }
                height: root.clampNotificationHeight(root.notificationHeight)
                radius: 12
                color: Theme.panelSurface
                border.color: Theme.border
                border.width: 1

                PanelBackdrop {}

                Item {
                    anchors.fill: parent
                    anchors.topMargin: 10
                    anchors.bottomMargin: 10
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12

                    RowLayout {
                        id: notificationsHeader

                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 24
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            Layout.leftMargin: 4
                            text: "Recent notifications"
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.textDim
                        }

                        SidebarIconButton {
                            icon: "../icons/trash.svg"
                            onClicked: NotificationHistory.clear()
                        }

                        SidebarIconButton {
                            icon: "../icons/notification-off.svg"
                            iconOpacity: NotificationState.dnd ? 0.5 : 1
                            onClicked: NotificationState.toggle()
                        }

                        SidebarIconButton {
                            icon: "../icons/notification.svg"
                            onClicked: {
                                root.isOpen = false;
                                notificationCenterWindow.shown = true;
                            }
                        }
                    }

                    Flickable {
                        id: recentFlick

                        anchors.top: notificationsHeader.bottom
                        anchors.topMargin: 8
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        visible: root.recentNotifications.length > 0
                        contentWidth: width
                        contentHeight: recentList.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.VerticalFlick

                        ColumnLayout {
                            id: recentList

                            width: recentFlick.width
                            spacing: 2

                            Repeater {
                                model: ScriptModel {
                                    values: root.recentNotifications
                                    objectProp: "uid"
                                }

                                RecentNotification {}
                            }
                        }
                    }

                    Text {
                        anchors.top: notificationsHeader.bottom
                        anchors.topMargin: 8
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        visible: root.recentNotifications.length === 0
                        text: "Nothing in the last 10 minutes"
                        color: Theme.textDim
                        font.pixelSize: 11
                    }
                }
            }

            SidebarCalendarPanel {
                id: calendarPanel

                anchors {
                    top: notificationsPanel.bottom
                    topMargin: 8
                    left: parent.left
                    right: parent.right
                    bottom: actionsPanel.top
                    bottomMargin: 8
                }
                open: root.isOpen
                onCalendarRequested: {
                    root.isOpen = false;
                    calendarWindow.shown = true;
                }
                onRemindersRequested: {
                    root.isOpen = false;
                    reminderWindow.shown = true;
                }
            }

            MouseArea {
                id: resizeHandle

                property real startY: 0
                property real startHeight: 0

                z: 20
                anchors {
                    left: parent.left
                    right: parent.right
                }
                y: notificationsPanel.y + notificationsPanel.height + 4 - height / 2
                height: 14
                preventStealing: true
                cursorShape: Qt.SizeVerCursor

                onPressed: mouse => {
                    resizeHandle.startY = mapToItem(sidebarPanel, mouse.x, mouse.y).y;
                    resizeHandle.startHeight = root.notificationHeight;
                }
                onPositionChanged: mouse => {
                    if (!pressed) return;
                    const p = mapToItem(sidebarPanel, mouse.x, mouse.y);
                    root.notificationHeight = root.clampNotificationHeight(resizeHandle.startHeight + p.y - resizeHandle.startY);
                }
                onReleased: {
                    root.notificationHeight = root.clampNotificationHeight(root.notificationHeight);
                    SettingsData.s.sidebar.notificationsHeight = Math.round(root.notificationHeight);
                }
                onCanceled: {
                    root.notificationHeight = root.clampNotificationHeight(root.notificationHeight);
                    SettingsData.s.sidebar.notificationsHeight = Math.round(root.notificationHeight);
                }
            }

            Rectangle {
                id: actionsPanel

                readonly property bool expanded: root.current >= 0

                anchors {
                    bottom: parent.bottom
                    left: parent.left
                    right: parent.right
                }
                height: actionsPanel.expanded ? 82 : 64
                radius: 12
                color: Theme.panelSurface
                border.color: Theme.border
                border.width: 1

                Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                PanelBackdrop {}

                Item {
                    id: actionsContent

                    anchors.fill: parent

                    RowLayout {
                        id: actionsRow

                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                            leftMargin: 16
                            rightMargin: 16
                            bottomMargin: 12
                        }
                        spacing: 8

                        Repeater {
                            model: root.pinnedItems

                            SidebarPinnedItem {
                                readonly property int pinIndex: root.pinnedItems.indexOf(modelData)

                                highlighted: root.current === pinIndex
                                onHovered: {
                                    pinnedHoverTimer.stop();
                                    pinnedHoverTimer.shownIndex = -1;
                                    root.current = pinIndex;
                                }
                                onUnhovered: {
                                    if (root.current === pinIndex) {
                                        pinnedHoverTimer.shownIndex = pinIndex;
                                        pinnedHoverTimer.restart();
                                    }
                                }
                                onClicked: root.activate(modelData)
                            }
                        }
                    }

                    Text {
                        id: hoverLabel

                        readonly property int shownIndex: root.current >= 0 ? root.current : root.lastPinnedIndex
                        readonly property real labelX: {
                            if (shownIndex < 0 || actionsRow.width <= 0) return actionsPanel.width / 2
                            const count = root.pinnedItems.length
                            const cell = (actionsRow.width - actionsRow.spacing * (count - 1)) / count
                            const center = actionsRow.x + shownIndex * (cell + actionsRow.spacing) + cell / 2
                            return Math.max(8, Math.min(actionsPanel.width - hoverLabel.width - 8, center - hoverLabel.width / 2))
                        }

                        text: shownIndex >= 0 && shownIndex < root.pinnedItems.length ? root.pinnedItems[shownIndex].label : ""
                        color: Theme.adapt("#ffffff")
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        opacity: root.current >= 0 ? 1 : 0
                        x: labelX
                        y: actionsRow.y - height - 4
                        textFormat: Text.PlainText
                        elide: Text.ElideRight

                        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }
    }

    component RecentNotification: Rectangle {
        id: notice

        required property var modelData
        readonly property var entry: notice.modelData
        readonly property string cleanedBody: (notice.entry.body ?? "")
            .replace(/<img[^>]*>/gi, "")
            .replace(/<[^>]*>/g, "")
            .trim()

        Layout.fillWidth: true
        implicitHeight: noteRow.implicitHeight + 12
        radius: 8
        color: "transparent"

        RowLayout {
            id: noteRow

            anchors {
                fill: parent
                leftMargin: 8
                rightMargin: 8
                topMargin: 6
                bottomMargin: 6
            }
            spacing: 10

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 14
                color: Theme.border
                clip: true

                Image {
                    id: noteImage

                    anchors.fill: parent
                    source: notice.entry.image ?? ""
                    fillMode: Image.PreserveAspectCrop
                    visible: status === Image.Ready
                }

                Image {
                    id: noteIcon

                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: noteImage.visible ? "" : (notice.entry.appIcon ?? "")
                    fillMode: Image.PreserveAspectFit
                    visible: status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    visible: !noteImage.visible && !noteIcon.visible
                    text: (notice.entry.appName || "?").charAt(0).toUpperCase()
                    color: Theme.adapt("#999999")
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: notice.entry.summary || notice.entry.appName || ""
                    color: Theme.text
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: notice.cleanedBody
                    color: Theme.textDim
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    textFormat: Text.PlainText
                }
            }
        }
    }
}
