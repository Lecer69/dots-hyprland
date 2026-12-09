import QtQuick
import qs.tools
import qs.common

// The active layout, shown only with more than one; click or scroll to switch
Item {
    id: root

    implicitWidth: label.implicitWidth
    implicitHeight: 16

    Text {
        id: label

        anchors.centerIn: parent
        text: KeyboardLayout.short
        font.pixelSize: 12
        font.weight: Font.Medium
        color: Theme.adapt("#cdcdcd")
        opacity: area.containsMouse ? 0.75 : 1
    }

    MouseArea {
        id: area

        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (!KeyboardLayout.multiple)
                return;
            if (mouse.button === Qt.RightButton)
                KeyboardLayout.previous();
            else
                KeyboardLayout.next();
        }
        onWheel: wheel => {
            if (wheel.angleDelta.y === 0)
                return;

            wheel.accepted = true;
            // One switch per flick: a touchpad sends a stream of small deltas
            if (step.running)
                return;
            step.restart();
            if (wheel.angleDelta.y > 0)
                KeyboardLayout.previous();
            else
                KeyboardLayout.next();
        }
    }

    Timer {
        id: step

        interval: 140
    }
}
