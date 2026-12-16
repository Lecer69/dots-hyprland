pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    property date now: new Date()
    property real dialSize: 240
    property bool showSeconds: true

    implicitWidth: dialSize
    implicitHeight: dialSize

    readonly property real center: dialSize / 2
    readonly property real seconds: showSeconds ? now.getSeconds() : 0
    readonly property real hourAngle: ((now.getHours() % 12) + now.getMinutes() / 60 + seconds / 3600) * 30
    readonly property real minuteAngle: (now.getMinutes() + seconds / 60) * 6
    readonly property real secondAngle: seconds * 6

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: "#3d000000"
        border.color: "#40ffffff"
        border.width: 1
    }

    Repeater {
        model: 12

        delegate: Rectangle {
            id: dot

            required property int index

            readonly property real angle: dot.index * Math.PI / 6
            readonly property real size: root.dialSize * 0.024

            width: size
            height: size
            radius: size / 2
            color: "#f2f2f2"
            x: root.center + Math.sin(angle) * root.dialSize * 0.42 - size / 2
            y: root.center - Math.cos(angle) * root.dialSize * 0.42 - size / 2
        }
    }

    Item {
        anchors.centerIn: parent
        width: 0
        height: 0
        rotation: root.hourAngle

        Rectangle {
            x: -width / 2
            y: -root.dialSize * 0.25
            width: root.dialSize * 0.016
            height: root.dialSize * 0.28
            radius: width / 2
            color: "#f2f2f2"
        }
    }

    Item {
        anchors.centerIn: parent
        width: 0
        height: 0
        rotation: root.minuteAngle

        Rectangle {
            x: -width / 2
            y: -root.dialSize * 0.34
            width: root.dialSize * 0.010
            height: root.dialSize * 0.38
            radius: width / 2
            color: "#c8c8c8"
        }
    }

    Item {
        anchors.centerIn: parent
        width: 0
        height: 0
        visible: root.showSeconds
        rotation: root.secondAngle

        Rectangle {
            x: -width / 2
            y: -root.dialSize * 0.40
            width: Math.max(1, root.dialSize * 0.006)
            height: root.dialSize * 0.50
            radius: width / 2
            color: "#b3f2f2f2"
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: root.dialSize * 0.055
        height: width
        radius: width / 2
        color: "#f2f2f2"

        Rectangle {
            anchors.centerIn: parent
            width: root.dialSize * 0.018
            height: width
            radius: width / 2
            color: "#cc101010"
        }
    }
}
