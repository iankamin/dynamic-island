import QtQuick

// Content of one of the island's states: fades and slides in when shown, out when not.
Item {
    id: slide
    property bool shown
    // Whether it also slides a little as it fades.
    property bool slides: true
    // Shown in full at once, whatever the fade is doing.
    property bool forced: false
    // How far down it is moved, and how long it takes to fade out.
    property real drop: 0
    property int fadeOut: 90
    // How far down (or up, below 0) it's moved while the island changes over (Island.qml).
    property real rise: 0
    // What's in it moves inside it: clipped, the slide keeps to the island's edges.
    default property alias content: inner.data
    readonly property alias offset: move
    anchors.fill: parent
    opacity: forced ? 1 : faded
    visible: opacity > 0
    property real faded: shown ? 1 : 0
    // Old content leaves fast and the new one fades in after it, so they never overlap visibly.
    // Fading in or out just now.
    readonly property bool fading: fadeAnimation.running
    Behavior on faded {
        SequentialAnimation {
            id: fadeAnimation
            PauseAnimation { duration: slide.shown ? 90 : 0 }
            NumberAnimation { duration: slide.shown ? 180 : slide.fadeOut }
        }
    }
    Item {
        id: inner
        anchors.fill: parent
        transform: Translate {
            id: move
            x: slide.shown || !slide.slides ? 0 : 12
            y: slide.drop + slide.rise
            Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }
    }
}
