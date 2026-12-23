pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Shapes
import qs.settings.data
import qs.bar
import qs.tools
import qs.notification

Item {
    id: root

    required property var context
    property bool enableBlur: false
    property real blurSize: 32
    property int blurPasses: 2
    property real brightness: 0.8172
    property string wallpaperPath: ""
    property var blurCache: null
    property bool showPassword: false

    // Cache entry for this wallpaper and blur ("" when blur is off)
    readonly property string _blurName: (blurCache !== null && enableBlur && wallpaperPath.length > 0)
        ? blurCache.nameFor(wallpaperPath, blurSize, blurPasses) : ""

    // Usually primed before the lock starts; "" until it exists
    readonly property string blurredSource: _blurName.length > 0 ? (blurCache.urls[_blurName] ?? "") : ""
    readonly property date shownDate: new Date(clock.date.getTime() + (SettingsData.s.general.clockOffset ?? 0) * 60000)
    readonly property string plainSource: wallpaperPath.length > 0 ? "file://" + wallpaperPath.split("/").map(encodeURIComponent).join("/") : ""

    // Coalesced: settings can change several at once
    on_BlurNameChanged: Qt.callLater(root._requestBlur)

    function _requestBlur() {
        if (_blurName.length === 0) return
        blurCache.prime(wallpaperPath, blurSize, blurPasses)
        blurCache.ensureCached(wallpaperPath, blurSize, blurPasses)
    }

    readonly property color text: "#cdd6f4"
    readonly property color subtext0: '#b8c0e1'
    readonly property color overlay0: '#8b90ac'
    readonly property color red: '#ea7496'
    readonly property color yellow: '#f9da98'

    // Fades only when the blur arrives after the surface
    property bool _fadeEnabled: false

    Component.onCompleted: {
        root._requestBlur()
        Qt.callLater(() => root._fadeEnabled = true)
    }

    Item {
        id: background
        anchors.fill: parent
        opacity: wallpaperImage.status === Image.Ready ? 1 : 0
        Behavior on opacity {
            enabled: root._fadeEnabled
            NumberAnimation {
                duration: 250; easing.type: Easing.OutCubic
            }
        }

        Image {
            id: wallpaperImage
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: !root.enableBlur
            cache: true
            sourceSize.width: root.enableBlur ? 0 : root.width
            source: root.enableBlur ? root.blurredSource : root.plainSource
        }

        // Same as BrightnessContrast with contrast 0, without another shader pass
        Rectangle {
            anchors.fill: parent
            color: root.brightness < 1 ? "black" : "white"
            opacity: Math.min(1, Math.abs(root.brightness - 1))
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#1e1e2e"
        opacity: (1 - background.opacity) * 0.6
    }

    Column {
        id: clockCol
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.top
            topMargin: 64
        }
        spacing: 6

        Item {
            id: timeWrap
            anchors.horizontalCenter: parent.horizontalCenter
            width: timeText.implicitWidth
            height: timeText.implicitHeight

            Text {
                id: timeText
                color: root.text
                font {
                    pixelSize: 108
                    weight: Font.Light
                    letterSpacing: -2
                }
                opacity: 0.92
                text: Qt.formatTime(root.shownDate, "hh:mm")
            }
        }

        Item {
            id: dateWrap
            anchors.horizontalCenter: parent.horizontalCenter
            width: dateText.implicitWidth
            height: dateText.implicitHeight

            Text {
                id: dateText
                color: root.subtext0
                font {
                    pixelSize: 20
                    weight: Font.Normal
                    letterSpacing: 1.5
                }
                opacity: 0.75

                readonly property var days: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
                readonly property var months: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

                text: (days[root.shownDate.getDay()] + ", " + months[root.shownDate.getMonth()] + " " + root.shownDate.getDate()).toUpperCase()
            }
        }

        Text {
            readonly property int count: NotificationHistory.countSince(root.context.lockedAt)

            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 6
            visible: count > 0
            text: count === 1 ? "1 notification" : count + " notifications"
            color: root.subtext0
            opacity: 0.75
            font.pixelSize: 14
        }

        SystemClock {
            id: clock
            precision: SystemClock.Minutes
        }
    }

    Text {
        id: errorText
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: bottomCol.bottom
            topMargin: 10
        }
        text: "✗ Wrong password"
        color: root.red
        font {
            pixelSize: 12
        }
        opacity: 0
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation {
                duration: 180
            }
        }

        function show() {
            opacity = 1;
            hideTimer.restart()
        }

        Timer {
            id: hideTimer; interval: 2400; onTriggered: errorText.opacity = 0
        }
    }

    Text {
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: bottomCol.bottom
            topMargin: 10
        }
        visible: root.context.phoneUnlock === true && errorText.opacity === 0
        text: "Or unlock from your phone"
        color: root.overlay0
        font {
            pixelSize: 12
        }
    }

    Row {
        id: capsRow
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: bottomCol.top
            bottomMargin: 8
        }
        spacing: 5
        opacity: root.context.capsLockOn ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation {
                duration: 150
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "\uf023"
            font {
                pixelSize: 11
            }
            color: root.yellow
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Caps Lock is on"
            color: root.yellow
            font {
                pixelSize: 11
            }
        }
    }

    Column {
        id: bottomCol
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: 48
        }
        spacing: 10

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12

            Row {
                spacing: 6
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\uf007"
                    font {
                        pixelSize: 13
                    }
                    color: root.subtext0
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.context.userName
                    color: root.subtext0
                    font {
                        pixelSize: 13
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: KeyboardLayout.multiple
                text: "·"
                color: root.overlay0
                font {
                    pixelSize: 13
                }
            }

            Row {
                visible: KeyboardLayout.multiple
                spacing: 6
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\uf11c"
                    font {
                        pixelSize: 13
                    }
                    color: root.subtext0
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: KeyboardLayout.keymap
                    color: root.subtext0
                    font {
                        pixelSize: 13
                    }
                }
            }
        }

        Item {
            id: inputRow
            anchors.horizontalCenter: parent.horizontalCenter
            width: 280
            height: 40

            Rectangle {
                anchors.fill: parent
                radius: 40
                color: '#e30f0f0f'

                Text {
                    anchors {
                        left: parent.left
                        leftMargin: 14
                        right: passwordToggle.left
                        rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    text: root.context.password.length === 0 ? "Password..."
                        : root.showPassword ? root.context.password
                        : "●".repeat(root.context.password.length)
                    color: root.context.password.length > 0 ? root.text : root.overlay0
                    font {
                        pixelSize: root.context.password.length > 0 && !root.showPassword ? 11 : 14
                        letterSpacing: root.context.password.length > 0 && !root.showPassword ? 4 : 1
                    }
                    clip: true
                }

                Text {
                    id: passwordToggle
                    anchors {
                        right: parent.right
                        rightMargin: 14
                        verticalCenter: parent.verticalCenter
                    }
                    visible: root.context.password.length > 0
                    text: root.showPassword ? "\uf070" : "\uf06e"
                    color: toggleMouse.containsMouse ? root.text : root.overlay0
                    font.pixelSize: 14

                    MouseArea {
                        id: toggleMouse
                        anchors.fill: parent
                        anchors.margins: -8
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.showPassword = !root.showPassword
                    }
                }
            }

            Connections {
                target: root.context

                function onAuthFailed() {
                    root.showPassword = false
                    errorText.show()
                }

                function onPasswordChanged() {
                    if (root.context.password.length === 0)
                        root.showPassword = false
                }
            }
        }
    }

    Item {
        id: keyItem
        anchors.fill: parent
        focus: true

        Keys.onPressed: (event) => root.context.handleKey(event)
    }

    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: keyItem.forceActiveFocus()
    }

    Row {
        id: battRow
        anchors {
            left: parent.left
            bottom: parent.bottom
            leftMargin: 42
            bottomMargin: 42
        }
        spacing: 8
        visible: BatteryData.available
        opacity: 0.9

        readonly property int sz: 24

        function arcColor() {
            if (BatteryData.percent == -100) return '#4a4a4a'
            if (BatteryData.charging) return "#a6e3a1"
            if (BatteryData.percent <= 10) return "#f38ba8"
            if (BatteryData.percent <= 30) return "#fab387"
            return "#89b4fa"
        }

        Item {
            id: battRing
            width: battRow.sz
            height: battRow.sz
            anchors.verticalCenter: parent.verticalCenter

            property real animatedSweep: BatteryData.percent * 3.6
            Behavior on animatedSweep {
                NumberAnimation { duration: 500; easing.type: Easing.InOutQuad }
            }

            Shape {
                anchors.fill: parent
                layer.enabled: true
                layer.samples: 8
                layer.smooth: true
                layer.textureSize: Qt.size(battRow.sz * 2, battRow.sz * 2)
                vendorExtensionsEnabled: true

                ShapePath {
                    strokeColor: Qt.rgba(1, 1, 1, 0.16)
                    strokeWidth: 3
                    fillColor: "transparent"
                    capStyle: ShapePath.FlatCap
                    PathAngleArc {
                        centerX: battRow.sz * 0.5
                        centerY: battRow.sz * 0.5
                        radiusX: battRow.sz * 0.5 - 2
                        radiusY: battRow.sz * 0.5 - 2
                        startAngle: -90
                        sweepAngle: 360
                    }
                }

                ShapePath {
                    strokeColor: battRow.arcColor()
                    strokeWidth: 3
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: battRow.sz * 0.5
                        centerY: battRow.sz * 0.5
                        radiusX: battRow.sz * 0.5 - 2
                        radiusY: battRow.sz * 0.5 - 2
                        startAngle: -90
                        sweepAngle: battRing.animatedSweep
                    }
                }
            }

            Rectangle {
                visible: BatteryData.charging
                width: 7
                height: 7
                radius: 3.5
                color: battRow.arcColor()
                antialiasing: true
                anchors.centerIn: parent
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: BatteryData.percent + "%"
            color: root.subtext0
            font {
                pixelSize: 13
            }
        }
    }

    Row {
        id: powerRow
        anchors {
            right: parent.right
            bottom: parent.bottom
            rightMargin: 42
            bottomMargin: 42
        }
        spacing: 18

        component PowerButton: Rectangle {
            id: btn
            required property string iconSource
            required property string label
            required property string command
            property bool armed: false

            width: 44
            height: 44
            radius: 22
            color: mouseArea.containsMouse ? "#0A0A0A" : "#0F0F0F"
            border.width: armed ? 1 : 0
            border.color: SettingsData.s.general.accentColor

            Behavior on color {
                ColorAnimation {
                    duration: 120
                }
            }

            Image {
                anchors.centerIn: parent
                source: btn.iconSource
                sourceSize.width: 20
                sourceSize.height: 20
                opacity: 0.9
            }

            Rectangle {
                visible: mouseArea.containsMouse
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    bottom: parent.top
                    bottomMargin: 8
                }
                width: tipText.implicitWidth + 16
                height: tipText.implicitHeight + 8
                radius: 6
                color: "#121212"

                Text {
                    id: tipText
                    anchors.centerIn: parent
                    text: btn.armed ? "Click again to confirm" : btn.label
                    color: root.text
                    font.pixelSize: 11
                }
            }

            Timer {
                id: disarmTimer
                interval: 2500
                onTriggered: btn.armed = false
            }

            MouseArea {
                id: mouseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (btn.armed) {
                        powerProc.command = ["systemctl", btn.command]
                        powerProc.running = true
                        btn.armed = false
                        disarmTimer.stop()
                    } else {
                        btn.armed = true
                        disarmTimer.restart()
                    }
                }
            }
        }

        PowerButton {
            iconSource: "../icons/restart.svg"
            label: "Reboot"
            command: "reboot"
        }

        PowerButton {
            iconSource: "../icons/power.svg"
            label: "Shut down"
            command: "poweroff"
        }
    }

    Process {
        id: powerProc
        command: []
    }

    Timer {
        interval: 50
        running: true
        repeat: false
        onTriggered: keyItem.forceActiveFocus()
    }
}
