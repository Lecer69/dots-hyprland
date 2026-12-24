import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.settings.components

// Thumbnail grid of images already in the library
Item {
    id: root

    property var media: []
    property string selectedPath: ""
    property string preferredOrientation: "landscape"
    property string filterMode: ""

    signal chosen(string path)
    signal filesDropped(var paths)
    signal importRequested()
    signal folderImportRequested()
    signal removeRequested(string path)

    readonly property var filtered: {
        const out = [];
        const want = root.filterMode;
        for (const entry of root.media) {
            if (want !== "all" && want !== "") {
                let orientation = "";
                if (entry.width > 0 && entry.height > 0)
                    orientation = entry.width >= entry.height ? "landscape" : "portrait";
                else
                    orientation = WallpaperService.orientationOf(entry.path);
                if (orientation !== "" && orientation !== want)
                    continue;
            }
            out.push(entry);
        }
        return out;
    }

    function chooseEntry(entry: var): void {
        if (entry && entry.path)
            root.chosen(entry.path);
    }

    function chooseCurrent(): void {
        const entry = root.filtered[grid.currentIndex];
        if (entry)
            root.chooseEntry(entry);
    }

    function scrollPage(direction: int): void {
        const count = root.filtered.length;
        if (count === 0)
            return;
        const maxY = Math.max(0, grid.contentHeight - grid.height);
        if (maxY <= 0)
            return;
        const from = pageScroll.running ? pageScroll.to : grid.contentY;
        const targetY = Math.max(0, Math.min(maxY, from + direction * grid.height * 0.9));
        const cols = Math.max(1, Math.floor(grid.width / grid.cellWidth));
        const firstRow = Math.max(0, Math.round(targetY / grid.cellHeight));
        const col = Math.max(0, grid.currentIndex % cols);
        grid.currentIndex = Math.max(0, Math.min(count - 1, firstRow * cols + col));
        pageScroll.stop();
        pageScroll.to = targetY;
        pageScroll.start();
    }

    function focusFirst(): void {
        if (root.filtered.length > 0 && grid.currentIndex < 0)
            grid.currentIndex = 0;
        grid.forceActiveFocus();
        if (grid.currentIndex >= 0)
            grid.positionViewAtIndex(grid.currentIndex, GridView.Contain);
    }

    function decodePaths(urls: var): var {
        const out = [];
        if (!urls)
            return out;
        for (let i = 0; i < urls.length; i++) {
            let s = String(urls[i]);
            if (s.indexOf("file://") === 0) {
                s = s.replace(/^file:\/\/localhost/, "").replace(/^file:\/\//, "");
                try {
                    s = decodeURIComponent(s);
                } catch (e) {}
            }
            if (s !== "")
                out.push(s);
        }
        return out;
    }

    onPreferredOrientationChanged: if (root.filterMode !== "all") root.filterMode = root.preferredOrientation
    onFilteredChanged: {
        if (root.filtered.length === 0) {
            grid.currentIndex = -1;
            return;
        }
        const index = root.filtered.findIndex(e => e.path === root.selectedPath);
        grid.currentIndex = index >= 0 ? index : 0;
    }
    Component.onCompleted: {
        if (root.filterMode === "")
            root.filterMode = root.preferredOrientation;
        const index = root.filtered.findIndex(e => e.path === root.selectedPath);
        if (index >= 0)
            grid.currentIndex = index;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: "Library"
                color: Theme.textDim
                font.pixelSize: 12
                font.weight: Font.Medium
            }

            PanelButton {
                implicitHeight: 26
                text: "Import…"
                onClicked: root.importRequested()
            }

            PanelButton {
                implicitHeight: 26
                text: "Import folder…"
                onClicked: root.folderImportRequested()
            }
        }

        ChipSelector {
            Layout.fillWidth: true
            options: ["landscape", "portrait", "all"]
            labels: ({ landscape: "Landscape", portrait: "Portrait", all: "All" })
            value: root.filterMode
            onSelected: v => root.filterMode = v
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: Theme.fill("#131313")
            clip: true

            ScriptModel {
                id: gridModel

                values: root.filtered
                objectProp: "path"
            }

            NumberAnimation {
                id: pageScroll

                target: grid
                property: "contentY"
                duration: 160
                easing.type: Easing.OutCubic
            }

            GridView {
                id: grid

                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.topMargin: 6
                anchors.bottomMargin: 6
                anchors.rightMargin: 10
                model: gridModel
                cellWidth: Math.max(84, Math.floor(width / Math.max(1, Math.floor(width / 104))))
                cellHeight: 92
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick
                focus: true
                activeFocusOnTab: true
                keyNavigationEnabled: true

                Keys.onReturnPressed: root.chooseCurrent()
                Keys.onEnterPressed: root.chooseCurrent()
                Keys.onSpacePressed: root.chooseCurrent()

                delegate: Item {
                    id: tile

                    required property var modelData
                    required property int index

                    readonly property bool selected: modelData.path === root.selectedPath
                    readonly property bool hovered: tileArea.containsMouse
                    readonly property bool focused: grid.activeFocus && grid.currentIndex === index

                    width: grid.cellWidth
                    height: grid.cellHeight

                    ClippingRectangle {
                        id: thumb

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 5
                        height: 60
                        radius: 5
                        color: Theme.fill("#1c1c1c")
                        border.width: tile.selected ? 2 : (tile.hovered || tile.focused ? 1 : 0)
                        border.color: tile.selected || tile.hovered || tile.focused ? Theme.text : "transparent"

                        Image {
                            anchors.fill: parent
                            source: WallpaperService.previewUrl(tile.modelData.path)
                            sourceSize: Qt.size(320, 320)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            smooth: true
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: "#000000"
                            opacity: tile.selected ? 0 : (tile.hovered || tile.focused ? 0.05 : 0.18)
                        }
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: thumb.bottom
                        anchors.topMargin: 3
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        text: tile.modelData.title || tile.modelData.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: tile.selected ? Theme.text : Theme.textDim
                        font.pixelSize: 10
                        horizontalAlignment: Text.AlignHCenter
                    }

                    MouseArea {
                        id: tileArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            grid.currentIndex = tile.index;
                            grid.forceActiveFocus();
                            root.chooseEntry(tile.modelData);
                        }
                    }

                    Rectangle {
                        id: removeButton

                        anchors.top: thumb.top
                        anchors.right: thumb.right
                        anchors.topMargin: 3
                        anchors.rightMargin: 3
                        width: 18
                        height: 18
                        radius: 9
                        z: 2
                        color: removeArea.containsMouse ? "#f08080" : "#e06c6c"
                        opacity: tile.hovered || tile.focused || removeArea.containsMouse ? 1 : 0.85

                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            color: "#ffffff"
                            font.pixelSize: 13
                            font.weight: Font.Bold
                        }

                        MouseArea {
                            id: removeArea

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.removeRequested(tile.modelData.path)
                        }
                    }
                }
            }

            ScrollBar {
                id: vbar

                anchors.top: grid.top
                anchors.bottom: grid.bottom
                anchors.right: parent.right
                anchors.rightMargin: 3
                width: 6
                padding: 1
                orientation: Qt.Vertical
                policy: ScrollBar.AlwaysOn
                visible: grid.contentHeight > grid.height + 1
                size: Math.min(1, grid.visibleArea.heightRatio)
                position: grid.visibleArea.yPosition
                onPositionChanged: {
                    if (pressed)
                        grid.contentY = Math.max(0, Math.min(grid.contentHeight - grid.height, position * grid.contentHeight));
                }

                background: Rectangle {
                    color: "transparent"
                }
                contentItem: Rectangle {
                    implicitWidth: 4
                    radius: 2
                    color: vbar.pressed ? Theme.text : (vbar.hovered ? Theme.textDim : Theme.adapt("#3a3a3a"))
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.filtered.length === 0
                width: Math.min(parent.width - 48, 260)
                text: root.media.length === 0
                    ? "No images in the library yet"
                    : "No images match this orientation"
                color: Theme.textDim
                font.pixelSize: 11
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            DropArea {
                anchors.fill: parent
                onDropped: drop => {
                    const paths = root.decodePaths(drop.urls);
                    if (paths.length > 0) {
                        drop.acceptProposedAction();
                        root.filesDropped(paths);
                    }
                }
            }
        }
    }
}
