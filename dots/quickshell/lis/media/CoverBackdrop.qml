import QtQuick
import QtQuick.Effects
import Quickshell.Widgets

// The cover-coloured backdrop: the blurred art, the aurora flow and the dark grade
ClippingRectangle {
    id: root

    property string artUrl: ""
    property bool active: false
    property bool playing: false
    property real energy: 0
    // The shader's three colours, dark to light
    property color deep: "#0c0c0c"
    property color mid: "#1a1a1a"
    property color light: "#333333"

    color: "transparent"

    Item {
        anchors.fill: parent
        opacity: root.active ? 1 : 0
        visible: opacity > 0.001

        Behavior on opacity { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            color: "#0c0c0c"
        }

        Image {
            id: art

            anchors.fill: parent
            anchors.margins: -48
            source: root.artUrl
            sourceSize: Qt.size(160, 160)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
            layer.enabled: true
        }

        MultiEffect {
            anchors.fill: art
            source: art
            blurEnabled: true
            blur: 1
            blurMax: 64
            saturation: 0.2
            brightness: -0.38
            opacity: art.status === Image.Ready ? 0.9 : 0

            Behavior on opacity { NumberAnimation { duration: 500 } }
        }

        // Slower while paused
        ShaderEffect {
            id: flow

            anchors.fill: parent
            opacity: root.playing ? 0.95 : 0.55
            fragmentShader: "shaders/aurora.frag.qsb"

            property real time: 0
            property real energy: root.energy
            property point resolution: Qt.point(width, height)
            property color color1: root.deep
            property color color2: root.mid
            property color color3: root.light

            Behavior on opacity { NumberAnimation { duration: 600 } }

            FrameAnimation {
                running: root.active
                onTriggered: flow.time += frameTime * (root.playing ? 1 : 0.3)
            }
        }

        // Darker at the bottom, so the controls read on any cover
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#260c0c0c" }
                GradientStop { position: 0.5; color: "#400c0c0c" }
                GradientStop { position: 1.0; color: "#e60c0c0c" }
            }
        }
    }
}
