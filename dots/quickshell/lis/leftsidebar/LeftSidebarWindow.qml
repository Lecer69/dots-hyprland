import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.settings.data

// Left-edge sidebar on the focused screen
Scope {
    id: root

    property var targetScreen: null
    property bool isOpen: false
    readonly property var screen: root.targetScreen
        ?? Quickshell.screens.find(s => s.name === screenState.targetName)
        ?? Quickshell.screens.find(s => s.name === screenState.startName)
        ?? Quickshell.screens[0]
    readonly property bool cached: SettingsData.s.general.cacheSidebars ?? true

    PersistentProperties {
        id: screenState
        reloadableId: "leftsidebarScreen"
        property string targetName: ""
        property string startName: ""
    }

    onTargetScreenChanged: screenState.targetName = root.targetScreen?.name ?? ""

    Component.onCompleted: {
        if (screenState.startName === "")
            screenState.startName = (root.focusedScreen() ?? Quickshell.screens[0])?.name ?? "";
    }

    signal todoRequested()

    function focusedScreen(): var {
        return Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null;
    }

    // Closes instead when already open on that screen
    function toggle(screen: var): void {
        if (root.isOpen && root.screen === screen) {
            root.isOpen = false;
            return;
        }
        root.targetScreen = screen;
        root.isOpen = true;
    }

    IpcHandler {
        target: "leftsidebar"

        function toggle(): void {
            root.toggle(root.focusedScreen());
        }

        function close(): void {
            root.isOpen = false;
        }
    }

    GlobalShortcut {
        name: "leftsidebar"
        description: "Toggles the left sidebar"
        onPressed: root.toggle(root.focusedScreen())
    }

    // Click-outside catcher, on the top layer so the sidebar stays above it
    PanelWindow {
        screen: root.screen
        visible: root.isOpen
        color: "transparent"
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:leftsidebarbackdrop"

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
            width: root.isOpen ? panel.width : 0
            height: root.isOpen ? panel.height : 0
        }
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: keyboard.mode
        WlrLayershell.namespace: "quickshell:leftsidebar"

        anchors {
            top: true
            bottom: true
            left: true
        }

        margins {
            top: 8
            bottom: 8
            left: 8
        }

        PanelKeyboard {
            id: keyboard

            open: root.isOpen
            initialFocus: panel.initialFocus
        }

        Shortcut {
            sequences: ["Escape"]
            enabled: root.isOpen
            onActivated: root.isOpen = false
        }

        LeftSidebarPanel {
            id: panel

            property real slide: !root.cached ? 0 : (root.isOpen ? 0 : -(width + 8))

            anchors.fill: parent
            opacity: !root.cached ? 1 : (root.isOpen ? 1 : 0)
            enabled: root.isOpen
            transform: Translate { x: panel.slide }
            shown: root.isOpen

            Behavior on opacity {
                enabled: root.cached
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            Behavior on slide {
                enabled: root.cached
                NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
            }
            onCloseRequested: root.isOpen = false
            onTodoRequested: {
                root.isOpen = false;
                root.todoRequested();
            }
        }
    }
}
