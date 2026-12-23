import QtQuick
import Quickshell
import qs.common

// Slanted mini-slices for each monitor, in screen order
Item {
    id: root

    // [{ name, path, width, height, highlighted, missing }]
    property var items: []
    property real slabHeight: 40
    property real skewPercent: 25

    readonly property real slabSkew: root.slabHeight * Math.max(0, Math.min(0.45, root.skewPercent / 100))
    readonly property real slabPad: 2

    implicitWidth: row.implicitWidth
    implicitHeight: root.slabHeight + 20

    MouseArea {
        anchors.fill: parent
    }

    Row {
        id: row

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        spacing: 10 - root.slabSkew

        Repeater {
            model: ScriptModel {
                values: root.items
                objectProp: "name"
            }

            delegate: Item {
                id: slabItem

                required property var modelData

                readonly property real aspect: (modelData.width > 0 && modelData.height > 0)
                    ? modelData.width / modelData.height : 16 / 9
                readonly property real w: Math.max(20, Math.min(86, Math.round(root.slabHeight * aspect)))
                readonly property real skew: root.slabSkew
                readonly property real bboxWidth: slabItem.w + slabItem.skew
                readonly property bool lit: modelData.highlighted === true
                readonly property bool missing: modelData.missing === true

                width: bboxWidth
                height: root.slabHeight + 20

                Item {
                    id: slabContent

                    x: 0
                    y: 0
                    width: slabItem.bboxWidth
                    height: root.slabHeight

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.adapt("#151515")
                    }

                    Image {
                        anchors.fill: parent
                        source: slabItem.modelData.path && !slabItem.missing ? WallpaperService.previewUrl(slabItem.modelData.path) : ""
                        sourceSize: Qt.size(400, 400)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        visible: !slabItem.missing && status === Image.Ready
                        opacity: slabItem.lit ? 1 : 0.8
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: "#000000"
                        opacity: slabItem.lit ? 0.05 : 0.3
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: slabItem.missing
                        text: "!"
                        color: Theme.adapt("#e06c6c")
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                }

                ShaderEffectSource {
                    id: slabSource

                    sourceItem: slabContent
                    sourceRect: Qt.rect(0, 0, slabItem.bboxWidth, root.slabHeight)
                    hideSource: true
                    live: true
                    smooth: true
                }

                ShaderEffect {
                    x: -root.slabPad
                    y: -root.slabPad
                    width: slabItem.bboxWidth + root.slabPad * 2
                    height: root.slabHeight + root.slabPad * 2
                    fragmentShader: "shaders/slanted-card.frag.qsb"

                    property variant source: slabSource
                    property size effectSize: Qt.size(width, height)
                    property real pad: root.slabPad
                    property real bodyWidth: slabItem.w
                    property real cardHeight: root.slabHeight
                    property real skew: slabItem.skew
                    property real cornerRadius: 3
                    property real outlineWidth: slabItem.lit ? 2 : 1
                    property real outlineOpacity: slabItem.lit ? 1 : 0.55
                    property color outlineColor: slabItem.lit ? Theme.text : Theme.border
                    property real shadowStrength: 0
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: root.slabHeight + 3
                    width: slabName.implicitWidth + 8
                    height: 14
                    radius: 2
                    color: Theme.panel
                    opacity: 0.82
                    border.width: 1
                    border.color: Theme.border

                    Text {
                        id: slabName

                        anchors.centerIn: parent
                        text: slabItem.modelData.name
                        color: slabItem.lit ? Theme.text : Theme.textDim
                        font.pixelSize: 9
                        font.weight: slabItem.lit ? Font.Medium : Font.Normal
                    }
                }
            }
        }
    }
}
