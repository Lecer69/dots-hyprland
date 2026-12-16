import Quickshell.Hyprland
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
    property bool fullscreen: Hyprland.monitorFor(screen)?.activeWorkspace?.hasFullscreen ?? false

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
    WlrLayershell.namespace: "quickshell:popup"
    visible: showing && !fullscreen

    Rectangle {
        id: pill

        anchors.centerIn: parent
        width: Math.max(95, label.implicitWidth + 58)
        height: 28
        radius: 14
        color: Theme.light ? SettingsData.s.bar.pillColorLight : SettingsData.s.bar.pillColor
        opacity: root.showing ? 1.0 : 0.0

        Behavior on opacity { NumberAnimation { duration: 150 } }

        // Over the fill, not as the border, so a see-through border doesn't show the desktop
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            border.width: SettingsData.s.bar.pillBorderWidth
            border.color: Theme.light ? SettingsData.s.bar.pillBorderColorLight : SettingsData.s.bar.pillBorderColor
            visible: border.width > 0
        }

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