import QtQuick
import Quickshell
import qs.common
import qs.settings.data
import qs.tools

Item {
    id: root

    required property var app
    property int size: 42

    readonly property var toplevels: app.toplevels ?? []
    property var lastFocused: null

    width: size
    height: size

    function activateNext(): void {
        const list = root.toplevels
        if (list.length === 0) {
            DockState.launch(root.app.appId)
            return
        }

        var index = list.indexOf(root.lastFocused)
        if (index < 0)
            index = list.findIndex(toplevel => toplevel.activated)
        const next = list[(index + 1) % list.length]
        root.lastFocused = next
        next.activate()
    }

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: mouse.containsMouse ? Theme.hover : "transparent"
    }

    Image {
        anchors.centerIn: parent
        width: (SettingsData.s.dock.iconSize ?? 28)
        height: (SettingsData.s.dock.iconSize ?? 28)
        source: Quickshell.iconPath(AppSearch.guessIcon(root.app.appId), "image-missing")
        sourceSize: Qt.size((SettingsData.s.dock.iconSize ?? 28), (SettingsData.s.dock.iconSize ?? 28))
        fillMode: Image.PreserveAspectFit
        smooth: true
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        spacing: 2

        Repeater {
            model: Math.min(root.toplevels.length, 3)

            delegate: Rectangle {
                required property int index

                width: 4
                height: 4
                radius: 2
                color: root.toplevels[index]?.activated ? Theme.adapt("#ffffff") : Theme.textDim
            }
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: event => {
            if (event.button === Qt.LeftButton)
                root.activateNext()
            else if (event.button === Qt.MiddleButton)
                DockState.launch(root.app.appId)
            else if (event.button === Qt.RightButton)
                DockState.togglePin(root.app.appId)
        }
    }
}
