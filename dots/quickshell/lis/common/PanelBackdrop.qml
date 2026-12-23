import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Widgets

// The panel wallpaper, dimmed toward the panel color; first child of a panel's surface
ClippingRectangle {
    id: root

    property bool active: true

    readonly property var screen: QsWindow.window?.screen ?? null
    readonly property string path: PanelWallpaper.image !== "" ? PanelWallpaper.image
        : screenLock.wallpaperFor(root.screen?.name ?? "")

    anchors.fill: parent
    anchors.margins: parent.border?.width ?? 0
    radius: Math.max(0, (parent.radius ?? 0) - anchors.margins)
    color: "transparent"
    visible: root.active && PanelWallpaper.enabled && image.status === Image.Ready

    Image {
        id: image

        anchors.fill: parent
        source: root.active && PanelWallpaper.enabled && root.screen ? PanelWallpaper.url(root.path) : ""
        sourceSize: PanelWallpaper.sizeFor(root.screen)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        visible: !PanelWallpaper.blur
    }

    FastBlur {
        anchors.fill: parent
        source: image
        radius: PanelWallpaper.blur ? PanelWallpaper.blurRadius : 0
        cached: true
        visible: PanelWallpaper.blur
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.panel
        opacity: PanelWallpaper.dim
    }
}
