import QtQuick

// Several timers at once, each a TimerModel. One goes from the list once it's done or reset; a
// Pomodoro keeps going from phase to phase, and there's only ever one.
QtObject {
    id: model

    property var now: () => Date.now()
    // The running and paused ones, oldest first. A new list each time one comes or goes.
    property var timers: []
    readonly property int count: timers.length
    // The one that ends first: running ones before paused ones.
    readonly property var soonest: {
        let best = null
        let bestKey = Infinity
        for (const t of timers) {
            const key = t.running ? t.endMs : t.paused ? 1e15 + t.pausedRemainingMs : Infinity
            if (key < bestKey) {
                best = t
                bestKey = key
            }
        }
        return best
    }
    readonly property var pomodoroTimer: timers.find(t => t.pomodoro) || null
    // A plain one that ran out; it leaves the list just after.
    signal finished(var timer)
    signal phaseFinished(var timer, string ended, string next)

    property Component timerComp: Component { TimerModel {} }

    function add() {
        const t = timerComp.createObject(model, { now: model.now })
        t.finished.connect(() => model.finished(t))
        t.phaseFinished.connect((ended, next) => model.phaseFinished(t, ended, next))
        t.runningChanged.connect(() => model.dropIfDone(t))
        t.pausedChanged.connect(() => model.dropIfDone(t))
        timers = timers.concat([t])
        return t
    }
    // A new timer of this many minutes, called name if there is one.
    function start(minutes, name) {
        const t = add()
        t.name = name || ""
        t.start(minutes)
        return t
    }
    // The Pomodoro, started if there isn't one yet.
    function startPomodoro() {
        if (pomodoroTimer)
            return pomodoroTimer
        const t = add()
        t.startPomodoro()
        return t
    }
    function remove(t) {
        if (!timers.includes(t))
            return
        timers = timers.filter(x => x !== t)
        t.reset()
        t.destroy()
    }
    // Once it has settled: pausing or starting one passes through neither running nor paused.
    function dropIfDone(t) {
        Qt.callLater(() => {
            if (timers.includes(t) && !t.running && !t.paused)
                remove(t)
        })
    }
}
