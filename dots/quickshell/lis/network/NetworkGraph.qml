import QtQuick
import QtQuick.Shapes
import Quickshell.Widgets
import qs.common
import qs.tools

// Download as a filled line and upload as a dim one, newest on the right, scaled to the minute's peak
ClippingRectangle {
    id: root

    // Off while the panel is closed
    property bool active: false
    property real hoverX: -1

    readonly property var down: root.active ? NetworkUsage.down : []
    readonly property var up: root.active ? NetworkUsage.up : []
    readonly property real peak: Math.max(1024, ...root.down, ...root.up)
    readonly property int hoverIndex: {
        const count = root.down.length
        if (root.hoverX < 0 || count === 0)
            return -1
        const step = root.width / (NetworkUsage.samples - 1)
        const index = count - 1 - Math.round((root.width - root.hoverX) / step)
        return index >= 0 && index < count ? index : -1
    }

    function sampleX(index: int): real {
        const step = root.width / (NetworkUsage.samples - 1)
        return root.width - (root.down.length - 1 - index) * step
    }

    function sampleY(value: real): real {
        return root.height - 1 - value / root.peak * (root.height - 14)
    }

    function line(values: var): var {
        const step = root.width / (NetworkUsage.samples - 1)
        const end = values.length - 1
        return values.map((value, i) => Qt.point(root.width - (end - i) * step, root.sampleY(value)))
    }

    readonly property var downLine: root.line(root.down)
    readonly property var upLine: root.line(root.up)

    radius: 8
    color: Theme.fill("#131313")

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: "transparent"
            fillColor: Theme.adapt("#1fffffff")

            PathPolyline {
                path: root.downLine.length < 2 ? [] : root.downLine.concat([
                    Qt.point(root.width, root.height),
                    Qt.point(root.downLine[0].x, root.height)
                ])
            }
        }

        ShapePath {
            strokeColor: Theme.text
            strokeWidth: 1.2
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin

            PathPolyline {
                path: root.downLine
            }
        }

        ShapePath {
            strokeColor: Theme.textDim
            strokeWidth: 1.2
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin

            PathPolyline {
                path: root.upLine
            }
        }
    }

    Text {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: 6
        text: Format.rate(root.peak)
        color: Theme.textDim
        font.pixelSize: 10
    }

    Rectangle {
        visible: root.hoverIndex >= 0
        x: root.hoverIndex >= 0 ? root.sampleX(root.hoverIndex) : 0
        width: 1
        height: parent.height
        color: Theme.border
    }

    Rectangle {
        visible: root.hoverIndex >= 0
        width: 6
        height: 6
        radius: 3
        color: Theme.text
        x: root.hoverIndex >= 0 ? root.sampleX(root.hoverIndex) - width / 2 : 0
        y: root.hoverIndex >= 0 ? root.sampleY(root.down[root.hoverIndex] ?? 0) - height / 2 : 0
    }

    Rectangle {
        visible: root.hoverIndex >= 0
        width: 6
        height: 6
        radius: 3
        color: Theme.textDim
        x: root.hoverIndex >= 0 ? root.sampleX(root.hoverIndex) - width / 2 : 0
        y: root.hoverIndex >= 0 ? root.sampleY(root.up[root.hoverIndex] ?? 0) - height / 2 : 0
    }

    Text {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 6
        visible: root.hoverIndex >= 0
        text: root.hoverIndex >= 0
            ? (root.down.length - 1 - root.hoverIndex) + "s ago   ↓ " + Format.rate(root.down[root.hoverIndex] ?? 0)
                + "   ↑ " + Format.rate(root.up[root.hoverIndex] ?? 0)
            : ""
        color: Theme.text
        font.pixelSize: 10
    }

    HoverHandler {
        onPointChanged: root.hoverX = point.position.x
        onHoveredChanged: if (!hovered) root.hoverX = -1
    }
}
