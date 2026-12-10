import QtQuick
import QtTest
import "../qml"

TestCase {
    id: tc
    name: "Timers"

    property real t: 0

    Component {
        id: comp
        TimersModel { now: () => tc.t }
    }

    function make() { return createTemporaryObject(comp, tc) }

    function init() { t = 0 }

    function tickAll(m) {
        for (const x of m.timers)
            x.tick()
    }

    function test_several_and_the_soonest() {
        const m = make()
        compare(m.count, 0)
        compare(m.soonest, null)
        const a = m.start(10, "Tea")
        const b = m.start(3)
        compare(m.count, 2)
        compare(m.timers, [a, b])
        compare(m.soonest, b)
        compare(a.label, "Tea")
        compare(b.label, "3 min")
        // A paused one comes after the running ones.
        b.pause()
        compare(m.soonest, a)
        a.pause()
        compare(m.soonest, b)
        b.resume()
        a.resume()
        compare(m.soonest, b)
        a.setRemaining(60000)
        compare(m.soonest, a)
    }

    function test_done_ones_go() {
        const m = make()
        const done = []
        m.finished.connect(x => done.push(x.label))
        m.start(1, "Eggs")
        const b = m.start(5)
        t = 60000
        tickAll(m)
        compare(done, ["Eggs"])
        tryCompare(m, "count", 1)
        compare(m.timers, [b])
        // Reset, or set to nothing left, it goes too.
        b.setRemaining(0)
        tryCompare(m, "count", 0)
    }

    function test_pausing_and_restarting_keep_it() {
        const m = make()
        const a = m.start(5)
        a.pause()
        a.resume()
        a.start(2)
        wait(50)
        compare(m.count, 1)
        compare(a.remainingMs, 120000)
    }

    function test_remove() {
        const m = make()
        const a = m.start(5)
        m.start(6)
        m.remove(a)
        compare(m.count, 1)
        m.remove(a)
        compare(m.count, 1)
    }

    // Only one Pomodoro; it keeps going from phase to phase.
    function test_one_pomodoro() {
        const m = make()
        const phases = []
        m.phaseFinished.connect((x, ended, next) => phases.push(ended + ">" + next))
        const p = m.startPomodoro()
        compare(m.startPomodoro(), p)
        compare(m.count, 1)
        compare(m.pomodoroTimer, p)
        compare(p.label, "Pomodoro")
        m.start(5)
        compare(m.count, 2)
        t = 25 * 60000
        tickAll(m)
        compare(phases, ["work>break"])
        wait(50)
        compare(m.count, 1)
        compare(m.pomodoroTimer, p)
    }
}
