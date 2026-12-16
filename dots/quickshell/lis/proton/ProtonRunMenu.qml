pragma ComponentBehavior: Bound

import QtQuick
import qs.common

// A game's executables, to choose the one to run; covers the panel so a click outside closes it
Item {
    id: root

    // Null while closed
    property var game: null
    property Item opener: null
    // -1 until the pointer or the keyboard picks a row
    property int current: -1
    property Item _back: null

    readonly property var choices: (root.game?.exes ?? []).filter(exe => exe.exists)
    readonly property int rowHeight: 44
    readonly property int maxRows: 8

    signal chosen(var game, string exe)

    visible: root.game !== null

    function open(game: var, opener: Item): void {
        root._back = root.Window.activeFocusItem;
        root.opener = opener;
        root.game = game;
        root.current = Math.max(0, root.choices.findIndex(exe => exe.path === game.activeExe));
        const p = opener.mapToItem(root, 0, opener.height + 4);
        box.x = Math.max(8, Math.min(p.x, root.width - box.width - 8));
        box.y = p.y + box.height <= root.height ? p.y : Math.max(8, p.y - box.height - opener.height - 8);
        flick.contentY = 0;
        root.showCurrent();
        box.forceActiveFocus();
    }

    function close(restore: bool): void {
        if (root.game === null)
            return;

        root.game = null;
        if (restore)
            (root._back ?? root.opener)?.forceActiveFocus();
    }

    function choose(index: int): void {
        const game = root.game;
        const exe = root.choices[index]?.path;
        root.close(true);
        if (exe)
            root.chosen(game, exe);
    }

    function step(forward: bool): void {
        if (root.choices.length === 0)
            return;

        root.current = forward ? Math.min(root.choices.length - 1, root.current + 1) : Math.max(0, root.current - 1);
        root.showCurrent();
    }

    function showCurrent(): void {
        if (root.current < 0)
            return;

        const y = root.current * root.rowHeight;
        if (y < flick.contentY)
            flick.contentY = y;
        else if (y + root.rowHeight > flick.contentY + flick.height)
            flick.contentY = y + root.rowHeight - flick.height;
    }

    function baseName(path: string): string {
        return path.split("/").pop() || path;
    }

    function folder(path: string): string {
        const at = path.lastIndexOf("/");
        return at > 0 ? path.slice(0, at) : "";
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.close(true)
        onWheel: root.close(true)
    }

    Rectangle {
        id: box

        width: 340
        height: header.height + Math.min(root.choices.length, root.maxRows) * root.rowHeight + 8
        radius: 8
        color: Theme.panelSurface
        border.color: Theme.border
        border.width: 1

        // Escape would close the whole panel
        Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
        Keys.onEscapePressed: root.close(true)
        Keys.onUpPressed: root.step(false)
        Keys.onDownPressed: root.step(true)
        Keys.onTabPressed: root.step(true)
        Keys.onBacktabPressed: root.step(false)
        Keys.onReturnPressed: root.choose(root.current)
        Keys.onEnterPressed: root.choose(root.current)
        Keys.onSpacePressed: root.choose(root.current)
        onActiveFocusChanged: if (!activeFocus) root.close(false)

        // Clicks between the rows stay in the menu
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onWheel: {}
        }

        Text {
            id: header

            x: 12
            width: parent.width - 24
            height: 36
            verticalAlignment: Text.AlignVCenter
            text: "Choose Executable"
            elide: Text.ElideRight
            color: Theme.textDim
            font.pixelSize: 12
        }

        Flickable {
            id: flick

            x: 4
            y: header.height
            width: parent.width - 8
            height: parent.height - y - 4
            contentHeight: rows.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            Column {
                id: rows

                width: flick.width

                Repeater {
                    model: root.choices

                    delegate: Rectangle {
                        id: choice

                        required property var modelData
                        required property int index

                        width: rows.width
                        height: root.rowHeight
                        radius: 6
                        color: root.current === choice.index ? Theme.hover : "transparent"

                        Item {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 24
                            height: 24

                            Image {
                                anchors.fill: parent
                                visible: choice.modelData.icon !== ""
                                source: choice.modelData.icon ?? ""
                                sourceSize { width: 48; height: 48 }
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                asynchronous: true
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: choice.modelData.icon === ""
                                text: "?"
                                color: Theme.textDim
                                font.pixelSize: 14
                            }
                        }

                        Column {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 42
                            anchors.rightMargin: 64
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                width: parent.width
                                text: root.baseName(choice.modelData.path)
                                elide: Text.ElideRight
                                color: Theme.text
                                font.pixelSize: 13
                            }

                            Text {
                                width: parent.width
                                text: root.folder(choice.modelData.path)
                                elide: Text.ElideMiddle
                                color: Theme.textDim
                                font.pixelSize: 11
                            }
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            visible: choice.modelData.path === root.game?.activeExe
                            text: "Default"
                            color: Theme.textDim
                            font.pixelSize: 11
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.current = choice.index
                            onClicked: root.choose(choice.index)
                        }
                    }
                }
            }
        }
    }
}
