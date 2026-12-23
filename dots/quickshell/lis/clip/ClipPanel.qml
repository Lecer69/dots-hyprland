pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.tools

PanelFrame {
    id: root

    property bool shown: false
    readonly property Item initialFocus: ViceState.running ? saveButton : powerButton
    readonly property var durations: [30, 60, 120, 240]

    property bool _stopArmed: false
    property bool _held: false

    title: "Clipping"
    subtitle: ViceState.running ? (ViceState.ready ? "Recording" : "Starting…") : "Vice is not running"
    implicitHeight: headerHeight + 8 + content.implicitHeight + 24

    function _syncActive(): void {
        if (root.shown === root._held)
            return;
        root._held = root.shown;
        if (root.shown) {
            root._stopArmed = false;
            ViceState.retain();
            ViceState.message = "";
            ViceState.messageIsError = false;
            ViceState.check();
            ViceState.resolveOutput();
        } else {
            root._stopArmed = false;
            ViceState.release();
        }
    }

    Component.onCompleted: root._syncActive()
    Component.onDestruction: {
        if (root._held)
            ViceState.release();
    }
    onShownChanged: root._syncActive()

    Connections {
        target: ViceState

        function onClipTriggered(): void {
            root.closeRequested();
        }

        function onRunningChanged(): void {
            if (root.shown && !ViceState.running)
                powerButton.forceActiveFocus();
        }
    }

    Timer {
        id: stopTimer
        interval: 3000
        onTriggered: root._stopArmed = false
    }

    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.topMargin: 8
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        anchors.bottomMargin: 24
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                width: 8
                height: 8
                radius: 4
                color: !ViceState.running ? Theme.adapt("#6b6b6b") : ViceState.ready ? Theme.adapt("#5bd75b") : Theme.adapt("#e5c07b")
            }

            Text {
                Layout.fillWidth: true
                text: !ViceState.running ? "Stopped" : ViceState.ready ? "Recording" : "Starting"
                color: Theme.text
                font.pixelSize: 13
            }

            PanelButton {
                id: powerButton
                text: ViceState.running ? (root._stopArmed ? "Confirm stop" : "Stop") : (ViceState.starting ? "Starting…" : "Start")
                enabled: !ViceState.starting
                onClicked: {
                    if (!ViceState.running) {
                        ViceState.start();
                        return;
                    }
                    if (root._stopArmed) {
                        root._stopArmed = false;
                        stopTimer.stop();
                        ViceState.stop();
                    } else {
                        root._stopArmed = true;
                        stopTimer.restart();
                    }
                }
            }
        }

        PanelButton {
            id: saveButton
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            text: "Save clip"
            enabled: ViceState.running && !ViceState.clipping
            onClicked: ViceState.clip()
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 4
            columnSpacing: 8
            rowSpacing: 8

            Repeater {
                model: root.durations

                delegate: PanelButton {
                    required property int modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    text: modelData + " s"
                    enabled: ViceState.running && !ViceState.clipping
                    onClicked: ViceState.clip(modelData)
                }
            }
        }

        Text {
            visible: ViceState.message !== ""
            Layout.fillWidth: true
            text: ViceState.message
            color: ViceState.messageIsError ? Theme.adapt("#e06c75") : Theme.textDim
            font.pixelSize: 12
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Layout.topMargin: 4

            PanelButton {
                Layout.fillWidth: true
                text: "Clips folder"
                enabled: ViceState.output !== ""
                onClicked: {
                    ViceState.openFolder();
                    root.closeRequested();
                }
            }

            PanelButton {
                Layout.fillWidth: true
                text: "Vice UI"
                enabled: ViceState.running
                onClicked: {
                    ViceState.openUi();
                    root.closeRequested();
                }
            }
        }
    }
}
