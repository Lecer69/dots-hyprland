import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.settings.data
import qs.tools

// The dock over this screen's wallpaper, scaled down and inert; shows the bar pill surface and icon size
ClippingRectangle {
    id: root

    readonly property var screen: QsWindow.window?.screen ?? null
    readonly property string wallpaper: screenLock.wallpaperFor(root.screen?.name ?? "")
    readonly property int iconSize: SettingsData.s.dock.iconSize ?? 28
    readonly property int buttonSize: Math.max(34, Math.min(48, root.iconSize + 14))
    readonly property var apps: ["kitty", "zen", "code-oss", "dolphin"]

    radius: 8
    color: Theme.fill("#131313")
    border.width: 1
    border.color: Theme.border

    Image {
        anchors.fill: parent
        source: root.wallpaper === "" ? "" : "file://" + root.wallpaper.split("/").map(encodeURIComponent).join("/")
        sourceSize.width: 1024
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    // The real dock is blurred by the compositor; show the same blurred wallpaper under its surface
    ClippingRectangle {
        anchors.fill: surface
        radius: surface.radius
        visible: SettingsData.s.bar.pillBlur

        Item {
            x: -surface.x
            y: -surface.y
            width: root.width
            height: root.height

            Image {
                id: blurSource

                anchors.fill: parent
                source: root.wallpaper === "" ? "" : "file://" + root.wallpaper.split("/").map(encodeURIComponent).join("/")
                sourceSize.width: 1024
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
                layer.enabled: true
            }

            FastBlur {
                anchors.fill: parent
                source: blurSource
                radius: 24
                cached: true
            }
        }
    }

    Rectangle {
        id: surface

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        width: row.implicitWidth + 16
        height: root.iconSize + 24
        radius: 14
        color: Theme.light ? SettingsData.s.bar.pillColorLight : SettingsData.s.bar.pillColor

        Row {
            id: row

            anchors.centerIn: parent
            spacing: 5

            Repeater {
                model: root.apps

                Item {
                    id: appItem

                    required property string modelData
                    required property int index

                    width: root.buttonSize
                    height: root.buttonSize

                    Image {
                        anchors.centerIn: parent
                        width: root.iconSize
                        height: root.iconSize
                        source: Quickshell.iconPath(AppSearch.guessIcon(appItem.modelData), "image-missing")
                        sourceSize: Qt.size(root.iconSize, root.iconSize)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        spacing: 2

                        Repeater {
                            model: appItem.index < 2 ? 1 : 0

                            Rectangle {
                                width: 4
                                height: 4
                                radius: 2
                                color: appItem.index === 0 ? Theme.adapt("#ffffff") : Theme.textDim
                            }
                        }
                    }
                }
            }

            Item {
                visible: SettingsData.s.dock.showOverviewButton ?? true
                width: 1
                height: root.buttonSize - 10

                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: root.buttonSize - 20
                    color: Theme.border
                }
            }

            Rectangle {
                visible: SettingsData.s.dock.showOverviewButton ?? true
                width: root.buttonSize
                height: root.buttonSize
                radius: 10
                color: "transparent"

                Icon {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    source: "../../icons/windows.svg"
                    sourceSize: Qt.size(20, 20)
                    fillMode: Image.PreserveAspectFit
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            border.width: SettingsData.s.bar.pillBorderWidth
            border.color: Theme.light ? SettingsData.s.bar.pillBorderColorLight : SettingsData.s.bar.pillBorderColor
            visible: border.width > 0
        }
    }
}
