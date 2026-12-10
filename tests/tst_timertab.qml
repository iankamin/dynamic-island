import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 860
    height: 420

    property real t: 0

    Component {
        id: comp
        Item {
            width: 860
            height: 420
            property alias tab: tab
            property alias model: model
            TimersModel { id: model; now: () => stage.t }
            TimerTab { id: tab; anchors.fill: parent; timers: model }
        }
    }
    Component {
        id: cardComp
        Item {
            width: 860
            height: 420
            property alias card: card
            property alias model: model
            TimersModel { id: model; now: () => stage.t }
            TimerCard { id: card; x: 20; y: 20; width: 200; timers: model }
        }
    }

    TestCase {
        name: "TimerTab"
        when: windowShown

        function make() {
            stage.t = 0
            return createTemporaryObject(comp, stage)
        }
        // Clicks closer together than the double-click time merge into one in tests.
        function apart() {
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
        }
        function tick(h, ms) {
            stage.t += ms
            for (const t of h.model.timers)
                t.tick()
        }

        function test_preset_sets_without_starting() {
            const h = make()
            mouseClick(findChild(h.tab, "preset-10"))
            compare(h.tab.setMinutes, 10)
            compare(h.model.count, 0)
        }

        function test_scroll_on_tape_changes_minutes() {
            const h = make()
            const tape = findChild(h.tab, "tape")
            const before = h.tab.setMinutes
            mouseWheel(tape, tape.width / 2, 20, 0, 120)
            compare(h.tab.setMinutes, before + 1)
            mouseWheel(tape, tape.width / 2, 20, 0, -240)
            compare(h.tab.setMinutes, before - 1)
        }

        function test_drag_tape_changes_minutes() {
            const h = make()
            const tape = findChild(h.tab, "tape")
            const before = h.tab.setMinutes
            mouseDrag(tape, tape.width / 2, 20, -128, 0)
            compare(h.tab.setMinutes, before + 2)
        }

        function test_minutes_stay_in_range() {
            const h = make()
            h.tab.setMinutes = 1
            const tape = findChild(h.tab, "tape")
            mouseWheel(tape, tape.width / 2, 20, 0, -120)
            compare(h.tab.setMinutes, 1)
        }

        // Start adds one to the list; more can go at once, each with its own controls.
        function test_several_timers() {
            const h = make()
            mouseClick(findChild(h.tab, "preset-5"))
            mouseClick(findChild(h.tab, "timerStart"))
            compare(h.model.count, 1)
            compare(h.model.timers[0].remainingMs, 300000)
            apart()
            mouseClick(findChild(h.tab, "preset-1"))
            mouseClick(findChild(h.tab, "timerStart"))
            compare(h.model.count, 2)
            tryVerify(() => findChild(h.tab, "timerRow-1") !== null)
            compare(findChild(h.tab, "timerLabel-0").text, "5 min")
            compare(findChild(h.tab, "timerLabel-1").text, "1 min")
            compare(h.model.soonest, h.model.timers[1])
            // The rows lay themselves out on the next frame.
            waitForItemPolished(findChild(h.tab, "timerRow-1").parent)
            apart()
            mouseClick(findChild(h.tab, "timerAdd1-0"))
            compare(h.model.timers[0].remainingMs, 360000)
            apart()
            mouseClick(findChild(h.tab, "timerToggle-1"))
            compare(h.model.timers[1].paused, true)
            compare(findChild(h.tab, "timerSub-1").text, "Paused")
            compare(h.model.soonest, h.model.timers[0])
            apart()
            mouseClick(findChild(h.tab, "timerRemove-0"))
            compare(h.model.count, 1)
            compare(h.model.timers[0].label, "1 min")
        }

        // A name, if one's typed; Enter starts it too.
        function test_named_timer() {
            const h = make()
            const name = findChild(h.tab, "timerName")
            mouseMove(name, 10, 10)
            verify(h.tab.wantsKeyboard)
            mouseClick(name)
            keyClick(Qt.Key_T)
            keyClick(Qt.Key_E)
            keyClick(Qt.Key_A)
            keyClick(Qt.Key_Return)
            compare(h.model.count, 1)
            compare(h.model.timers[0].name, "tea")
            tryVerify(() => findChild(h.tab, "timerLabel-0") !== null)
            compare(findChild(h.tab, "timerLabel-0").text, "tea")
            compare(name.text, "")
        }

        // Click a number to type it: Enter keeps it, Escape doesn't.
        function test_type_the_numbers() {
            const h = make()
            const minutes = findChild(h.tab, "timerDigits-m"), seconds = findChild(h.tab, "timerDigits-s")
            compare(findChild(h.tab, "timerDigits-h").visible, false)
            compare(h.tab.wantsKeyboard, false)
            mouseMove(minutes, minutes.width / 2, minutes.height / 2)
            verify(h.tab.wantsKeyboard)
            mouseClick(minutes)
            verify(minutes.editing)
            verify(findChild(h.tab, "timerDigits-mInput").activeFocus)
            keyClick(Qt.Key_4)
            keyClick(Qt.Key_0)
            keyClick(Qt.Key_Return)
            compare(minutes.editing, false)
            compare(h.tab.setMinutes, 40)
            // Seconds too.
            mouseClick(seconds)
            keyClick(Qt.Key_3)
            keyClick(Qt.Key_0)
            keyClick(Qt.Key_Return)
            compare(h.tab.setMinutes * 60, 40 * 60 + 30)
            // Escape leaves it as it was.
            mouseClick(minutes)
            keyClick(Qt.Key_9)
            keyClick(Qt.Key_Escape)
            compare(minutes.editing, false)
            compare(h.tab.setMinutes * 60, 40 * 60 + 30)
            // Minutes past 59 carry into hours, which then show.
            mouseClick(minutes)
            keyClick(Qt.Key_9)
            keyClick(Qt.Key_0)
            keyClick(Qt.Key_Return)
            compare(h.tab.setMinutes * 60, 90 * 60 + 30)
            tryCompare(findChild(h.tab, "timerDigits-h"), "visible", true)
            compare(findChild(h.tab, "timerDigits").h, 1)
            compare(findChild(h.tab, "timerDigits").m, 30)
            mouseClick(findChild(h.tab, "timerStart"))
            compare(h.model.timers[0].remainingMs, (90 * 60 + 30) * 1000)
        }

        // Scroll over a number to change it by one of its unit; a running one's too.
        function test_scroll_the_numbers() {
            const h = make()
            h.tab.setMinutes = 5
            const minutes = findChild(h.tab, "timerDigits-m"), seconds = findChild(h.tab, "timerDigits-s")
            mouseWheel(minutes, minutes.width / 2, minutes.height / 2, 0, 120)
            compare(h.tab.setMinutes, 6)
            mouseWheel(seconds, seconds.width / 2, seconds.height / 2, 0, -120)
            compare(Math.round(h.tab.setMinutes * 60), 6 * 60 - 1)
            mouseClick(findChild(h.tab, "timerStart"))
            tick(h, 10000)
            const t = h.model.timers[0]
            const left = t.remainingMs
            tryVerify(() => findChild(h.tab, "timerRowDigits-0-m") !== null)
            const rowMinutes = findChild(h.tab, "timerRowDigits-0-m")
            waitForItemPolished(findChild(h.tab, "timerRow-0").parent)
            mouseWheel(rowMinutes, rowMinutes.width / 2, rowMinutes.height / 2, 0, 120)
            compare(t.remainingMs, Math.ceil(left / 1000) * 1000 + 60000)
            // Typing on a running one sets what's left.
            mouseMove(rowMinutes, rowMinutes.width / 2, rowMinutes.height / 2)
            verify(h.tab.wantsKeyboard)
            mouseClick(rowMinutes)
            keyClick(Qt.Key_2)
            keyClick(Qt.Key_Return)
            compare(Math.floor(t.remainingMs / 60000), 2)
        }

        // One Pomodoro at a time, alongside other timers, with its phase and Skip in its row.
        function test_pomodoro_button_and_skip() {
            const h = make()
            mouseClick(findChild(h.tab, "pomodoroStart"))
            compare(h.model.count, 1)
            const p = h.model.timers[0]
            compare(p.pomodoro, true)
            compare(p.phase, "work")
            compare(findChild(h.tab, "pomodoroStart").enabled, false)
            tryVerify(() => findChild(h.tab, "timerSub-0") !== null)
            compare(findChild(h.tab, "timerSub-0").text, "Focus · round 1")
            compare(findChild(h.tab, "timerLabel-0").text, "Pomodoro")
            apart()
            mouseClick(findChild(h.tab, "pomodoroStart"))
            compare(h.model.count, 1)
            mouseClick(findChild(h.tab, "timerStart"))
            compare(h.model.count, 2)
            waitForItemPolished(findChild(h.tab, "timerRow-0").parent)
            apart()
            mouseClick(findChild(h.tab, "pomodoroSkip-0"))
            compare(p.phase, "break")
            compare(findChild(h.tab, "timerSub-0").text, "Break · round 1")
            compare(findChild(h.tab, "pomodoroSkip-1").visible, false)
            apart()
            mouseClick(findChild(h.tab, "timerRemove-0"))
            compare(h.model.count, 1)
            compare(h.model.pomodoroTimer, null)
            compare(findChild(h.tab, "pomodoroStart").enabled, true)
        }

        // The home page's card: the play button beside the time, off at 0; a row per timer.
        function test_card_numbers_and_rows() {
            stage.t = 0
            const h = createTemporaryObject(cardComp, stage)
            const minutes = findChild(h.card, "cardDigits-m"), start = findChild(h.card, "cardStart")
            compare(start.visible, true)
            compare(start.enabled, false)
            verify(start.mapToItem(h, 0, 0).x > findChild(h.card, "cardDigits").mapToItem(h, 0, 0).x + 60)
            mouseClick(start)
            compare(h.model.count, 0)
            mouseMove(minutes, minutes.width / 2, minutes.height / 2)
            verify(h.card.wantsKeyboard)
            mouseClick(minutes)
            keyClick(Qt.Key_1)
            keyClick(Qt.Key_2)
            keyClick(Qt.Key_Return)
            compare(h.card.setMs, 12 * 60000)
            compare(h.model.count, 0)
            tryCompare(start, "enabled", true)
            mouseClick(start)
            compare(h.model.count, 1)
            compare(h.model.timers[0].remainingMs, 12 * 60000)
            compare(h.card.setMs, 0)
            compare(start.enabled, false)
            // A preset starts another.
            apart()
            mouseClick(findChild(h.card, "cardPreset-5"))
            compare(h.model.count, 2)
            tryVerify(() => findChild(h.card, "cardRow-1") !== null)
            compare(findChild(h.card, "cardLabel-0").text, "12 min")
            compare(findChild(h.card, "cardLabel-1").text, "5 min")
            // Each row: what's left (scrollable), pause, +1 and remove, inside the card.
            const row = findChild(h.card, "cardRow-0")
            waitForItemPolished(row.parent)
            const remove = findChild(h.card, "cardRemove-0")
            verify(remove.mapToItem(h, remove.width, 0).x <= h.card.mapToItem(h, h.card.width, 0).x + 0.5)
            const rowMinutes = findChild(h.card, "cardRowDigits-0-m")
            mouseWheel(rowMinutes, rowMinutes.width / 2, rowMinutes.height / 2, 0, -120)
            compare(h.model.timers[0].remainingMs, 11 * 60000)
            apart()
            mouseClick(findChild(h.card, "cardAdd1-0"))
            compare(h.model.timers[0].remainingMs, 12 * 60000)
            apart()
            mouseClick(findChild(h.card, "cardToggle-0"))
            compare(h.model.timers[0].paused, true)
            apart()
            mouseClick(remove)
            compare(h.model.count, 1)
            compare(h.model.timers[0].label, "5 min")
        }
    }
}
