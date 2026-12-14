import QtQuick
import QtQuick.Layouts
import qs.common

// One notification inside a NotificationGroup
Item {
    id: root

    property var notification
    // The group this belongs to is open, or it has nothing to fold
    property bool expanded: false
    property bool single: false
    property bool paused: false
    // The first row carries the group's count and close button
    property bool first: false
    property int groupCount: 0
    property bool groupExpanded: false
    property bool buttonsEnabled: true

    readonly property bool full: root.expanded || root.single

    // "default" is the row click, not a button
    readonly property var defaultAction: (root.notification?.actions ?? []).find(a => a.identifier === "default") ?? null
    readonly property var buttonActions: root.buttonsEnabled
        ? (root.notification?.actions ?? []).filter(a => a.identifier !== "default")
        : []

    readonly property bool canReply: root.buttonsEnabled && (root.notification?.hasInlineReply ?? false)
    property bool replying: false
    readonly property Item replyField: replyInput

    signal toggled()
    signal groupCloseRequested()

    implicitHeight: content.implicitHeight

    onReplyingChanged: {
        if (root.replying)
            Qt.callLater(() => replyInput.forceActiveFocus())
    }

    function cancelReply(): void {
        replyInput.text = ""
        root.replying = false
    }

    function _sendReply(): void {
        const text = replyInput.text.trim()
        const notification = root.notification
        if (text === "" || !notification) return
        root.replying = false
        notification.sendInlineReply(text)
    }

    function _invoke(action) {
        action.invoke()
    }

    // An untouched reply lets the keyboard go once the pointer leaves
    Timer {
        interval: 700
        running: root.replying && !root.paused && !rowHover.containsMouse && replyInput.text === ""
        onTriggered: root.cancelReply()
    }

    MouseArea {
        id: rowHover
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: !root.full ? Qt.PointingHandCursor : root.defaultAction ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton || !root.full) {
                root.toggled()
            } else if (root.defaultAction) {
                root._invoke(root.defaultAction)
            }
        }
    }

    ColumnLayout {
        id: content
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
        }
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: root.notification?.summary ?? ""
                visible: text !== ""
                color: Theme.text
                font.pixelSize: 13
                font.weight: Font.Medium
                Layout.fillWidth: true
                elide: Text.ElideRight
                maximumLineCount: 1
                textFormat: Text.PlainText
            }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: countRow.implicitWidth + 10
                implicitHeight: 20
                radius: 10
                visible: root.first && root.groupCount > 1
                transform: Translate { y: 8 }
                color: countHover.containsMouse ? Theme.hover : Theme.border

                Row {
                    id: countRow

                    anchors.centerIn: parent
                    spacing: 3

                    Text {
                        text: root.groupCount
                        color: Theme.text
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }

                    Text {
                        text: root.groupExpanded ? "⌃" : "⌄"
                        color: Theme.text
                        font.pixelSize: 10
                    }
                }

                MouseArea {
                    id: countHover

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggled()
                }
            }

            Item {
                id: closeButton

                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20
                implicitWidth: 20
                implicitHeight: 20
                visible: root.first
                transform: Translate { y: 8 }

                readonly property color crossColor: closeHover.containsMouse ? Theme.adapt("#dddddd") : Theme.adapt("#666666")

                Rectangle {
                    anchors.centerIn: parent
                    width: 9
                    height: 1
                    radius: 0.5
                    rotation: 45
                    color: closeButton.crossColor
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 9
                    height: 1
                    radius: 0.5
                    rotation: -45
                    color: closeButton.crossColor
                }

                MouseArea {
                    id: closeHover

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.groupCloseRequested()
                }
            }
        }

        Text {
            id: bodyText

            readonly property int maxLines: root.full ? 2 : 1
            property string cleaned: (root.notification?.body ?? "")
                .replace(/<img[^>]*>/gi, "")
                .replace(/<[^>]*>/g, "")
                .trim()

            text: cleaned
            visible: cleaned !== ""
            color: Theme.adapt("#999999")
            font.pixelSize: 12
            Layout.fillWidth: true
            // Ends where the first row's close button starts
            Layout.rightMargin: root.first ? 28 : 0
            wrapMode: Text.Wrap
            maximumLineCount: maxLines
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        // Only rows with actions, and only while the group is open
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: root.full && (root.buttonActions.length > 0 || root.canReply) && !root.replying

            Rectangle {
                Layout.maximumWidth: content.width
                implicitWidth: replyLabel.implicitWidth + 20
                implicitHeight: 24
                radius: 6
                visible: root.canReply
                color: replyHover.pressed ? Theme.fill("#333333") : replyHover.containsMouse ? Theme.fill("#2a2a2a") : Theme.border

                Text {
                    id: replyLabel

                    anchors.centerIn: parent
                    width: Math.max(0, Math.min(implicitWidth, parent.width - 12))
                    text: "Reply"
                    color: Theme.text
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                MouseArea {
                    id: replyHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.replying = true
                }
            }

            Repeater {
                model: root.buttonActions.slice(0, root.canReply ? 2 : 3)
                delegate: Rectangle {
                    Layout.maximumWidth: content.width
                    implicitWidth: actionLabel.implicitWidth + 20
                    implicitHeight: 24
                    radius: 6
                    color: actionHover.pressed ? Theme.fill("#333333") : actionHover.containsMouse ? Theme.fill("#2a2a2a") : Theme.border

                    Text {
                        id: actionLabel

                        anchors.centerIn: parent
                        width: Math.max(0, Math.min(implicitWidth, parent.width - 12))
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.text
                        color: Theme.text
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: actionHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._invoke(modelData)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: root.replying

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 26
                radius: 6
                color: Theme.hover
                border.color: replyInput.activeFocus ? Theme.fill("#333333") : Theme.border
                border.width: 1

                TextInput {
                    id: replyInput

                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    selectionColor: Theme.fill("#333333")
                    selectedTextColor: Theme.adapt("#ffffff")
                    font.pixelSize: 11
                    clip: true
                    selectByMouse: true

                    Keys.onReturnPressed: root._sendReply()
                    Keys.onEnterPressed: root._sendReply()
                    Keys.onEscapePressed: root.cancelReply()

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: replyInput.text.length === 0
                        text: root.notification?.inlineReplyPlaceholder || "Reply"
                        color: Theme.textDim
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        width: parent.width
                    }
                }
            }

            Rectangle {
                implicitWidth: sendLabel.implicitWidth + 16
                implicitHeight: 26
                radius: 6
                color: sendHover.pressed ? Theme.fill("#333333") : sendHover.containsMouse ? Theme.fill("#2a2a2a") : Theme.border

                Text {
                    id: sendLabel
                    anchors.centerIn: parent
                    text: "Send"
                    color: Theme.text
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: sendHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._sendReply()
                }
            }
        }
    }
}
