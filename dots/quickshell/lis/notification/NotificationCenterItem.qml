import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.common

Rectangle {
    id: root

    signal dismissed()
    signal toggled()
    // A press in the body, so the row can take the keyboard for Ctrl+C
    signal selectionStarted()

    property var entry
    property bool expanded: false
    property bool focused: false
    // Worth a click: the body runs past two lines
    readonly property bool expandable: bodyText.truncated || root.expanded
    readonly property string cleanedBody: (root.entry.body ?? "")
        .replace(/<img[^>]*>/gi, "")
        .replace(/<[^>]*>/g, "")
        .trim()
    // The selection, else the whole notification, for Ctrl+C
    readonly property string copyText: bodyEdit.selectedText !== ""
        ? bodyEdit.selectedText
        : bodySelect.selectedText !== ""
            ? bodySelect.selectedText
            : [root.entry.summary ?? "", root.cleanedBody].filter(t => t !== "").join("\n")

    onExpandedChanged: {
        bodyEdit.deselect()
        bodySelect.deselect()
    }

    // The day too once it isn't today's
    readonly property string timeText: {
        if (!root.entry.timestamp) return ""
        const t = new Date(root.entry.timestamp)
        return t.toDateString() === new Date().toDateString() ? Qt.formatTime(t, "hh:mm") : Qt.formatDateTime(t, "d MMM, hh:mm")
    }

    radius: 8
    color: itemHover.containsMouse || root.focused ? Theme.hover : "transparent"
    implicitHeight: rowLayout.implicitHeight + 20

    MouseArea {
        id: itemHover

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.expandable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.expandable) root.toggled()
    }

    RowLayout {
        id: rowLayout

        anchors {
            fill: parent
            leftMargin: 10
            rightMargin: 10
            topMargin: 10
            bottomMargin: 10
        }
        spacing: 10

        Item {
            width: 32
            height: 32
            Layout.alignment: Qt.AlignTop
            visible: iconImage.status === Image.Ready || hintImage.status === Image.Ready

            Image {
                id: hintImage

                anchors.fill: parent
                source: root.entry.image ?? ""
                fillMode: Image.PreserveAspectCrop
                visible: status === Image.Ready
                clip: true

                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: hintImage.width
                        height: hintImage.height
                        radius: 16
                    }
                }
            }

            Image {
                id: iconImage

                anchors.fill: parent
                source: hintImage.status === Image.Ready ? "" : (root.entry.appIcon ?? "")
                fillMode: Image.PreserveAspectCrop
                visible: status === Image.Ready

                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: iconImage.width
                        height: iconImage.height
                        radius: 16
                    }
                }
            }
        }

        Rectangle {
            width: 32
            height: 32
            radius: 16
            color: Theme.border
            Layout.alignment: Qt.AlignTop
            visible: iconImage.status !== Image.Ready && hintImage.status !== Image.Ready

            Text {
                anchors.centerIn: parent
                text: (root.entry.appName || "?").charAt(0).toUpperCase()
                color: Theme.adapt("#999999")
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: root.entry.summary || root.entry.appName || ""
                    color: Theme.text
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                }

                Text {
                    text: root.timeText
                    color: Theme.textDim
                    font.pixelSize: 11
                }
            }

            Text {
                id: bodyText

                text: root.cleanedBody
                color: bodySelect.visible ? "transparent" : Theme.adapt("#999999")
                font.pixelSize: 12
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                visible: !root.expanded && root.cleanedBody !== ""
                textFormat: Text.PlainText

                // Short bodies never fold, so they can be selected right away
                TextEdit {
                    id: bodySelect

                    anchors.fill: parent
                    visible: !root.expanded && root.cleanedBody !== "" && !bodyText.truncated
                    text: root.cleanedBody
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    readOnly: true
                    activeFocusOnPress: false
                    persistentSelection: true
                    clip: true
                    color: Theme.adapt("#999999")
                    selectionColor: Theme.fill("#333333")
                    selectedTextColor: Theme.adapt("#ffffff")
                    font.pixelSize: 12

                    onVisibleChanged: if (!visible) deselect()

                    MouseArea {
                        property int anchorPos: -1
                        property bool selecting: false

                        anchors.fill: parent
                        cursorShape: Qt.IBeamCursor
                        preventStealing: true
                        onPressed: mouse => {
                            anchorPos = bodySelect.positionAt(mouse.x, mouse.y)
                            selecting = false
                            bodySelect.deselect()
                            root.selectionStarted()
                        }
                        onPositionChanged: mouse => {
                            const pos = bodySelect.positionAt(mouse.x, mouse.y)
                            if (!selecting && pos === anchorPos)
                                return
                            selecting = true
                            bodySelect.select(anchorPos, pos)
                        }
                        onDoubleClicked: mouse => {
                            bodySelect.cursorPosition = bodySelect.positionAt(mouse.x, mouse.y)
                            bodySelect.selectWord()
                            selecting = true
                        }
                    }
                }
            }

            // Open, the body scrolls in a bounded box and a drag selects instead of scrolling
            Flickable {
                id: bodyScroll

                visible: root.expanded && root.cleanedBody !== ""
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(bodyEdit.contentHeight, 200)
                contentWidth: width
                contentHeight: bodyEdit.contentHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                TextEdit {
                    id: bodyEdit

                    width: bodyScroll.width
                    text: root.cleanedBody
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    readOnly: true
                    activeFocusOnPress: false
                    persistentSelection: true
                    color: Theme.adapt("#999999")
                    selectionColor: Theme.fill("#333333")
                    selectedTextColor: Theme.adapt("#ffffff")
                    font.pixelSize: 12

                    onVisibleChanged: if (!visible) deselect()

                    MouseArea {
                        property int anchorPos: -1
                        property bool selecting: false

                        anchors.fill: parent
                        cursorShape: Qt.IBeamCursor
                        preventStealing: true
                        onPressed: mouse => {
                            anchorPos = bodyEdit.positionAt(mouse.x, mouse.y)
                            selecting = false
                            bodyEdit.deselect()
                            root.selectionStarted()
                        }
                        onPositionChanged: mouse => {
                            const pos = bodyEdit.positionAt(mouse.x, mouse.y)
                            if (!selecting && pos === anchorPos)
                                return
                            selecting = true
                            bodyEdit.select(anchorPos, pos)
                        }
                        onDoubleClicked: mouse => {
                            bodyEdit.cursorPosition = bodyEdit.positionAt(mouse.x, mouse.y)
                            bodyEdit.selectWord()
                            selecting = true
                        }
                    }
                }
            }
        }

        Item {
            width: 24
            height: 24
            Layout.alignment: Qt.AlignTop

            Text {
                anchors.centerIn: parent
                text: "✕"
                color: closeHover.containsMouse ? Theme.adapt("#dddddd") : Theme.adapt("#666666")
                font.pixelSize: 11
            }

            MouseArea {
                id: closeHover

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.dismissed()
            }
        }
    }
}
