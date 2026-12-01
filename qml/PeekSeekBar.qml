import QtQuick

// The music peek's seek bar; drag or click to jump. It's along the very top, from edge to edge, like
// a notification's line (AlertView), and for the same reason there's no track behind it.
Item {
    id: peekSeek
    objectName: "peekSeek"
    property var island: null
    // The island's own top corners.
    property real ear: 0
    property real topR: 0
    // While dragging, the bar follows the pointer; the player seeks on release.
    property real dragFraction: -1
    readonly property real fraction: dragFraction >= 0 ? dragFraction
        : island.player && island.player.length > 0 ? Math.max(0, Math.min(1, island.livePosition / island.player.length)) : 0

    x: -ear
    width: island ? island.width + 2 * ear : 0
    // More than the line, so that it's easy to hit.
    height: 10

    Item {
        id: fill
        objectName: "peekSeekFill"
        readonly property color color: peekSeek.island.coverTinted ? peekSeek.island.coverTint : palette.windowText
        width: parent.width * peekSeek.fraction
        height: seekArea.containsMouse || seekArea.pressed ? 5 : 3
        clip: true
        Behavior on height { NumberAnimation { duration: 120 } }
        TopStrip {
            width: peekSeek.width
            height: fill.height
            ear: peekSeek.ear
            topRadius: peekSeek.topR
            color: fill.color
        }
    }
    MouseArea {
        id: seekArea
        objectName: "peekSeekArea"
        anchors.fill: parent
        hoverEnabled: true
        enabled: island.player !== null && island.player.canSeek !== false
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        function fractionAt(x) { return Math.max(0, Math.min(1, x / width)) }
        onPressed: mouse => peekSeek.dragFraction = fractionAt(mouse.x)
        onPositionChanged: mouse => { if (pressed) peekSeek.dragFraction = fractionAt(mouse.x) }
        onReleased: mouse => {
            const to = Math.round(fractionAt(mouse.x) * island.player.length)
            island.player.position = to
            if (island.songClock)
                island.songClock.moveTo(to)
            peekSeek.dragFraction = -1
        }
        onCanceled: peekSeek.dragFraction = -1
    }
}
