import QtQuick
import Quickshell
import Quickshell.Wayland

// Draws each screen's wallpaper behind all windows, crossfading on change
Variants {
    id: root

    model: Quickshell.screens

    delegate: PanelWindow {
        id: win

        required property ShellScreen modelData
        readonly property string path: WallpaperService.wallpaperFor(modelData.name)
        readonly property string url: win.path === "" ? "" : WallpaperService.fileUrl(win.path)
        readonly property size targetSize: Qt.size(
            Math.max(1, Math.round(win.modelData.width * win.modelData.devicePixelRatio)),
            Math.max(1, Math.round(win.modelData.height * win.modelData.devicePixelRatio)))

        // The settled wallpaper and the one fading in over it
        property string shownUrl: ""
        property string incomingUrl: ""
        property bool _awaitingBase: false

        function applyUrl(url: string): void {
            win._awaitingBase = false;
            if (url === "") {
                win.shownUrl = "";
                win.incomingUrl = "";
                return;
            }
            if (url === win.shownUrl) {
                win.incomingUrl = "";
                return;
            }
            if (win.shownUrl === "") {
                win.shownUrl = url;
                win.incomingUrl = "";
                return;
            }
            win.incomingUrl = url;
            Qt.callLater(win.settleTransition);
        }

        function settleTransition(): void {
            if (win.incomingUrl === "" || incoming.status !== Image.Ready || incoming.opacity < 1)
                return;
            win.finishTransition();
        }

        function finishTransition(): void {
            if (win.incomingUrl === "" || incoming.opacity < 1)
                return;
            win.shownUrl = win.incomingUrl;
            if (base.status === Image.Ready)
                win.incomingUrl = "";
            else
                win._awaitingBase = true;
        }

        onUrlChanged: win.applyUrl(win.url)
        Component.onCompleted: win.applyUrl(win.url)

        screen: modelData
        visible: true
        color: "#000000"

        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "quickshell:wallpaper-bg"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        Image {
            id: base

            anchors.fill: parent
            source: win.shownUrl
            sourceSize: win.targetSize
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            visible: status === Image.Ready

            onStatusChanged: {
                if (status === Image.Ready && win._awaitingBase) {
                    win._awaitingBase = false;
                    win.incomingUrl = "";
                }
            }
        }

        Image {
            id: incoming

            anchors.fill: parent
            source: win.incomingUrl
            sourceSize: win.targetSize
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            visible: status === Image.Ready
            opacity: status === Image.Ready && win.incomingUrl !== "" ? 1 : 0

            onOpacityChanged: if (opacity >= 1) win.settleTransition()
            onStatusChanged: if (status === Image.Ready) win.settleTransition()

            Behavior on opacity {
                NumberAnimation {
                    duration: 450
                    easing.type: Easing.InOutQuad
                }
            }
        }
    }
}
