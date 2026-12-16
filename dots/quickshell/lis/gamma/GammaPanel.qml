import QtQuick
import QtQuick.Layouts
import qs.common

Rectangle {
    id: root

    signal closeRequested()

    radius: 12
    color: Theme.panelSurface
    clip: true
    border.color: Theme.border
    border.width: 1

    PanelBackdrop {}

    readonly property int presetColumns: 2
    readonly property int presetCellHeight: 56
    readonly property int presetCellSpacing: 8
    readonly property int presetRows: Math.max(2, Math.min(Math.ceil(GammaService.presets.length / presetColumns), 6))
    readonly property int presetListHeight: presetRows * (presetCellHeight + presetCellSpacing) - presetCellSpacing

    implicitWidth: 460
    implicitHeight: header.height + content.implicitHeight + content.anchors.topMargin + content.anchors.bottomMargin

    // Removing a preset rebuilds every cell, so focus returns once they're back
    function removePreset(index: int, id: real): void {
        GammaService.removePreset(id)
        Qt.callLater(() => presetRepeater.itemAt(Math.min(index, presetRepeater.count - 1))?.forceActiveFocus())
    }

    Item {
        id: header

        width: parent.width
        height: 56

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 24
            anchors.verticalCenter: parent.verticalCenter
            text: "Display"
            font.pixelSize: 15
            font.weight: Font.DemiBold
            color: Theme.adapt("#ffffff")
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 24
            anchors.verticalCenter: parent.verticalCenter
            text: "✕"
            font.pixelSize: 12
            color: closeHover.containsMouse ? Theme.adapt("#dddddd") : Theme.adapt("#666666")

            MouseArea {
                id: closeHover

                anchors.fill: parent
                anchors.margins: -6
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeRequested()
            }
        }

    }

    ColumnLayout {
        id: content

        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        anchors.topMargin: 8
        spacing: 20

        GammaSlider {
            label: "Brightness"
            value: GammaService.brightness
            onMoved: function(v) {
                GammaService.brightness = v;
            }
            onReleased: function(v) {
                GammaService.brightness = v;
                GammaService.apply();
            }
        }

        GammaSlider {
            label: "Contrast"
            value: GammaService.contrast
            onMoved: function(v) {
                GammaService.contrast = v;
            }
            onReleased: function(v) {
                GammaService.contrast = v;
                GammaService.apply();
            }
        }

        GammaSlider {
            label: "Gamma"
            value: GammaService.gamma
            onMoved: function(v) {
                GammaService.gamma = v;
            }
            onReleased: function(v) {
                GammaService.gamma = v;
                GammaService.apply();
            }
        }

        GammaSlider {
            label: "Saturation"
            value: GammaService.saturation
            onMoved: function(v) {
                GammaService.saturation = v;
            }
            onReleased: function(v) {
                GammaService.saturation = v;
                GammaService.apply();
            }
        }

        GammaSlider {
            label: "Temperature"
            from: 1700
            to: 10000
            snap: 50
            keyStep: 100
            decimals: 0
            suffix: " K"
            value: GammaService.temperature
            onMoved: function(v) {
                GammaService.temperature = v;
            }
            onReleased: function(v) {
                GammaService.temperature = v;
                GammaService.apply();
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 8
            spacing: 10

            RowLayout {
                Layout.fillWidth: true

                Text {
                    Layout.fillWidth: true
                    text: "Presets"
                    color: Theme.textDim
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                Text {
                    text: GammaService.presets.length > 0 ? GammaService.presets.length : ""
                    color: Theme.textDim
                    font.pixelSize: 12
                }

            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: 8
                color: Theme.hover

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    TextInput {
                        id: input

                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        color: Theme.text
                        font.pixelSize: 13
                        clip: true
                        selectByMouse: true
                        activeFocusOnTab: true

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Save current as preset…"
                            color: Theme.textDim
                            font.pixelSize: 13
                            visible: input.text.length === 0
                        }

                        Keys.onReturnPressed: {
                            GammaService.addPreset(input.text);
                            input.text = "";
                        }
                        Keys.onEnterPressed: {
                            GammaService.addPreset(input.text);
                            input.text = "";
                        }
                    }

                    Text {
                        text: "+"
                        font.pixelSize: 16
                        color: addHover.containsMouse ? Theme.adapt("#ffffff") : Theme.adapt("#808080")

                        MouseArea {
                            id: addHover

                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                GammaService.addPreset(input.text);
                                input.text = "";
                            }
                        }
                    }

                }

            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: root.presetListHeight

                Flickable {
                    id: flick

                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: presetGrid.height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.VerticalFlick

                    Grid {
                        id: presetGrid

                        width: flick.width
                        columns: root.presetColumns
                        spacing: root.presetCellSpacing

                        Repeater {
                            id: presetRepeater

                            model: GammaService.presets

                            delegate: GammaPresetItem {
                                id: preset

                                required property var modelData
                                required property int index

                                function focusAt(i: int): void {
                                    presetRepeater.itemAt(i)?.forceActiveFocus()
                                }

                                width: (presetGrid.width - presetGrid.spacing * (presetGrid.columns - 1)) / presetGrid.columns
                                height: root.presetCellHeight
                                presetId: modelData.id
                                name: modelData.name
                                gamma: modelData.gamma
                                brightness: modelData.brightness
                                contrast: modelData.contrast
                                saturation: modelData.saturation
                                temperature: modelData.temperature ?? 6500
                                onApplyRequested: GammaService.applyPreset(presetId)
                                onRemoveRequested: GammaService.removePreset(presetId)

                                Keys.onLeftPressed: preset.focusAt(preset.index - 1)
                                Keys.onRightPressed: preset.focusAt(preset.index + 1)
                                Keys.onUpPressed: preset.focusAt(preset.index - presetGrid.columns)
                                Keys.onDownPressed: preset.focusAt(preset.index + presetGrid.columns)
                                Keys.onDeletePressed: root.removePreset(preset.index, presetId)
                            }
                        }

                    }

                }

                Text {
                    anchors.centerIn: parent
                    visible: GammaService.presets.length === 0
                    text: "No presets yet"
                    color: Theme.textDim
                    font.pixelSize: 13
                }

            }

        }

        Rectangle {
            Layout.alignment: Qt.AlignRight
            Layout.topMargin: -8
            Layout.preferredHeight: 28
            Layout.preferredWidth: resetLabel.implicitWidth + 24
            radius: 6
            color: resetHover.pressed ? Theme.fill("#333333") : resetHover.containsMouse || activeFocus ? Theme.fill("#2a2a2a") : Theme.border

            activeFocusOnTab: true
            Keys.onSpacePressed: GammaService.reset()
            Keys.onReturnPressed: GammaService.reset()
            Keys.onEnterPressed: GammaService.reset()

            Text {
                id: resetLabel

                anchors.centerIn: parent
                text: "Reset to defaults"
                color: Theme.text
                font.pixelSize: 12
                font.weight: Font.Medium
            }

            MouseArea {
                id: resetHover

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: GammaService.reset()
            }

        }

    }

}
