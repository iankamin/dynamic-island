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
    anchors.fill: parent
    opacity: forced ? 1 : faded
    visible: opacity > 0
    property real faded: shown ? 1 : 0
    // Old content leaves fast and the new one fades in after it, so they never overlap visibly.
    Behavior on faded {
        SequentialAnimation {
            PauseAnimation { duration: slide.shown ? 90 : 0 }
            NumberAnimation { duration: slide.shown ? 180 : slide.fadeOut }
        }
    }
    transform: Translate {
        x: slide.shown || !slide.slides ? 0 : 12
        y: slide.drop
        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }
}
