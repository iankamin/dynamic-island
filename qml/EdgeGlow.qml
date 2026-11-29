import QtQuick
import QtQuick.Shapes

// The glow along the screen edge while the pointer waits there for the hidden island. It brightens
// until the island comes out.
Item {
    id: glow

    property bool active: false
    // How long the island takes to come out, in ms.
    property int duration: 300
    property color color
    readonly property color clear: Qt.rgba(color.r, color.g, color.b, 0)
    // 0 to 1: how much of the wait is over.
    property real progress: 0

    height: 30
    visible: opacity > 0
    opacity: active ? 0.55 + 0.45 * progress : 0
    // Fades in and out; while it's waiting it follows progress exactly.
    Behavior on opacity {
        enabled: !fill.running
        NumberAnimation { duration: 150 }
    }
    onActiveChanged: {
        fill.stop()
        if (active) {
            progress = 0
            if (duration > 0)
                fill.start()
        }
    }
    NumberAnimation {
        id: fill
        target: glow
        property: "progress"
        from: 0
        to: 1
        duration: glow.duration
    }

    // Half a circle, squashed into a wide, low glow.
    Shape {
        id: half
        readonly property real r: glow.width / 2
        width: glow.width
        height: r
        preferredRendererType: Shape.CurveRenderer
        transform: Scale { yScale: half.r > 0 ? glow.height / half.r : 1 }
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: half.r; centerY: 0; centerRadius: half.r
                focalX: half.r; focalY: 0; focalRadius: 0
                GradientStop { position: 0; color: Qt.rgba(glow.color.r, glow.color.g, glow.color.b, 0.85) }
                GradientStop { position: 0.45; color: Qt.rgba(glow.color.r, glow.color.g, glow.color.b, 0.35) }
                GradientStop { position: 1; color: glow.clear }
            }
            startX: 0; startY: 0
            PathLine { x: half.r * 2; y: 0 }
            PathLine { x: half.r * 2; y: half.r }
            PathLine { x: 0; y: half.r }
        }
    }
    // A brighter line right at the edge.
    Rectangle {
        width: parent.width
        height: 2
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: glow.clear }
            GradientStop { position: 0.3; color: glow.color }
            GradientStop { position: 0.7; color: glow.color }
            GradientStop { position: 1; color: glow.clear }
        }
    }
}
