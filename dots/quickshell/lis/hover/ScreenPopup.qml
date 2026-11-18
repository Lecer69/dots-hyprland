import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.settings.data
import qs.common

PanelWindow {
    id: root

    property string icon: ""
    property string label: ""
    property bool showing: false
    // From the bar's edge
    property int offset: 15

    readonly property string barPosition: SettingsData.s.bar.position

    anchors.top: barPosition === "top"
    anchors.bottom: barPosition === "bottom"
    anchors.left: barPosition === "left"
    anchors.right: barPosition === "right"

    WlrLayershell.margins.top: barPosition === "top" ? root.offset : 0
    WlrLayershell.margins.bottom: barPosition === "bottom" ? root.offset : 0
    WlrLayershell.margins.left: barPosition === "left" ? root.offset : 0
    WlrLayershell.margins.right: barPosition === "right" ? root.offset : 0

    implicitWidth: pill.width + 15
    implicitHeight: 40
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    visible: showing

    Rectangle {
        id: pill

        anchors.centerIn: parent
        width: Math.max(95, label.implicitWidth + 58)
        height: 32
        radius: 16
        color: Theme.panel
        border.color: Theme.border
        border.width: 1
        opacity: root.showing ? 1.0 : 0.0

        Behavior on opacity { NumberAnimation { duration: 150 } }

        Icon {
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: root.icon
            fillMode: Image.PreserveAspectFit

            smooth: true
            sourceSize: Qt.size(16, 16)
            antialiasing: true
        }

        Text {
            id: label

            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            font.pixelSize: 13
            font.weight: Font.Medium
            color: Theme.text
        }
    }
}