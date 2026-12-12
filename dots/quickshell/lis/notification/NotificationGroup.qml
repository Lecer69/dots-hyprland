import QtQuick
import QtQuick.Layouts
import qs.settings.data
import qs.notification
import qs.common

// One app's notifications: the newest row sits next to the app icon, older ones stack under it
Rectangle {
    id: root

    property var group
    readonly property var notifications: root.group?.notifications ?? []
    readonly property int count: root.notifications.length
    readonly property bool multiple: root.count > 1
    readonly property bool expanded: root.group?.expanded ?? false
    readonly property bool leaving: root.group?.leaving ?? false
    readonly property bool buttonsEnabled: NotificationState.buttonsEnabled(root.group?.appName ?? "")
    // A single notification has nothing to fold
    readonly property bool open: root.expanded || !root.multiple
    // Collapsed, the stack stays one row tall; the badge shows how many more there are
    readonly property var shown: root.open ? root.notifications : root.notifications.slice(0, 1)
    readonly property var latest: root.count > 0 ? root.notifications[0] : null

    property bool paused: false
    property bool appeared: false
    property var replyRow: null
    readonly property Item replyField: root.replyRow?.replyField ?? null

    signal groupDismissed()
    signal toggled()
    signal gone()

    width: 400
    implicitHeight: content.implicitHeight + 16
    // Follows the thumbnail circle: its 24px radius plus the 8px card margin
    radius: 32
    color: Theme.light ? SettingsData.s.bar.pillColorLight : SettingsData.s.bar.pillColor
    border.width: SettingsData.s.bar.pillBorderWidth
    border.color: Theme.light ? SettingsData.s.bar.pillBorderColorLight : SettingsData.s.bar.pillBorderColor
    opacity: root.leaving ? 0 : (root.appeared ? 1 : 0)

    Behavior on opacity {
        NumberAnimation {
            duration: 150
            easing.type: Easing.OutCubic
        }
    }

    Component.onCompleted: root.appeared = true

    onLeavingChanged: {
        if (root.leaving) leaveTimer.start()
        else leaveTimer.stop()
    }

    Timer {
        id: leaveTimer
        interval: 160
        onTriggered: root.gone()
    }

    // Anywhere on the card holds every notification's timeout
    HoverHandler {
        onHoveredChanged: root.paused = hovered
    }

    function sourceFor(icon): string {
        if (!icon || icon === "") return ""
        if (icon.startsWith("/") || icon.startsWith("file://")) return icon
        return "image://icon/" + icon
    }

    function handleReplying(row, replying): void {
        if (replying) root.replyRow = row
        else if (root.replyRow === row) root.replyRow = null
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: root.toggled()
    }

    RowLayout {
        id: content
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 8
        }
        spacing: 12

        Rectangle {
            Layout.alignment: Qt.AlignTop
            width: 48
            height: 48
            radius: 24
            color: Theme.border
            clip: true

            Image {
                id: notificationImage

                anchors.fill: parent
                source: root.multiple ? "" : (root.latest?.image ?? "")
                fillMode: Image.PreserveAspectCrop
                visible: status === Image.Ready
            }

            Image {
                id: appImage

                anchors.centerIn: parent
                width: 26
                height: 26
                source: root.sourceFor(root.latest?.appIcon)
                sourceSize.width: 52
                sourceSize.height: 52
                fillMode: Image.PreserveAspectFit
                visible: status === Image.Ready && !notificationImage.visible
            }

            Text {
                anchors.centerIn: parent
                text: (root.latest?.appName || "?").charAt(0).toUpperCase()
                color: Theme.adapt("#999999")
                font.pixelSize: 14
                font.weight: Font.DemiBold
                visible: !notificationImage.visible && !appImage.visible
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: root.shown

                delegate: NotificationCard {
                    id: rowCard

                    Layout.fillWidth: true
                    notification: modelData
                    expanded: root.expanded
                    single: !root.multiple
                    first: index === 0
                    groupCount: root.count
                    groupExpanded: root.expanded
                    buttonsEnabled: root.buttonsEnabled
                    paused: root.paused

                    onToggled: root.toggled()
                    onGroupCloseRequested: root.groupDismissed()
                    onReplyingChanged: root.handleReplying(rowCard, rowCard.replying)
                }
            }
        }
    }
}
