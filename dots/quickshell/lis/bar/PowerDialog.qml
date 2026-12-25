import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import qs.common

PanelWindow {
    id: root

    property bool isOpen: false
    property var targetScreen: null
    property var pendingAction: null

    // Logind's answer to CanHibernate: "yes", "no", "na" (no disk swap to resume from) or "challenge"
    property string hibernateState: ""

    // "challenge" hibernates too, polkit just asks first
    readonly property bool canHibernate: root.hibernateState === "yes" || root.hibernateState === "challenge"
    // Empty until the check answers, so a disabled button doesn't accuse anything yet
    readonly property string hibernateWarning: {
        if (root.hibernateState === "")
            return "";
        return root.hibernateState === "na" ? "needs disk swap" : "unavailable";
    }

    property Process _hibernateCheck: Process {
        command: ["sh", "-c", "busctl call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager CanHibernate"]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = text.match(/"(yes|no|na|challenge)"/);
                root.hibernateState = match ? match[1] : "";
            }
        }
    }

    Component.onCompleted: root._hibernateCheck.running = true

    // Stays mapped while the buttons fade out
    visible: isOpen || buttonGrid.opacity > 0.01
    color: "transparent"
    // Null means the primary screen
    screen: root.targetScreen

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: keyboard.mode
    WlrLayershell.exclusiveZone: -1
    WlrLayershell.namespace: "quickshell:power"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    PanelKeyboard {
        id: keyboard
        open: root.isOpen
        initialFocus: buttonGrid
    }

    Shortcut {
        sequences: ["Escape"]
        onActivated: root.isOpen = false
    }

    // Lets the close animation show before the action runs
    Timer {
        id: actionTimer
        interval: 300
        onTriggered: {
            if (root.pendingAction) {
                const action = root.pendingAction
                root.pendingAction = null
                action()
            }
        }
    }

    function run(action): void {
        root.pendingAction = action
        root.isOpen = false
        actionTimer.restart()
    }

    // lis can be gone while the shell runs, so resolve it at press time
    function _power(kind: string): void {
        const verb = kind === "reboot" ? "reboot" : "poweroff"
        Quickshell.execDetached(["sh", "-c",
            "if [ -x \"$HOME/.local/bin/lis\" ]; then exec \"$HOME/.local/bin/lis\" " + kind + "; "
            + "elif command -v systemctl >/dev/null 2>&1; then exec systemctl " + verb + "; "
            + "else exec loginctl " + verb + "; fi"])
    }

    function show(): void {
        root.targetScreen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
        root.isOpen = true
    }

    readonly property var buttons: [
        lockAction, suspendAction, logoutAction, taskManagerAction,
        hibernateAction, shutdownAction, rebootAction, firmwareAction
    ]

    // Four per row; anything past an edge stays put
    function moveFocus(from: Item, dx: int, dy: int): void {
        const list = root.buttons.filter(b => b.visible)
        const index = list.indexOf(from)
        if (index < 0) return

        const row = Math.floor(index / 4)
        let next = index + dx

        if (dy !== 0) {
            const target = row + dy
            if (target < 0 || target * 4 >= list.length) return
            // A shorter last row ends at its last item
            next = Math.min(target * 4 + (index % 4), list.length - 1)
        } else if (next < 0 || Math.floor(next / 4) !== row) {
            return
        }
        list[next].forceActiveFocus()
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: buttonGrid.opacity * 0.5

        MouseArea {
            anchors.fill: parent
            onClicked: root.isOpen = false
        }
    }

    // Nothing picked on open, so a stray Enter does nothing
    Grid {
        id: buttonGrid

        anchors.centerIn: parent
        columns: 4
        spacing: 32

        Keys.onLeftPressed: lockAction.forceActiveFocus()
        Keys.onRightPressed: lockAction.forceActiveFocus()
        Keys.onUpPressed: lockAction.forceActiveFocus()
        Keys.onDownPressed: lockAction.forceActiveFocus()

        opacity: root.isOpen ? 1 : 0
        scale: root.isOpen ? 1 : 0.95

        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        PowerAction {
            id: lockAction

            index: 0
            label: "Lock"
            iconSource: "../icons/lock.svg"
            accent: Theme.adapt("#cba6f7")
            onActivated: {
                root.isOpen = false
                screenLock.lock()
            }
        }

        PowerAction {
            id: suspendAction

            index: 1
            label: "Suspend"
            iconSource: "../icons/sleep.svg"
            accent: Theme.adapt("#a6e3a1")
            onActivated: root.run(() => {
                screenLock.lock()
                Quickshell.execDetached(["sh", "-c", "sleep 0.3; systemctl suspend || loginctl suspend"])
            })
        }

        PowerAction {
            id: logoutAction

            index: 2
            label: "Log Out"
            iconSource: "../icons/exit.svg"
            accent: Theme.adapt("#f9e2af")
            onActivated: root.run(() => Hyprland.dispatch("exit"))
        }

        PowerAction {
            id: taskManagerAction

            index: 3
            label: "Task Manager"
            iconSource: "../icons/taskmanager.svg"
            accent: Theme.adapt("#94e2d5")
            onActivated: {
                root.isOpen = false
                taskManagerWindow.shown = true
            }
        }

        PowerAction {
            id: hibernateAction

            index: 4
            label: "Hibernate"
            iconSource: "../icons/hibernate.svg"
            accent: Theme.adapt("#89dceb")
            dimmed: !root.canHibernate
            warning: root.hibernateWarning
            onActivated: root.run(() => {
                screenLock.lock()
                Quickshell.execDetached(["sh", "-c", "sleep 0.3; systemctl hibernate || loginctl hibernate"])
            })
        }

        PowerAction {
            id: shutdownAction

            index: 5
            label: "Shut Down"
            iconSource: "../icons/power.svg"
            accent: Theme.adapt("#f38ba8")
            onActivated: root.run(() => root._power("shutdown"))
        }

        PowerAction {
            id: rebootAction

            index: 6
            label: "Reboot"
            iconSource: "../icons/restart.svg"
            accent: Theme.adapt("#89b4fa")
            onActivated: root.run(() => root._power("reboot"))
        }

        PowerAction {
            id: firmwareAction

            index: 7
            label: "Reboot to Firmware"
            iconSource: "../icons/settings.svg"
            accent: Theme.adapt("#fab387")
            onActivated: root.run(() => Quickshell.execDetached(["systemctl", "reboot", "--firmware-setup"]))
        }
    }

    component PowerAction: Item {
        id: action

        property string label: ""
        property string iconSource: ""
        property color accent: Theme.adapt("#ffffff")
        property int index: 0
        // Shown, but greyed out: the tooltip carries why instead of the label
        property bool dimmed: false
        property string warning: ""
        signal activated()

        readonly property bool lit: !action.dimmed && (mouse.containsMouse || action.activeFocus)
        // A dimmed one still explains itself on hover or focus
        readonly property bool hovered: mouse.containsMouse || action.activeFocus

        activeFocusOnTab: true
        Keys.onLeftPressed: root.moveFocus(action, -1, 0)
        Keys.onRightPressed: root.moveFocus(action, 1, 0)
        Keys.onUpPressed: root.moveFocus(action, 0, -1)
        Keys.onDownPressed: root.moveFocus(action, 0, 1)
        Keys.onSpacePressed: if (!action.dimmed) action.activated()
        Keys.onReturnPressed: if (!action.dimmed) action.activated()
        Keys.onEnterPressed: if (!action.dimmed) action.activated()

        width: 128
        height: 128

        // Staggered entrance
        readonly property int enterDelay: root.isOpen ? action.index * 60 : 0

        opacity: root.isOpen ? 1 : 0

        property real enterY: root.isOpen ? 0 : 12
        transform: Translate { y: action.enterY }

        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation { duration: action.enterDelay }
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }
        }

        Behavior on enterY {
            SequentialAnimation {
                PauseAnimation { duration: action.enterDelay }
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }
        }

        scale: mouse.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutQuad } }

        Rectangle {
            id: circleBg

            anchors.fill: parent
            radius: width / 2
            color: action.lit ? Theme.adapt("#1a1a1a") : Theme.adapt("#141414")
            border.width: 1
            border.color: action.lit ? action.accent : action.dimmed && action.hovered ? Theme.adapt("#4a4a4a") : Theme.adapt("#2a2a2a")

            // Greyed out without a warning look: the tooltip does the explaining
            opacity: action.dimmed ? 0.45 : 1

            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }

        Item {
            width: 52
            height: 52
            anchors.centerIn: parent

            Image {
                id: actionIcon

                anchors.fill: parent
                source: action.iconSource
                sourceSize.width: 104
                sourceSize.height: 104
                fillMode: Image.PreserveAspectFit
                smooth: true
                visible: false
                layer.enabled: true
            }

            MultiEffect {
                anchors.fill: actionIcon
                source: actionIcon
                colorization: 1.0
                colorizationColor: action.lit ? action.accent : action.dimmed && action.hovered ? Theme.adapt("#8a8a8a") : Theme.adapt("#bfbfbf")

                opacity: action.dimmed ? 0.45 : 1

                Behavior on colorizationColor { ColorAnimation { duration: 120 } }
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
        }

        // Label on hover
        Rectangle {
            id: tip

            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.top
                bottomMargin: 14
            }
            width: tipText.implicitWidth + 24
            height: 28
            radius: height / 2
            color: Theme.adapt("#121212")
            border.color: Theme.adapt("#2a2a2a")
            border.width: 1
            opacity: action.hovered ? 1 : 0
            visible: opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 120 } }

            Text {
                id: tipText

                anchors.centerIn: parent
                text: action.dimmed && action.warning !== "" ? action.label + " · " + action.warning : action.label
                color: action.dimmed ? Theme.textDim : Theme.text
                font.pixelSize: 12
            }
        }

        MouseArea {
            id: mouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: action.dimmed ? Qt.ForbiddenCursor : Qt.PointingHandCursor
            // A dimmed one does nothing on click, the tooltip says why
            onClicked: if (!action.dimmed) action.activated()
        }
    }

    IpcHandler {
        target: "power"

        function toggle(): void {
            root.isOpen = !root.isOpen;
        }
        function open(): void {
            root.show();
        }
        function close(): void {
            root.isOpen = false;
        }
    }

    GlobalShortcut {
        name: "power"
        description: "Toggles the power menu"
        onPressed: root.isOpen ? root.isOpen = false : root.show()
    }
}
