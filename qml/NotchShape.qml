import QtQuick
import QtQuick.Shapes

// The island's outline for a card of its own: joined to the top edge with curves that go out past
// its sides (ear), or floating with round corners all around (topRadius). Only one is ever set.
Shape {
    id: outline

    property color fill
    property color edge: "transparent"
    property real radius: 22
    property real ear: 0
    property real topRadius: 0
    readonly property real corner: ear + topRadius
    readonly property int turn: topRadius > 0 ? PathArc.Clockwise : PathArc.Counterclockwise
    // A card growing from nothing is lower than its corners are round.
    readonly property real round: Math.max(0, Math.min(radius, height - corner, width / 2))

    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        fillColor: outline.fill
        strokeWidth: outline.edge.a > 0 ? 1 : -1
        strokeColor: outline.edge
        startX: outline.topRadius - outline.ear; startY: 0
        PathLine { x: outline.width + outline.ear - outline.topRadius; y: 0 }
        PathArc { x: outline.width; y: outline.corner; radiusX: outline.corner; radiusY: outline.corner; direction: outline.turn }
        PathLine { x: outline.width; y: outline.height - outline.round }
        PathArc { x: outline.width - outline.round; y: outline.height; radiusX: outline.round; radiusY: outline.round }
        PathLine { x: outline.round; y: outline.height }
        PathArc { x: 0; y: outline.height - outline.round; radiusX: outline.round; radiusY: outline.round }
        PathLine { x: 0; y: outline.corner }
        PathArc { x: outline.topRadius - outline.ear; y: 0; radiusX: outline.corner; radiusY: outline.corner; direction: outline.turn }
    }
}
