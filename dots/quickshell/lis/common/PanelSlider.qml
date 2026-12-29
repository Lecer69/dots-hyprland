import QtQuick

// Emits moved() and lets the owner write the value back
Item {
    id: root

    property real value: 0
    property real to: 1
    property bool wheelEnabled: true
    // Wheel travel not yet a step (120 = one notch)
    property int wheelAccum: 0

    readonly property real ratio: Math.max(0, Math.min(1, value / to))

    signal moved(real value)

    implicitHeight: 20

    function nudge(direction: int): void {
        root.moved(Math.max(0, Math.min(root.to, root.value + direction * 0.02 * root.to)))
    }

    activeFocusOnTab: true
    Keys.onLeftPressed: root.nudge(-1)
    Keys.onRightPressed: root.nudge(1)

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 3
        radius: 1.5
        color: Theme.fill("#2a2a2a")

        Rectangle {
            width: root.ratio * parent.width
            height: parent.height
            radius: parent.radius
            color: root.activeFocus ? Theme.adapt("#ffffff") : Theme.adapt("#bbbbbb")
        }
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: root.ratio * (root.width - width)
        width: root.activeFocus ? 14 : 12
        height: width
        radius: width / 2
        color: Theme.adapt("#ffffff")
    }

    MouseArea {
        anchors.fill: parent
        preventStealing: true
        cursorShape: Qt.PointingHandCursor

        function valueAt(mx: real): real {
            return Math.max(0, Math.min(1, mx / width)) * root.to
        }

        onPressed: mouse => root.moved(valueAt(mouse.x))
        onPositionChanged: mouse => {
            if (pressed) root.moved(valueAt(mouse.x))
        }
        onWheel: wheel => {
            if (!root.wheelEnabled) {
                wheel.accepted = false
                return
            }
            if (wheel.phase === Qt.ScrollEnd) {
                root.wheelAccum = 0
                return
            }
            root.wheelAccum += wheel.angleDelta.y
            const steps = Math.trunc(root.wheelAccum / 120)
            if (steps === 0) return
            root.wheelAccum -= steps * 120
            root.nudge(steps)
        }
    }
}
