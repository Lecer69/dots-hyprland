import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import qs.settings.data
import qs.notification
import qs.tools

PanelWindow {
    id: root

    property bool hidden: false

    readonly property var overlaySettings: SettingsData.s.overlay
    readonly property var selectedScreen: {
        const screens = Quickshell.screens
        const picked = screens.find(s => s.name === root.overlaySettings.monitor)
        if (picked)
            return picked
        return screens.find(s => s.width >= s.height) ?? screens[0] ?? null
    }
    readonly property var hyprMonitor: Hyprland.monitorFor(root.selectedScreen)
    readonly property bool fullscreen: HyprlandData.hasFullscreen(root.hyprMonitor?.activeWorkspace?.id ?? -1)

    screen: root.selectedScreen
    visible: root.overlaySettings.enabled && !root.hidden && root.selectedScreen !== null
        && (!root.overlaySettings.fullscreenOnly || root.fullscreen)
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusiveZone: -1
    WlrLayershell.namespace: "quickshell:overlay"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {}

    PwObjectTracker {
        objects: Pipewire.defaultAudioSource ? [Pipewire.defaultAudioSource] : []
    }

    readonly property bool micMuted: Pipewire.defaultAudioSource?.audio?.muted ?? false

    // Stays active while the overlay's own content or appearance updates
    property bool _active: true
    property bool _watchingVice: false

    function wake(): void {
        root._active = true;
        if (root.overlaySettings.enabled)
            inactiveTimer.restart();
        else
            inactiveTimer.stop();
    }

    function _syncViceWatch(): void {
        const wanted = root.overlaySettings.enabled && root.overlaySettings.showRecording;
        if (wanted === root._watchingVice)
            return;
        root._watchingVice = wanted;
        if (wanted)
            ViceState.retain();
        else
            ViceState.release();
    }

    Timer {
        id: inactiveTimer

        interval: Math.max(1, Math.min(30, root.overlaySettings.inactiveAfter)) * 1000
        repeat: false
        onTriggered: root._active = false
    }

    Component.onCompleted: {
        root.wake();
        root._syncViceWatch();
    }
    Component.onDestruction: {
        if (root._watchingVice) {
            root._watchingVice = false;
            ViceState.release();
        }
    }
    onVisibleChanged: if (root.visible) root.wake()
    onMicMutedChanged: if (root.overlaySettings.showMic) root.wake()
    onRecentUnreadChanged: if (root.overlaySettings.showNotifications) root.wake()

    Connections {
        target: root.overlaySettings

        function onEnabledChanged() {
            root.wake();
            root._syncViceWatch();
        }
        function onInactiveAfterChanged() { root.wake(); }
        function onShowMicChanged() { root.wake(); }
        function onShowMicAlwaysChanged() { root.wake(); }
        function onShowNotificationsChanged() { root.wake(); }
        function onShowRecordingChanged() {
            root.wake();
            root._syncViceWatch();
        }
        function onPositionXChanged() { root.wake(); }
        function onPositionYChanged() { root.wake(); }
        function onLineWidthChanged() { root.wake(); }
        function onScaleChanged() { root.wake(); }
        function onOpacityChanged() { root.wake(); }
        function onInactiveOpacityChanged() { root.wake(); }
        function onInactiveScaleChanged() { root.wake(); }
        function onVerticalChanged() { root.wake(); }
        function onFlipChanged() { root.wake(); }
        function onMonitorChanged() { root.wake(); }
    }

    Connections {
        target: ViceState

        function onReadyChanged() {
            if (root.overlaySettings.showRecording)
                root.wake();
        }
    }

    readonly property real currentOpacity: root._active ? root.overlaySettings.opacity : root.overlaySettings.inactiveOpacity / 100
    readonly property int currentScale: root._active ? root.overlaySettings.scale : root.overlaySettings.inactiveScale

    property real now: Date.now()
    readonly property int recentUnread: {
        const cutoff = root.now - 10 * 60000;
        let count = 0;
        for (const entry of NotificationHistory.entries) {
            if (entry.unread && (entry.timestamp ?? 0) >= cutoff)
                count++;
        }
        return count;
    }

    Timer {
        interval: 10000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    OverlayContent {
        id: content

        preview: false
        micMuted: root.micMuted
        unread: root.recentUnread
        showMic: root.overlaySettings.showMic
        showMicAlways: root.overlaySettings.showMicAlways
        showNotifications: root.overlaySettings.showNotifications
        recording: ViceState.ready
        showRecording: root.overlaySettings.showRecording
        vertical: root.overlaySettings.vertical
        flip: root.overlaySettings.flip
        lineWidth: root.overlaySettings.lineWidth
        uiScale: root.currentScale
        contentOpacity: root.currentOpacity

        x: Math.max(0, Math.min(Math.max(0, root.width - width),
            Math.round(root.width * root.overlaySettings.positionX / 100 - content.lineCenterX)))
        y: Math.max(0, Math.min(Math.max(0, root.height - height),
            Math.round(root.height * root.overlaySettings.positionY / 100 - content.lineCenterY)))
    }
}
