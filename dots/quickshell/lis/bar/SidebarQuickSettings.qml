import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import qs.common
import qs.settings.data
import qs.gamma
import qs.notification
import qs.brightness
import qs.audio

// Quick toggles and sliders at the top of the right sidebar
Rectangle {
    id: root

    property var screen: null
    property bool open: false
    property bool editing: false

    signal closeRequested()

    readonly property real tileSize: Math.min(64, Math.max(0, (root.width - 24 - 8 * 4) / 5))

    readonly property var defaultButtons: ["mute", "deafen", "awake", "gamemode", "dnd", "nightlight", "wifi", "bluetooth", "colorpicker", "screenshot"]
    readonly property var actions: [
        { id: "wifi", label: "Wi-Fi" },
        { id: "bluetooth", label: "Bluetooth" },
        { id: "mute", label: "Mute" },
        { id: "deafen", label: "Deafen" },
        { id: "awake", label: "Keep Awake" },
        { id: "gamemode", label: "Game Mode" },
        { id: "dnd", label: "Do Not Disturb" },
        { id: "nightlight", label: "Night Light" },
        { id: "colorpicker", label: "Color Picker" },
        { id: "screenshot", label: "Screenshot" }
    ]

    readonly property var activeIds: {
        const saved = SettingsData.s.sidebar.quickButtons ?? root.defaultButtons;
        const out = [];
        for (let i = 0; i < saved.length; i++) {
            const id = saved[i];
            if (root.actions.some(a => a.id === id) && !out.includes(id))
                out.push(id);
        }
        return out;
    }
    readonly property var activeActions: root.activeIds.map(id => {
        const action = root.actions.find(a => a.id === id);
        return {
            id: action.id,
            label: action.label,
            icon: root.actionIcon(action.id),
            active: root.actionActive(action.id)
        };
    })
    readonly property var hiddenActions: root.actions.filter(a => !root.activeIds.includes(a.id))
        .map(a => ({ id: a.id, label: a.label, icon: root.actionIcon(a.id) }))

    readonly property var brightnessDevice: BrightnessService.device(root.screen?.name ?? "")

    implicitHeight: content.implicitHeight + 20

    onOpenChanged: {
        if (!root.open)
            root.editing = false;
    }

    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }

    PwObjectTracker {
        objects: Pipewire.defaultAudioSource ? [Pipewire.defaultAudioSource] : []
    }

    function actionActive(id: string): bool {
        if (id === "wifi")
            return Networking.wifiHardwareEnabled && Networking.wifiEnabled;

        if (id === "bluetooth")
            return Bluetooth.defaultAdapter?.enabled ?? false;

        if (id === "mute")
            return Pipewire.defaultAudioSource?.audio?.muted ?? false;

        if (id === "deafen")
            return Pipewire.defaultAudioSink?.audio?.muted ?? false;

        if (id === "awake")
            return IdleInhibitState.idleInhibited;

        if (id === "gamemode")
            return GameModeState.active;

        if (id === "dnd")
            return NotificationState.dnd;

        if (id === "nightlight")
            return GammaService.nightLight;

        return false;
    }

    function actionIcon(id: string): string {
        if (id === "wifi")
            return Networking.wifiHardwareEnabled && Networking.wifiEnabled ? "../icons/wifi.svg" : "../icons/wifi-disconnect.svg";

        if (id === "bluetooth")
            return Bluetooth.defaultAdapter?.enabled ? "../icons/bluetooth.svg" : "../icons/bluetooth-disabled.svg";

        if (id === "mute")
            return Pipewire.defaultAudioSource?.audio?.muted ? "../icons/mic-off.svg" : "../icons/mic-on.svg";

        if (id === "deafen") {
            if (Pipewire.defaultAudioSink?.audio?.muted)
                return "../icons/PiSpeakerSimpleSlashFill.svg";
            const volume = Pipewire.defaultAudioSink?.audio?.volume ?? 0;
            if (volume <= 0)
                return "../icons/speaker-empty.svg";
            return volume < 0.5 ? "../icons/speaker-low.svg" : "../icons/speaker-high.svg";
        }

        if (id === "awake")
            return IdleInhibitState.idleInhibited ? "../icons/sleep-off.svg" : "../icons/sleep.svg";

        if (id === "gamemode")
            return GameModeState.active ? "../icons/gamemode-on.svg" : "../icons/gamemode-off.svg";

        if (id === "dnd")
            return NotificationState.dnd ? "../icons/notification-off.svg" : "../icons/notification.svg";

        if (id === "nightlight")
            return GammaService.nightLight ? "../icons/night-light-on.svg" : "../icons/night-light.svg";

        if (id === "colorpicker")
            return "../icons/color-picker.svg";

        return "../icons/screenshot.svg";
    }

    function runAction(id: string): void {
        if (id === "wifi") {
            if (Networking.wifiHardwareEnabled)
                Networking.wifiEnabled = !Networking.wifiEnabled;
        } else if (id === "bluetooth") {
            const adapter = Bluetooth.defaultAdapter;
            if (adapter && adapter.state !== BluetoothAdapterState.Blocked)
                adapter.enabled = !adapter.enabled;
        } else if (id === "mute") {
            const audio = Pipewire.defaultAudioSource?.audio;
            if (audio) {
                const muted = !audio.muted;
                audio.muted = muted;
                Quickshell.execDetached(["paplay", Quickshell.env("HOME") + (muted ? "/.config/hypr/sounds/mute.wav" : "/.config/hypr/sounds/unmute.wav")]);
            }
        } else if (id === "deafen") {
            const audio = Pipewire.defaultAudioSink?.audio;
            if (audio) audio.muted = !audio.muted;
        } else if (id === "awake") {
            IdleInhibitState.toggle();
        } else if (id === "gamemode") {
            GameModeState.toggle();
        } else if (id === "dnd") {
            NotificationState.toggle();
        } else if (id === "nightlight") {
            GammaService.toggleNightLight();
        } else if (id === "colorpicker") {
            Quickshell.execDetached(["hyprpicker", "-a"]);
        } else if (id === "screenshot") {
            root.closeRequested();
            screenshotTimer.restart();
        }
    }

    function saveOrder(ids: var): void {
        const clean = [];
        for (let i = 0; i < ids.length; i++) {
            if (root.actions.some(a => a.id === ids[i]) && !clean.includes(ids[i]))
                clean.push(ids[i]);
        }
        SettingsData.s.sidebar.quickButtons = clean;
    }

    function moveAction(id: string, delta: int): void {
        const ids = root.activeIds.slice();
        const from = ids.indexOf(id);
        const to = from + delta;
        if (from < 0 || to < 0 || to >= ids.length)
            return;
        ids.splice(from, 1);
        ids.splice(to, 0, id);
        root.saveOrder(ids);
    }

    function addAction(id: string): void {
        if (root.activeIds.includes(id))
            return;
        root.saveOrder(root.activeIds.concat([id]));
    }

    function removeAction(id: string): void {
        root.saveOrder(root.activeIds.filter(x => x !== id));
    }

    radius: 12
    color: Theme.panelSurface
    border.color: Theme.border
    border.width: 1

    PanelBackdrop {}

    ColumnLayout {
        id: content

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: 10
            leftMargin: 12
            rightMargin: 12
        }
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: "Quick Settings"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.textDim
            }

            SidebarIconButton {
                visible: !root.editing
                icon: "../icons/edit.svg"
                onClicked: root.editing = true
            }

            SidebarTextButton {
                visible: root.editing
                label: "Done"
                onClicked: root.editing = false
            }
        }

        Grid {
            id: tilesGrid

            Layout.alignment: Qt.AlignHCenter
            visible: !root.editing
            columns: 5
            spacing: 8

            Repeater {
                // Keyed, so a toggled tile keeps the focus
                model: ScriptModel {
                    values: root.activeActions
                    objectProp: "id"
                }

                QuickTile {
                    required property var modelData

                    width: root.tileSize
                    height: root.tileSize
                    action: modelData
                    onClicked: root.runAction(modelData.id)
                    onRightClicked: {
                        if (modelData.id === "wifi") {
                            root.closeRequested();
                            networkWindow.shown = true;
                        } else if (modelData.id === "bluetooth") {
                            root.closeRequested();
                            bluetoothWindow.shown = true;
                        }
                    }
                }
            }
        }

        Text {
            Layout.leftMargin: 4
            visible: !root.editing && root.activeActions.length === 0
            text: "No quick buttons"
            color: Theme.textDim
            font.pixelSize: 11
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            visible: !root.editing
            spacing: 6

            VolumeControl {
                Layout.fillWidth: true
                wheelEnabled: false
                node: Pipewire.defaultAudioSink
            }

            VolumeControl {
                Layout.fillWidth: true
                wheelEnabled: false
                visible: Pipewire.defaultAudioSource !== null
                node: Pipewire.defaultAudioSource
                input: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Icon {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    sourceSize: Qt.size(16, 16)
                    fillMode: Image.PreserveAspectFit
                    opacity: 0.7
                    source: (root.brightnessDevice?.brightness ?? 0) > 0.5 ? "../icons/brightness-high.svg" : "../icons/brightness-low.svg"
                }

                PanelSlider {
                    Layout.fillWidth: true
                    wheelEnabled: false
                    value: root.brightnessDevice?.brightness ?? 0
                    opacity: root.brightnessDevice?.ready ? 1 : 0.4
                    onMoved: v => {
                        if (root.brightnessDevice?.ready)
                            root.brightnessDevice.setBrightness(v);
                    }
                }

                Text {
                    Layout.preferredWidth: 36
                    horizontalAlignment: Text.AlignRight
                    text: root.brightnessDevice?.ready ? Math.round(root.brightnessDevice.brightness * 100) + "%" : "—"
                    color: Theme.adapt("#999999")
                    font.pixelSize: 12
                }
            }
        }

        Item {
            Layout.fillWidth: true
            visible: root.editing
            implicitHeight: root.activeIds.length > 0 ? editColumn.implicitHeight : 24

            Flickable {
                anchors.fill: parent
                visible: root.activeIds.length > 0
                contentWidth: width
                contentHeight: editColumn.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height

                Column {
                    id: editColumn

                    width: parent.width
                    spacing: 2

                    move: Transition {
                        NumberAnimation { properties: "y"; duration: 150; easing.type: Easing.OutCubic }
                    }

                    Repeater {
                        id: editRepeater

                        model: ScriptModel {
                            values: reorder.arrange(root.activeActions)
                            objectProp: "id"
                        }

                        delegate: Item {
                            id: editWrap

                            required property var modelData

                            readonly property bool isDragged: reorder.key === editWrap.modelData.id

                            width: editColumn.width
                            height: editRow.height
                            z: editWrap.isDragged ? 10 : 0

                            QuickEditRow {
                                id: editRow

                                width: parent.width
                                action: editWrap.modelData
                                dragged: editWrap.isDragged
                                dragSpace: editColumn
                                onDragStarted: y => {
                                    const ids = root.activeActions.map(a => a.id);
                                    reorder.start(ids, editWrap.modelData.id, y, 0, ids.length - 1);
                                }
                                onDragMoved: y => reorder.move(y)
                                onDragEnded: reorder.end()
                                onMoveRequested: delta => root.moveAction(editWrap.modelData.id, delta)
                                onRemoveRequested: root.removeAction(editWrap.modelData.id)
                            }
                        }
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 4
                visible: root.activeIds.length === 0
                text: "No quick buttons"
                color: Theme.textDim
                font.pixelSize: 11
            }
        }

        Text {
            Layout.leftMargin: 4
            Layout.topMargin: 2
            visible: root.editing && root.hiddenActions.length > 0
            text: "Add"
            font.pixelSize: 12
            font.weight: Font.Medium
            color: Theme.textDim
        }

        Flow {
            Layout.fillWidth: true
            visible: root.editing && root.hiddenActions.length > 0
            spacing: 6

            Repeater {
                model: root.hiddenActions

                Rectangle {
                    id: addChip

                    required property var modelData

                    width: addChipContent.implicitWidth + 16
                    height: 26
                    radius: 6
                    color: addArea.containsMouse ? Theme.hover : Theme.fill("#151515")
                    border.width: 1
                    border.color: addArea.containsMouse ? Theme.border : "transparent"

                    Row {
                        id: addChipContent

                        anchors.centerIn: parent
                        spacing: 5

                        Icon {
                            width: 12
                            height: 12
                            source: addChip.modelData.icon
                            sourceSize: Qt.size(12, 12)
                            fillMode: Image.PreserveAspectFit
                            opacity: 0.8
                        }

                        Text {
                            text: addChip.modelData.label
                            color: Theme.text
                            font.pixelSize: 11
                        }
                    }

                    MouseArea {
                        id: addArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.addAction(addChip.modelData.id)
                    }
                }
            }
        }
    }

    Timer {
        id: screenshotTimer

        // After the sidebar's close slide
        interval: 220
        onTriggered: Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/hypr/hyprland/scripts/screenshot-region.sh"])
    }

    Reorder {
        id: reorder

        column: editColumn
        repeater: editRepeater
        onDropped: ids => root.saveOrder(ids)
    }

    component QuickTile: Rectangle {
        id: tile

        property var action: null
        signal clicked()
        signal rightClicked()

        radius: width / 2
        color: {

            if (tile.action?.active)
                return tile.activeFocus ? Theme.fill("#333333") : Theme.fill("#262626");

            if (tile.activeFocus)
                return Theme.fill("#262626");

            return tileHover.hovered ? Theme.hover : Theme.fill("#151515");
        }
        border.width: 1
        border.color: tile.action?.active || tile.activeFocus || tileHover.hovered ? Theme.border : "transparent"

        activeFocusOnTab: true
        Keys.onSpacePressed: tile.clicked()
        Keys.onReturnPressed: tile.clicked()
        Keys.onEnterPressed: tile.clicked()

        Icon {
            anchors.centerIn: parent
            width: 22
            height: 22
            source: tile.action?.icon ?? ""
            sourceSize: Qt.size(22, 22)
            fillMode: Image.PreserveAspectFit
            smooth: true
            opacity: tile.action?.active || tileHover.hovered || tile.activeFocus ? 1 : 0.7
        }

        HoverHandler {
            id: tileHover
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: function(mouse) {
                if (mouse.button === Qt.RightButton)
                    tile.rightClicked();
                else
                    tile.clicked();
            }
        }
    }

    component QuickEditRow: Rectangle {
        id: row

        required property var action
        property bool dragged: false
        property Item dragSpace: null

        signal dragStarted(real y)
        signal dragMoved(real y)
        signal dragEnded()
        signal moveRequested(int delta)
        signal removeRequested()

        height: 30
        radius: 6
        color: row.dragged ? Theme.border : rowHover.hovered ? Theme.hover : "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            spacing: 6

            Item {
                Layout.preferredWidth: 18
                Layout.preferredHeight: 24

                Column {
                    anchors.centerIn: parent
                    spacing: 3

                    Repeater {
                        model: 3

                        Row {
                            spacing: 3

                            Rectangle { width: 3; height: 3; radius: 1.5; color: Theme.adapt("#555555") }
                            Rectangle { width: 3; height: 3; radius: 1.5; color: Theme.adapt("#555555") }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.SizeVerCursor
                    preventStealing: true
                    onPressed: mouse => row.dragStarted(mapToItem(row.dragSpace, mouse.x, mouse.y).y)
                    onPositionChanged: mouse => row.dragMoved(mapToItem(row.dragSpace, mouse.x, mouse.y).y)
                    onReleased: row.dragEnded()
                    onCanceled: row.dragEnded()
                }
            }

            Icon {
                Layout.preferredWidth: 14
                Layout.preferredHeight: 14
                source: row.action.icon
                sourceSize: Qt.size(14, 14)
                fillMode: Image.PreserveAspectFit
                opacity: 0.85
            }

            Text {
                Layout.fillWidth: true
                text: row.action.label
                color: Theme.text
                font.pixelSize: 12
                elide: Text.ElideRight
            }

            SidebarTextButton {
                label: "↑"
                onClicked: row.moveRequested(-1)
            }

            SidebarTextButton {
                label: "↓"
                onClicked: row.moveRequested(1)
            }

            SidebarTextButton {
                label: "×"
                onClicked: row.removeRequested()
            }
        }

        HoverHandler {
            id: rowHover
        }
    }

    component SidebarTextButton: Item {
        id: button

        property string label: ""
        signal clicked()

        implicitWidth: Math.max(label === "Done" ? 0 : 22, textLabel.implicitWidth + 12)
        implicitHeight: 24

        activeFocusOnTab: true
        Keys.onSpacePressed: button.clicked()
        Keys.onReturnPressed: button.clicked()
        Keys.onEnterPressed: button.clicked()

        Rectangle {
            anchors.fill: parent
            radius: 5
            color: buttonArea.containsMouse || button.activeFocus ? Theme.hover : "transparent"
        }

        Text {
            id: textLabel

            anchors.centerIn: parent
            text: button.label
            color: buttonArea.containsMouse || button.activeFocus ? Theme.adapt("#dddddd") : Theme.textDim
            font.pixelSize: button.label === "Done" ? 12 : 13
        }

        MouseArea {
            id: buttonArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }
}
