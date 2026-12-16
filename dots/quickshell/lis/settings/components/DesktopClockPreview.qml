import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.settings.data
import qs.common
import qs.desktop

// A scaled-down monitor showing the clock over its wallpaper; drag inside to set its position
Item {
    id: root

    property string monitor: ""
    readonly property var settings: SettingsData.s.desktopClock
    readonly property var screens: Quickshell.screens
    readonly property var screen: {
        const picked = root.screens.find(s => s.name === root.monitor)
        if (picked)
            return picked
        return root.screens.find(s => s.width >= s.height) ?? root.screens[0] ?? null
    }
    readonly property string screenName: root.screen?.name ?? ""
    readonly property var position: SettingsData.clockPosition(root.screenName)
    readonly property bool enabledOnMonitor: SettingsData.clockEnabledOn(root.screenName)
    readonly property string wallpaper: screenLock.wallpaperFor(root.screenName)
    readonly property real aspect: root.screen ? root.screen.width / root.screen.height : 16 / 9
    readonly property real maxW: Math.max(120, root.width - 32)
    readonly property real maxH: Math.max(80, root.height - 24)
    readonly property real stageW: Math.min(root.maxW, root.maxH * root.aspect)
    readonly property real stageH: root.stageW / root.aspect
    readonly property real previewFactor: 0.32
    readonly property real dialSize: Math.round(240 * root.settings.scale / 100 * root.previewFactor)
    readonly property bool digital: root.settings.type !== "dots"

    function setPosition(mx: real, my: real): void {
        if (root.screenName === "")
            return
        SettingsData.setClockPosition(root.screenName, mx / frame.width * 100, my / frame.height * 100)
    }

    SystemClock {
        id: clock

        precision: root.digital || !root.settings.showSeconds ? SystemClock.Minutes : SystemClock.Seconds
    }

    readonly property date shownDate: new Date(clock.date.getTime() + (SettingsData.s.general.clockOffset ?? 0) * 60000)

    Component {
        id: dotsFace

        DesktopClockDots {
            now: root.shownDate
            dialSize: root.dialSize
            showSeconds: root.settings.showSeconds
        }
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

        Column {
            id: sample

            spacing: root.digital ? 1 : 3
            opacity: root.enabledOnMonitor ? 1 : 0.25
            x: Math.max(0, Math.min(Math.max(0, frame.width - width),
                Math.round(frame.width * root.position.x / 100 - width / 2)))
            y: Math.max(0, Math.min(Math.max(0, frame.height - height),
                Math.round(frame.height * root.position.y / 100 - height / 2)))

            DesktopClockDigital {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.digital
                now: root.shownDate
                fontSize: Math.round(90 * root.settings.scale / 100 * root.previewFactor)
            }

            Loader {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !root.digital
                active: !root.digital
                width: root.dialSize
                height: root.dialSize
                sourceComponent: dotsFace
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.settings.showDate
                text: Qt.formatDate(root.shownDate, "dddd, MMMM d")
                color: "#ffffff"
                style: Text.Raised
                styleColor: "#99000000"
                font.pixelSize: Math.max(7, Math.round(18 * root.settings.scale / 100 * root.previewFactor))
                font.letterSpacing: 0.5
            }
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
