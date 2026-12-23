import QtQuick
import QtQuick.Shapes

// Rounded parallelogram, smooth at any size
Shape {
    id: shape

    property real skew: 0
    property real corner: 8
    property color fill: "transparent"
    property color outline: "transparent"
    property real outlineWidth: 1

    readonly property real inset: shape.outline.a > 0 ? shape.outlineWidth / 2 : 0
    readonly property real _width: Math.max(1, shape.width - shape.inset * 2)
    readonly property real _height: Math.max(1, shape.height - shape.inset * 2)
    readonly property real _skew: Math.max(0, Math.min(shape.skew, shape._width - 1))
    readonly property real _corner: Math.max(0, Math.min(shape.corner, (shape._width - shape._skew) / 2 - 0.5, shape._height / 2 - 0.5))
    readonly property real edgeLength: Math.max(1, Math.sqrt(shape._skew * shape._skew + shape._height * shape._height))
    readonly property real slant: shape._skew / shape.edgeLength
    readonly property real rise: shape._height / shape.edgeLength

    preferredRendererType: Shape.CurveRenderer
    asynchronous: false

    ShapePath {
        fillColor: shape.fill
        strokeColor: shape.outline
        strokeWidth: shape.outlineWidth
        joinStyle: ShapePath.RoundJoin
        capStyle: ShapePath.RoundCap

        startX: shape.inset + shape._skew + shape._corner
        startY: shape.inset
        PathLine { x: shape.inset + shape._width - shape._corner; y: shape.inset }
        PathQuad {
            controlX: shape.inset + shape._width
            controlY: shape.inset
            x: shape.inset + shape._width - shape.slant * shape._corner
            y: shape.inset + shape.rise * shape._corner
        }
        PathLine {
            x: shape.inset + shape._width - shape._skew + shape.slant * shape._corner
            y: shape.inset + shape._height - shape.rise * shape._corner
        }
        PathQuad {
            controlX: shape.inset + shape._width - shape._skew
            controlY: shape.inset + shape._height
            x: shape.inset + shape._width - shape._skew - shape._corner
            y: shape.inset + shape._height
        }
        PathLine { x: shape.inset + shape._corner; y: shape.inset + shape._height }
        PathQuad {
            controlX: shape.inset
            controlY: shape.inset + shape._height
            x: shape.inset + shape.slant * shape._corner
            y: shape.inset + shape._height - shape.rise * shape._corner
        }
        PathLine {
            x: shape.inset + shape._skew - shape.slant * shape._corner
            y: shape.inset + shape.rise * shape._corner
        }
        PathQuad {
            controlX: shape.inset + shape._skew
            controlY: shape.inset
            x: shape.inset + shape._skew + shape._corner
            y: shape.inset
        }
    }
}
