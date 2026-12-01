import QtQuick

// Counts a time down. While it's held it waits, and then goes on from there.
Item {
    id: countdown
    visible: false

    // In ms; 0 never runs out.
    property int total: 0
    property bool held: false
    // The share that's left, 1 to 0, for a line that shrinks with it.
    property real share: 1
    signal done()

    // What was left when it last started running, and when that was.
    property int ms: 0
    property double since: 0

    function restart() {
        timer.stop()
        line.stop()
        ms = total
        share = 1
        if (!held)
            run()
    }
    function run() {
        if (ms <= 0)
            return
        since = Date.now()
        timer.interval = ms
        timer.restart()
        line.from = ms / total
        line.duration = ms
        line.restart()
    }
    onHeldChanged: {
        if (!held) {
            run()
            return
        }
        // Held to what it was if the clock gets set meanwhile.
        if (timer.running)
            ms = Math.max(1, Math.min(ms, ms - (Date.now() - since)))
        timer.stop()
        line.stop()
        share = total > 0 ? ms / total : 1
    }

    Timer {
        id: timer
        onTriggered: {
            countdown.ms = 0
            countdown.done()
        }
    }
    // Only draws it: the timer is on time even if drawing falls behind.
    NumberAnimation {
        id: line
        target: countdown
        property: "share"
        to: 0
    }
}
