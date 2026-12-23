import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.settings.data
import qs.common
import qs.overlay

// A scaled-down monitor showing the overlay over its wallpaper; drag inside to set its position
Item {
    id: root

    readonly property var settings: SettingsData.s.overlay
    readonly property var screens: Quickshell.screens
    readonly property var screen: {
        const picked = root.screens.find(s => s.name === root.settings.monitor)
        if (picked)
            return picked
        return root.screens.find(s => s.width >= s.height) ?? root.screens[0] ?? null
    }
    readonly property string wallpaper: screenLock.wallpaperFor(root.screen?.name ?? "")
    readonly property real aspect: root.screen ? root.screen.width / root.screen.height : 16 / 9
    readonly property real maxW: Math.max(120, root.width - 32)
    readonly property real maxH: Math.max(80, root.height - 24)
    readonly property real stageW: Math.min(root.maxW, root.maxH * root.aspect)
    readonly property real stageH: root.stageW / root.aspect

    function setPosition(mx: real, my: real): void {
        root.settings.positionX = Math.max(0, Math.min(100, Math.round(mx / frame.width * 100)));
        root.settings.positionY = Math.max(0, Math.min(100, Math.round(my / frame.height * 100)));
    }

    ClippingRectangle {
        id: frame

        anchors.centerIn: parent
        width: root.stageW
        height: root.stageH
        radius: 8
        color: "black"
        border.width: 1
        border.color: Theme.border

        Image {
            anchors.fill: parent
            source: root.wallpaper === "" ? "" : "file://" + root.wallpaper.split("/").map(encodeURIComponent).join("/")
            sourceSize.width: 1024
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        OverlayContent {
            id: sample

            preview: true
            micMuted: !root.settings.showMicAlways
            unread: 1
            showMic: root.settings.showMic
            showMicAlways: root.settings.showMicAlways
            showNotifications: root.settings.showNotifications
            recording: true
            showRecording: root.settings.showRecording
            vertical: root.settings.vertical
            flip: root.settings.flip
            lineWidth: root.settings.lineWidth
            uiScale: root.settings.scale * 0.75
            contentOpacity: root.settings.opacity

            x: Math.max(0, Math.min(Math.max(0, frame.width - width),
                Math.round(frame.width * root.settings.positionX / 100 - sample.lineCenterX)))
            y: Math.max(0, Math.min(Math.max(0, frame.height - height),
                Math.round(frame.height * root.settings.positionY / 100 - sample.lineCenterY)))
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor

            onPressed: mouse => root.setPosition(mouse.x, mouse.y)
            onPositionChanged: mouse => {
                if (pressed)
                    root.setPosition(mouse.x, mouse.y);
            }
        }
    }
}
