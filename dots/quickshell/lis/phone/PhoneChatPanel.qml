pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common

// Two-way chat with the paired phone for messages, links and emojis
PanelFrame {
    id: root

    property bool shown: false
    property bool emojiOpen: false
    property bool clearArmed: false
    property string emojiQuery: ""
    property var emojiList: []
    property date now: new Date()
    property bool _justSent: false
    readonly property Item initialFocus: PhoneService.phone ? composer : openSettingsButton

    readonly property var emojiResults: {
        const q = root.emojiQuery.trim().toLowerCase();
        if (q === "")
            return root.emojiList.slice(0, 160);
        return root.emojiList.filter(e => e.toLowerCase().includes(q)).slice(0, 160);
    }

    signal settingsRequested()

    title: "Chat"
    subtitle: {
        if (!PhoneService.phone)
            return "";
        if (!PhoneService.connected)
            return PhoneService.phone.name + " · Offline (sends on reconnect)";
        return PhoneService.phone.name + (PhoneService.relayed ? " · Through the relay" : " · Connected");
    }

    onShownChanged: {
        PhoneService.setChatOpen(root.shown);
        if (root.shown) {
            root.now = new Date();
            PhoneService.refresh();
            PhoneService.refreshChat();
            if (root.emojiList.length === 0)
                emojiFileView.reload();
            Qt.callLater(() => {
                chatList.positionViewAtEnd();
                if (PhoneService.phone)
                    composer.forceActiveFocus();
            });
        } else {
            root.emojiOpen = false;
            root.clearArmed = false;
        }
    }

    function send(): void {
        const text = composer.text;
        if (text.trim() === "" || !PhoneService.phone)
            return;
        root._justSent = true;
        PhoneService.sendChat(text);
        composer.text = "";
        composer.forceActiveFocus();
    }

    function clearAll(): void {
        if (!root.clearArmed) {
            root.clearArmed = true;
            disarm.restart();
            return;
        }
        root.clearArmed = false;
        PhoneService.clearChat();
    }

    function insertEmoji(emoji: string): void {
        const pos = composer.cursorPosition;
        const start = Math.min(composer.selectionStart, composer.selectionEnd);
        const end = Math.max(composer.selectionStart, composer.selectionEnd);
        const replaceAt = start !== end ? start : pos;
        const before = composer.text.slice(0, replaceAt);
        const after = composer.text.slice(start !== end ? end : pos);
        composer.text = before + emoji + after;
        composer.cursorPosition = replaceAt + emoji.length;
    }

    function toggleEmojis(): void {
        root.emojiOpen = !root.emojiOpen;
        if (root.emojiOpen) {
            if (root.emojiList.length === 0)
                emojiFileView.reload();
            Qt.callLater(() => emojiSearch.forceActiveFocus());
        } else {
            composer.forceActiveFocus();
        }
    }

    function _escapeHtml(text: string): string {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
    }

    function findLinks(text: string): var {
        const found = [];
        const re = /\b(?:https?:\/\/|www\.)[^\s<>"']+/gi;
        let match;
        while ((match = re.exec(text)) !== null) {
            let url = match[0];
            for (;;) {
                const last = url[url.length - 1];
                const open = { ")": "(", "]": "[", "}": "{" }[last];
                if (open ? url.split(open).length >= url.split(last).length : !".,;:!?'\"".includes(last))
                    break;
                url = url.slice(0, -1);
            }
            if (!/^(?:https?:\/\/|www\.)./i.test(url))
                continue;
            found.push({ start: match.index, end: match.index + url.length, url: /^www\./i.test(url) ? "https://" + url : url });
        }
        return found;
    }

    function formatRich(text: string, links: var): string {
        let html = "";
        let last = 0;
        const linkColor = Theme.adapt("#89b4fa");
        for (const link of links) {
            html += root._escapeHtml(text.slice(last, link.start))
                + '<a href="' + root._escapeHtml(link.url) + '" style="color: ' + linkColor + '; text-decoration: underline;">'
                + root._escapeHtml(text.slice(link.start, link.end)) + "</a>";
            last = link.end;
        }
        return '<div style="white-space: pre-wrap">' + html + root._escapeHtml(text.slice(last)) + "</div>";
    }

    function isEmojiOnly(text: string): bool {
        const trimmed = text.trim();
        if (trimmed === "")
            return false;
        const stripped = trimmed.replace(/\s+/g, "");
        if (stripped.length > 16 || /[A-Za-z0-9.,!?;:'"()\-_\/@#&+=]/.test(stripped))
            return false;
        return /[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}]/u.test(stripped);
    }

    function dayKey(ms: real): string {
        const d = new Date(ms);
        return d.getFullYear() + "-" + d.getMonth() + "-" + d.getDate();
    }

    function dayLabel(ms: real): string {
        const d = new Date(ms);
        const today = new Date(root.now.getFullYear(), root.now.getMonth(), root.now.getDate());
        const target = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        const days = Math.round((today - target) / 86400000);
        if (days === 0)
            return "Today";
        if (days === 1)
            return "Yesterday";
        return Qt.formatDate(d, d.getFullYear() === root.now.getFullYear() ? "ddd, d MMM" : "d MMM yyyy");
    }

    Timer {
        id: disarm

        interval: 3000
        onTriggered: root.clearArmed = false
    }

    FileView {
        id: emojiFileView

        path: Qt.resolvedUrl("../scripts/fuzzel-emoji.sh")
        onLoadedChanged: {
            const lines = emojiFileView.text().split("\n");
            const dataIndex = lines.indexOf("### DATA ###");
            if (dataIndex === -1)
                return;
            root.emojiList = lines.slice(dataIndex + 1).map(l => l.trim()).filter(l => l !== "");
        }
    }

    Shortcut {
        sequence: "Ctrl+E"
        enabled: root.shown && !!PhoneService.phone
        onActivated: root.toggleEmojis()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        anchors.bottomMargin: 20
        visible: !PhoneService.phone
        spacing: 12

        Text {
            text: PhoneService.enabled ? "No phone paired" : "Phone Sync is off"
            color: Theme.text
            font.pixelSize: 13
        }

        Text {
            text: "Set it up in Settings, under Phone Sync"
            color: Theme.textDim
            font.pixelSize: 12
        }

        PanelButton {
            id: openSettingsButton

            text: "Open Settings"
            onClicked: root.settingsRequested()
        }

        Item {
            Layout.fillHeight: true
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        anchors.bottomMargin: 20
        visible: !!PhoneService.phone
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            visible: PhoneService.chatMessages.length > 0 || PhoneService.chatError !== ""
            spacing: 12

            Text {
                Layout.fillWidth: true
                text: PhoneService.chatError !== ""
                    ? PhoneService.chatError
                    : PhoneService.chatMessages.length + (PhoneService.chatMessages.length === 1 ? " message" : " messages")
                color: PhoneService.chatError !== "" ? Theme.adapt("#e06c6c") : Theme.textDim
                font.pixelSize: 12
                elide: Text.ElideRight
            }

            Text {
                visible: PhoneService.chatMessages.length > 0
                text: root.clearArmed ? "Confirm clear" : "Clear"
                color: root.clearArmed ? Theme.adapt("#e06c6c") : clearHover.containsMouse || activeFocus ? Theme.adapt("#dddddd") : Theme.textDim
                font.pixelSize: 12

                activeFocusOnTab: true
                Keys.onSpacePressed: root.clearAll()
                Keys.onReturnPressed: root.clearAll()
                Keys.onEnterPressed: root.clearAll()

                MouseArea {
                    id: clearHover

                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clearAll()
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: PhoneService.chatMessages.length > 0
            implicitHeight: 1
            color: Theme.border
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: chatList

                property bool _wasNearEnd: true

                anchors.fill: parent
                clip: true
                spacing: 8
                boundsBehavior: Flickable.StopAtBounds

                model: ScriptModel {
                    values: PhoneService.chatMessages
                    objectProp: "id"
                }

                onContentHeightChanged: {
                    if (root.shown && (_wasNearEnd || root._justSent)) {
                        root._justSent = false;
                        Qt.callLater(() => chatList.positionViewAtEnd());
                    }
                }
                function _updateNearEnd(): void {
                    // Positioned lists carry a shifted originY
                    _wasNearEnd = atYEnd || contentHeight <= height
                        || contentY - originY + height >= contentHeight - 80;
                }
                onContentYChanged: _updateNearEnd()
                onAtYEndChanged: _updateNearEnd()

                delegate: Column {
                    id: row

                    required property var modelData
                    required property int index

                    readonly property bool showDay: {
                        if (row.index === 0)
                            return true;
                        const prev = PhoneService.chatMessages[row.index - 1];
                        return !prev || root.dayKey(prev.sent_at_ms) !== root.dayKey(row.modelData.sent_at_ms);
                    }
                    readonly property var links: root.findLinks(row.modelData.body)
                    readonly property bool hasLinks: row.links.length > 0
                    readonly property bool emojiOnly: !row.hasLinks && root.isEmojiOnly(row.modelData.body)

                    width: ListView.view.width
                    spacing: 8

                    Text {
                        visible: row.showDay
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        topPadding: row.index === 0 ? 2 : 8
                        bottomPadding: 2
                        text: root.dayLabel(row.modelData.sent_at_ms)
                        color: Theme.textDim
                        font.pixelSize: 11
                    }

                    Item {
                        width: parent.width
                        height: bubble.height

                        Rectangle {
                            id: bubble

                            property bool copied: false
                            readonly property real maxWidth: Math.max(160, Math.round(row.width * 0.8))
                            readonly property bool actionsShown: bubbleHover.hovered || bubble.activeFocus || copyAction.containsMouse || openAction.containsMouse || deleteAction.containsMouse

                            anchors.right: row.modelData.from_phone ? undefined : parent.right
                            anchors.left: row.modelData.from_phone ? parent.left : undefined
                            readonly property real naturalWidth: Math.max(measureText.implicitWidth, footerRow.implicitWidth)
                            // Measure at full width so long words don't lay out huge first
                            width: measureText.implicitWidth > 0
                                ? Math.min(maxWidth, Math.max(116, naturalWidth + 24))
                                : maxWidth
                            height: bubbleCol.implicitHeight + 18
                            radius: 10
                            color: row.modelData.from_phone ? Theme.hover : Theme.fill("#242424")
                            border.width: 1
                            border.color: bubble.activeFocus ? Theme.adapt("#4a4a4a") : Theme.border

                            activeFocusOnTab: true
                            Keys.onDeletePressed: PhoneService.deleteChat(row.modelData.id)
                            Keys.onPressed: event => {
                                if (event.matches(StandardKey.Copy)) {
                                    Quickshell.execDetached(["wl-copy", "--", row.modelData.body]);
                                    bubble.copied = true;
                                    copiedTimer.restart();
                                    event.accepted = true;
                                } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && row.hasLinks) {
                                    Quickshell.execDetached(["xdg-open", row.links[0].url]);
                                    event.accepted = true;
                                }
                            }

                            Timer {
                                id: copiedTimer

                                interval: 1500
                                onTriggered: bubble.copied = false
                            }

                            HoverHandler {
                                id: bubbleHover
                            }

                            Text {
                                id: measureText

                                visible: false
                                textFormat: Text.PlainText
                                font.pixelSize: msgText.font.pixelSize
                                text: row.modelData.body
                            }

                            Column {
                                id: bubbleCol

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 12
                                anchors.topMargin: 9
                                spacing: 6

                                Text {
                                    id: msgText

                                    width: parent.width
                                    text: row.hasLinks ? root.formatRich(row.modelData.body, row.links) : row.modelData.body
                                    textFormat: row.hasLinks ? Text.RichText : Text.PlainText
                                    wrapMode: Text.Wrap
                                    color: Theme.text
                                    linkColor: Theme.adapt("#89b4fa")
                                    font.pixelSize: row.emojiOnly ? 26 : 13
                                    onLinkActivated: url => Quickshell.execDetached(["xdg-open", url])

                                    HoverHandler {
                                        cursorShape: msgText.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    }
                                }

                                Row {
                                    id: footerRow

                                    spacing: 10
                                    anchors.right: parent.right

                                    Text {
                                        visible: bubble.actionsShown && row.hasLinks
                                        text: "Open"
                                        color: openAction.containsMouse ? Theme.text : Theme.textDim
                                        font.pixelSize: 11

                                        MouseArea {
                                            id: openAction

                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Quickshell.execDetached(["xdg-open", row.links[0].url])
                                        }
                                    }

                                    Text {
                                        visible: bubble.actionsShown || bubble.copied
                                        text: bubble.copied ? "Copied" : "Copy"
                                        color: bubble.copied || copyAction.containsMouse ? Theme.text : Theme.textDim
                                        font.pixelSize: 11

                                        MouseArea {
                                            id: copyAction

                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                Quickshell.execDetached(["wl-copy", "--", row.modelData.body]);
                                                bubble.copied = true;
                                                copiedTimer.restart();
                                            }
                                        }
                                    }

                                    Text {
                                        visible: bubble.actionsShown
                                        text: "Delete"
                                        color: deleteAction.containsMouse ? Theme.adapt("#e06c6c") : Theme.textDim
                                        font.pixelSize: 11

                                        MouseArea {
                                            id: deleteAction

                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: PhoneService.deleteChat(row.modelData.id)
                                        }
                                    }

                                    Text {
                                        text: Qt.formatTime(new Date(row.modelData.sent_at_ms), "hh:mm")
                                        color: Theme.textDim
                                        font.pixelSize: 11
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: chatList.count === 0
                horizontalAlignment: Text.AlignHCenter
                text: "No messages yet\nSend a message, link, or emoji"
                color: Theme.textDim
                font.pixelSize: 13
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 220
            visible: root.emojiOpen
            radius: 8
            color: Theme.hover
            border.width: 1
            border.color: Theme.border
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: 6
                    color: Theme.panel
                    border.width: 1
                    border.color: Theme.border

                    TextInput {
                        id: emojiSearch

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
                        onTextChanged: root.emojiQuery = text

                        Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
                        Keys.onEscapePressed: root.toggleEmojis()
                        Keys.onDownPressed: {
                            if (emojiGrid.count > 0) {
                                emojiGrid.currentIndex = 0;
                                emojiGrid.forceActiveFocus(Qt.TabFocusReason);
                            }
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: emojiSearch.text === ""
                            text: "Search emojis…"
                            color: Theme.textDim
                            font.pixelSize: 12
                        }
                    }
                }

                GridView {
                    id: emojiGrid

                    readonly property int cols: Math.max(1, Math.floor(width / 40))

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    cellWidth: Math.floor(width / cols)
                    cellHeight: 36
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    activeFocusOnTab: true

                    model: ScriptModel {
                        values: root.emojiResults
                    }

                    Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
                    Keys.onEscapePressed: root.toggleEmojis()
                    Keys.onLeftPressed: if (currentIndex > 0) currentIndex--
                    Keys.onRightPressed: if (currentIndex < count - 1) currentIndex++
                    Keys.onUpPressed: {
                        if (currentIndex >= cols)
                            currentIndex -= cols;
                        else
                            emojiSearch.forceActiveFocus(Qt.BacktabFocusReason);
                    }
                    Keys.onDownPressed: {
                        if (currentIndex + cols < count)
                            currentIndex += cols;
                    }
                    Keys.onReturnPressed: {
                        const entry = root.emojiResults[currentIndex];
                        if (entry)
                            root.insertEmoji(entry.split(" ")[0]);
                    }
                    Keys.onEnterPressed: {
                        const entry = root.emojiResults[currentIndex];
                        if (entry)
                            root.insertEmoji(entry.split(" ")[0]);
                    }
                    Keys.onSpacePressed: {
                        const entry = root.emojiResults[currentIndex];
                        if (entry)
                            root.insertEmoji(entry.split(" ")[0]);
                    }

                    delegate: Rectangle {
                        id: emojiCell

                        required property string modelData
                        required property int index
                        readonly property string glyph: modelData.split(" ")[0]
                        readonly property bool selected: emojiGrid.activeFocus && emojiGrid.currentIndex === index

                        width: emojiGrid.cellWidth
                        height: emojiGrid.cellHeight
                        radius: 6
                        color: emojiArea.pressed ? Theme.fill("#333333")
                            : emojiArea.containsMouse || selected ? Theme.fill("#262626") : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: emojiCell.glyph
                            font.pixelSize: 19
                        }

                        MouseArea {
                            id: emojiArea

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.insertEmoji(emojiCell.glyph)
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Math.min(96, Math.max(36, composer.contentHeight + 16))
                radius: 8
                color: Theme.hover
                border.width: 1
                border.color: composer.activeFocus ? Theme.adapt("#333333") : Theme.border

                Flickable {
                    id: composerFlick

                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    contentWidth: width
                    contentHeight: composer.contentHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    TextEdit {
                        id: composer

                        width: composerFlick.width
                        height: Math.max(implicitHeight, composerFlick.height)
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        color: Theme.text
                        selectionColor: Theme.fill("#333333")
                        selectedTextColor: Theme.adapt("#ffffff")
                        font.pixelSize: 13
                        selectByMouse: true
                        activeFocusOnTab: true

                        onCursorRectangleChanged: {
                            const r = cursorRectangle;
                            if (composerFlick.contentY > r.y)
                                composerFlick.contentY = r.y;
                            else if (composerFlick.contentY + composerFlick.height < r.y + r.height)
                                composerFlick.contentY = r.y + r.height - composerFlick.height;
                        }

                        Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape && root.emojiOpen
                        Keys.onEscapePressed: root.toggleEmojis()
                        Keys.onTabPressed: event => {
                            event.accepted = true;
                            if (event.modifiers & Qt.ShiftModifier)
                                composer.nextItemInFocusChain(false)?.forceActiveFocus(Qt.BacktabFocusReason);
                            else
                                emojiBtn.forceActiveFocus(Qt.TabFocusReason);
                        }
                        Keys.onBacktabPressed: event => {
                            event.accepted = true;
                            composer.nextItemInFocusChain(false)?.forceActiveFocus(Qt.BacktabFocusReason);
                        }
                        Keys.onReturnPressed: event => {
                            if (event.modifiers & Qt.ShiftModifier) {
                                event.accepted = false;
                            } else {
                                event.accepted = true;
                                root.send();
                            }
                        }
                        Keys.onEnterPressed: event => {
                            if (event.modifiers & Qt.ShiftModifier) {
                                event.accepted = false;
                            } else {
                                event.accepted = true;
                                root.send();
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: composer.text === ""
                            text: "Message, link, or emoji…"
                            color: Theme.textDim
                            font.pixelSize: 13
                        }
                    }
                }
            }

            PanelButton {
                id: emojiBtn

                Layout.alignment: Qt.AlignBottom
                implicitHeight: 36
                text: "Emoji"
                border.width: root.emojiOpen ? 1 : 0
                border.color: Theme.adapt("#4a4a4a")
                onClicked: root.toggleEmojis()
            }

            PanelButton {
                Layout.alignment: Qt.AlignBottom
                implicitHeight: 36
                enabled: composer.text.trim() !== ""
                activeFocusOnTab: enabled
                text: "Send"
                onClicked: root.send()
            }
        }
    }
}
