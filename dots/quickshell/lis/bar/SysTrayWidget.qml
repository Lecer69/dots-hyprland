import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Services.SystemTray
import qs.settings.data
import qs.common

Item {
    id: root

    property var screen: null
    property bool vertical: false

    implicitWidth: root.vertical ? 22 : trayRow.implicitWidth
    implicitHeight: root.vertical ? trayRow.implicitHeight : 22

    property int count: repeater.count
    readonly property bool collapsible: SettingsData.s.bar.collapseTray ?? false
    property bool expanded: false
    // Held open while pointed at or while a menu is up
    readonly property bool inUse: trayHover.hovered || contextMenu.isOpen

    // Counts from zero each time it starts
    Timer {
        interval: 10000
        running: root.expanded && !root.inUse
        onTriggered: root.expanded = false
    }

    HoverHandler {
        id: trayHover
    }

    TrayTooltip { id: tooltip }

    SysTrayMenu {
        id: contextMenu
        screen: root.screen
    }

    Grid {
        id: trayRow
        anchors.centerIn: parent
        rows: root.vertical ? 0 : 1
        columns: root.vertical ? 1 : 0
        horizontalItemAlignment: root.vertical ? Qt.AlignHCenter : Qt.AlignLeft
        spacing: 8

        Item {
            visible: root.collapsible
            width: 20
            height: 20

            Grid {
                anchors.centerIn: parent
                rows: root.vertical ? 3 : 1
                columns: root.vertical ? 1 : 3
                spacing: 2
                // A quarter turn when open, so the dots point the other way
                rotation: root.expanded ? 90 : 0
                Behavior on rotation { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }

                Repeater {
                    model: 3

                    Rectangle {
                        required property int index

                        width: 3
                        height: 3
                        radius: 1.5
                        color: dotsMouse.containsMouse || root.expanded ? Theme.text : Theme.textDim
                        scale: dotsMouse.pressed ? 0.6 : 1
                        Behavior on color { ColorAnimation { duration: 80 } }
                        Behavior on scale { NumberAnimation { duration: 60 } }

                        transform: Translate { id: lift }

                        // The dots hop one after another on each click
                        SequentialAnimation {
                            id: hop

                            PauseAnimation { duration: index * 20 }
                            NumberAnimation { target: lift; property: "y"; to: -2; duration: 50; easing.type: Easing.OutQuad }
                            NumberAnimation { target: lift; property: "y"; to: 0; duration: 80; easing.type: Easing.OutBounce }
                        }

                        Connections {
                            target: root

                            function onExpandedChanged(): void {
                                hop.restart()
                            }
                        }
                    }
                }
            }

            MouseArea {
                id: dotsMouse

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: root.expanded = !root.expanded
            }
        }

        Repeater {
            id: repeater
            model: SystemTray.items

            Item {
                id: trayItem
                required property SystemTrayItem modelData
                required property int index

                readonly property bool open: !root.collapsible || root.expanded
                // Grows in from nothing, one after another
                property real reveal: open ? 1 : 0

                visible: reveal > 0.01
                width: root.vertical ? 20 : 20 * reveal
                height: root.vertical ? 20 * reveal : 20
                opacity: reveal
                scale: 0.6 + 0.4 * reveal

                Behavior on reveal {
                    enabled: root.collapsible
                    SequentialAnimation {
                        PauseAnimation { duration: trayItem.open ? trayItem.index * 12 : 0 }
                        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                    }
                }

                Rectangle {
                    id: hoverBg
                    anchors.fill: parent
                    radius: 5
                    color: Theme.adapt("#ffffff")
                    opacity: 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                Item {
                    id: iconContainer

                    property bool tintOff: !SettingsData.s.bar.trayIconTint

                    anchors.centerIn: parent
                    width: 16
                    height: 16

                    Image {
                        id: trayIcon
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: trayItem.modelData.icon ?? ""
                        sourceSize.width: width
                        sourceSize.height: height
                        smooth: true
                        visible: status === Image.Ready
                        layer.enabled: !iconContainer.tintOff
                        layer.smooth: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.appIconTint
                        }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 6
                        height: 6
                        radius: 3
                        color: Theme.adapt("#666666")
                        visible: trayIcon.status !== Image.Ready
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true

                    onEntered: {
                        hoverBg.opacity = 0.08
                        const text = trayItem.modelData.tooltipTitle
                            ?? trayItem.modelData.title ?? ""
                        if (text !== "") tooltip.showFor(trayItem, text)
                    }

                    onExited: {
                        hoverBg.opacity = 0
                        tooltip.hide()
                    }

                    onClicked: mouse => {
                        if (mouse.button === Qt.LeftButton) {
                            trayItem.modelData.activate()
                        }
                        if (mouse.button === Qt.RightButton) {
                            contextMenu.openFor(trayItem.modelData, trayItem)
                        }
                    }
                }
            }
        }
    }
}