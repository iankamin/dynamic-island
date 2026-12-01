import QtQuick
import QtQuick.Shapes

// A strip along the island's top edge, cut to the same corners. It's as wide as the edge, so with
// ears it starts that far outside the island.
Shape {
    id: strip

    property color color
    property real ear: 0
    property real topRadius: 0
    readonly property real corner: ear + topRadius
    // How far down the corner's arc the strip goes, and how far along that is.
    readonly property real depth: Math.min(height, corner)
    readonly property real along: Math.sqrt(corner * corner - (corner - depth) * (corner - depth))
    readonly property real side: topRadius > 0 ? topRadius - along : along
    readonly property int turn: topRadius > 0 ? PathArc.Clockwise : PathArc.Counterclockwise

    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        fillColor: strip.color
        strokeWidth: -1
        startX: strip.topRadius; startY: 0
        PathLine { x: strip.width - strip.topRadius; y: 0 }
        PathArc { x: strip.width - strip.side; y: strip.depth; radiusX: strip.corner; radiusY: strip.corner; direction: strip.turn }
        PathLine { x: strip.width - strip.side; y: strip.height }
        PathLine { x: strip.side; y: strip.height }
        PathLine { x: strip.side; y: strip.depth }
        PathArc { x: strip.topRadius; y: 0; radiusX: strip.corner; radiusY: strip.corner; direction: strip.turn }
    }
}
