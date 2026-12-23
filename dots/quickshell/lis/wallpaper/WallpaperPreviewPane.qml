import QtQuick
import qs.common

// Full-screen wallpaper preview with a crossfade, used on the non-target monitors
Item {
    id: root

    property string path: ""

    readonly property string url: root.path === "" || WallpaperService.isMissing(root.path)
        ? "" : WallpaperService.previewUrl(root.path)
    readonly property real decodeDim: Math.max(1920, root.width, root.height)

    property string _urlA: ""
    property string _urlB: ""
    property int _front: -1
    property int _pending: -1

    onUrlChanged: root._loadUrl(root.url)
    Component.onCompleted: root._loadUrl(root.url)

    function _loadUrl(url: string): void {
        if (url === "") {
            root._urlA = "";
            root._urlB = "";
            root._front = -1;
            root._pending = -1;
            return;
        }
        if ((root._front === 0 && root._urlA === url) || (root._front === 1 && root._urlB === url)) {
            if (root._pending !== -1) {
                if (root._pending === 0)
                    root._urlA = "";
                else
                    root._urlB = "";
                root._pending = -1;
            }
            return;
        }
        const side = root._pending !== -1 ? root._pending : (root._front === 0 ? 1 : 0);
        root._pending = side;
        if (side === 0)
            root._urlA = url;
        else
            root._urlB = url;
        Qt.callLater(() => root._settle(side));
    }

    function _settle(side: int): void {
        if (root._pending !== side)
            return;
        const image = side === 0 ? imageA : imageB;
        if (image.status !== Image.Ready)
            return;
        root._front = side;
        root._pending = -1;
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    Image {
        id: imageA

        anchors.fill: parent
        source: root._urlA
        sourceSize: Qt.size(root.decodeDim, root.decodeDim)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        smooth: true
        visible: status === Image.Ready
        opacity: root._front === 0 && status === Image.Ready ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: 240
                easing.type: Easing.OutCubic
            }
        }

        onStatusChanged: root._settle(0)
    }

    Image {
        id: imageB

        anchors.fill: parent
        source: root._urlB
        sourceSize: Qt.size(root.decodeDim, root.decodeDim)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        smooth: true
        visible: status === Image.Ready
        opacity: root._front === 1 && status === Image.Ready ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: 240
                easing.type: Easing.OutCubic
            }
        }

        onStatusChanged: root._settle(1)
    }
}
