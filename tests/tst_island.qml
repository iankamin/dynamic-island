import QtQuick
import QtTest
import QtQuick.Controls as QQC
import "../qml"
import "../qml/logic.js" as L

Item {
    id: stage
    width: 1100
    height: 520

    // Fakes are copied when passed between var properties, so call counts live here.
    property var calls: ({ playPause: 0, next: 0, previous: 0, positionUpdates: 0, raise: 0 })

    function fakePlayer(props) {
        return Object.assign({
            playbackStatus: L.Status.Playing,
            track: "Evaluasi",
            artist: "Hindia",
            artUrl: "",
            identity: "Brave",
            canGoNext: true,
            canGoPrevious: true,
            position: 92000000,
            length: 241000000,
            PlayPause() { stage.calls.playPause++ },
            Next() { stage.calls.next++ },
            Previous() { stage.calls.previous++ },
            updatePosition() { stage.calls.positionUpdates++ },
            Raise() { stage.calls.raise++ }
        }, props)
    }

    Component {
        id: centeredComp
        Item {
            width: 0
            property alias island: isl
            Island { id: isl; anchors.horizontalCenter: parent.horizontalCenter; systemControls: false }
        }
    }

    FontMetrics { id: systemFont }

    Component {
        id: backdropComp
        Rectangle { width: 1100; height: 520; z: -1; color: "#7fb2e5" }
    }

    Component {
        id: timerFake
        QtObject {
            property bool running: true
            property bool paused: false
            property real remainingMs: 272000
            property real pausedRemainingMs: 0
            property int pauseCalls: 0
            property real addedMinutes: 0
            function pause() { pauseCalls++ }
            function addMinutes(m) { addedMinutes += m; remainingMs += m * 60000 }
            property real startedMinutes: 0
            property bool pomodoro: false
            property string phase: ""
            function start(m) { startedMinutes = m }
            function resume() {}
        }
    }

    Component {
        id: islandComp
        Island { x: 100; y: 20; systemControls: false }
    }

    Component {
        id: shiftedComp
        Item {
            width: 1100
            height: 520
            property alias island: isl
            Island {
                id: isl
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: shift
                screenMiddle: parent.width / 2 - x
                systemControls: false
            }
        }
    }

    Component {
        id: timersComp
        TimersModel {}
    }

    Component {
        id: fakeUpdater
        QtObject {
            property bool supported: true
            property string state: "current"
            property var changes: []
            property string blocked: ""
            property string version: "abc1234"
        }
    }

    TestCase {
        name: "Island"
        when: windowShown

        function make(props, withTimer) {
            const fake = props === null ? null : stage.fakePlayer(props)
            const timer = withTimer ? createTemporaryObject(timerFake, stage) : null
            const island = createTemporaryObject(islandComp, stage, { player: fake, timer: timer, cycleInterval: 200 })
            return { island, fake, timer }
        }

        function init() {
            stage.calls = { playPause: 0, next: 0, previous: 0, positionUpdates: 0, raise: 0 }
            mouseMove(stage, 1090, 510)
        }

        function jobsOf(n, extra) {
            const shown = []
            for (let i = 0; i < n; ++i)
                shown.push(Object.assign({ startMs: 0, title: "Copying", descriptionValue2: "/home/alnyz/Downloads/file" + i + ".bin", percent: 50 }, extra || {}))
            return { shown: shown, count: n, percent: 57 }
        }

        // Jobs as an override, in place of their pill: the one going on, its progress along the
        // bottom, and their list with pause and cancel on pointing at it.
        function test_jobs_as_an_override() {
            const { island } = make(null)
            island.activityPills = true
            island.glances = ({ time: true, jobsOverride: true })
            island.jobs = { shown: [{ id: "3", startMs: 0, title: "Downloading", descriptionValue2: "/tmp/big.iso", percent: 40 }], count: 1, percent: 40 }
            island.refreshGlance()
            compare(island.glance.kind, "jobs")
            settle(island)
            compare(island.mode, "idle")
            compare(findChild(island, "glanceTitle").text, "big.iso")
            compare(findChild(island, "glanceDetail").text, "40%")
            compare(findChild(island, "jobsOverrideLine").visible, true)
            // No pill for them.
            compare(island.shownGlances.right.includes("jobs") || island.shownGlances.left.includes("jobs") || island.shownGlances.center.includes("jobs"), false)
            // Pointing at it doesn't open their list; scrolling down on it does.
            const title = findChild(island, "glanceTitle")
            mouseMove(title, title.width / 2, title.height / 2)
            wait(island.peekDelay + 300)
            compare(island.mode, "idle")
            mouseWheel(title, title.width / 2, title.height / 2, 0, -120)
            tryCompare(island, "mode", "peek", 1500)
            compare(island.activity, "jobs")
            tryCompare(findChild(island, "jobsList"), "visible", true)
            mouseMove(stage, 2, stage.height - 2)
            tryCompare(island, "mode", "idle", 1500)
            // Done: the glances again.
            island.jobs = { shown: [], count: 0, percent: 0 }
            island.refreshGlance()
            compare(island.glance.kind, "clock")
        }

        // A document being printed is a job too: a printer on its tile, and its pause and cancel.
        function test_print_job_in_the_jobs() {
            const { island } = make(null)
            const asked = []
            island.jobControlled.connect((id, action) => asked.push(id + " " + action))
            const job = Object.assign(L.printJobProps({ id: 12, title: "Q3.pdf", printer: "HL-L2350DW", state: "processing", sheets: 1, pages: 4 }), { id: "print-12", startMs: 0 })
            island.jobs = { shown: [job, { id: "3", startMs: 0, title: "Copying", percent: 5 }], count: 2, percent: 15 }
            island.jobControls = L.printControls([{ id: 12, state: "processing" }])
            tryCompare(island, "activity", "jobs")
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            const list = findChild(island, "jobsList")
            const texts = []
            const walk = item => { for (const c of item.children) { if (c.text !== undefined) texts.push(String(c.text)); walk(c) } }
            walk(list)
            verify(texts.includes("Q3.pdf"), JSON.stringify(texts))
            verify(texts.some(t => t.startsWith("Printing on HL-L2350DW · page 2 of 4")), JSON.stringify(texts))
            const pause = findChild(island, "jobPause0")
            tryCompare(pause, "visible", true)
            mouseClick(pause)
            compare(asked, ["print-12 pause"])
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(island, "jobCancel0"))
            compare(asked, ["print-12 pause", "print-12 cancel"])
        }

        function test_job_controls() {
            const { island } = make(null)
            const asked = []
            island.jobControlled.connect((id, action) => asked.push(id + " " + action))
            island.jobs = { shown: [{ id: "3", startMs: 0, title: "Copying", percent: 5 }, { id: "4", startMs: 0, title: "Copying", percent: 5 }], count: 2, percent: 5 }
            tryCompare(island, "activity", "jobs")
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            // Without the helper widget there are none, and the row is as it was.
            compare(findChild(island, "jobPause0").visible, false)
            compare(findChild(island, "jobCancel0").visible, false)
            compare(island.size.w, 360)
            island.jobControls = { "3": { canPause: true, canCancel: true, paused: false }, "4": { canPause: false, canCancel: true, paused: false } }
            tryCompare(island, "width", 420)
            const pause = findChild(island, "jobPause0")
            compare(pause.visible, true)
            compare(findChild(island, "jobPause1").visible, false)
            mouseClick(pause)
            compare(asked, ["3 pause"])
            // The list is a new one every second; a click isn't lost to that.
            mousePress(pause)
            island.jobs = { shown: [{ id: "3", startMs: 0, title: "Copying", percent: 6 }, { id: "4", startMs: 0, title: "Copying", percent: 6 }], count: 2, percent: 6 }
            compare(findChild(island, "jobPause0"), pause)
            mouseRelease(pause)
            compare(asked.length, 2)
            island.jobControls = { "3": { canPause: true, canCancel: true, paused: true } }
            compare(pause.iconName, "media-playback-start")
            mouseClick(pause)
            mouseClick(findChild(island, "jobCancel0"))
            compare(asked.slice(2), ["3 resume", "3 cancel"])
            compare(findChild(island, "jobCancel1").visible, false)
        }

        // How near the pointer comes before it goes up, and how far before it comes back, are settings.
        function test_mini_island_distances_can_be_set() {
            const { island } = make(null)
            island.dodge = true
            island.windowsBehind = bigWindow
            island.miniWhenHidden = true
            tryCompare(island, "height", island.sizes.mini.h)
            island.miniApproach = 40
            island.miniRetreat = 100
            island.pointer = Qt.point(island.x + island.width + 45, island.y + 4)
            compare(island.miniPointedAt, false)
            island.pointer = Qt.point(island.x + island.width + 35, island.y + 4)
            verify(island.miniPointedAt)
            tryCompare(island, "lift", 1)
            island.pointer = Qt.point(island.x + island.width + 95, island.y + 4)
            wait(300)
            compare(island.lift, 1)
            island.pointer = Qt.point(island.x + island.width + 105, island.y + 4)
            tryCompare(island, "lift", 0)
            // Never coming back nearer than what sends it up.
            island.miniRetreat = 20
            compare(island.miniZoneMargin, 40)
            island.pointer = Qt.point(island.x + island.width + 35, island.y + 4)
            tryCompare(island, "lift", 1)
            island.pointer = Qt.point(island.x + island.width + 38, island.y + 4)
            wait(300)
            compare(island.lift, 1)
        }

        // Closing, a level keeps to the island's sides as it shrinks towards the middle, and is gone
        // before it would spill past them, even into the micro island.
        function test_a_level_shrinks_towards_the_middle_when_it_closes() {
            const { island } = make(null)
            island.dodge = true
            island.windowsBehind = bigWindow
            island.miniWhenHidden = true
            tryCompare(island, "height", island.sizes.mini.h)
            island.showAlert({ kind: "volume", value: 40, muted: false }, 400)
            tryCompare(island, "mode", "alert", 2000)
            const row = findChild(island, "singleLevel"), view = row.parent
            const icon = findChild(island, "alertLevelIcon"), bar = findChild(island, "alertLevelBar"), number = findChild(island, "alertLevelText")
            tryCompare(view, "opacity", 1)
            tryVerify(() => island.mode !== "alert", 2000)
            let seen = 0
            for (let i = 0; i < 40 && view.visible; ++i) {
                const left = icon.mapToItem(island, 0, 0).x, right = number.mapToItem(island, number.width, 0).x
                compare(Math.round(left), 16)
                compare(Math.round(island.width - right), 16)
                verify(bar.width >= 0)
                verify(right - left >= icon.width + number.width, island.width)
                if (island.width < 290)
                    ++seen
                wait(16)
            }
            verify(seen > 2, seen)
            compare(view.visible, false)
            tryCompare(island, "width", island.sizes.mini.w)
        }

        function test_notifications_take_the_closed_pills_place() {
            const { island } = make(null)
            tryCompare(island, "height", 32)
            const rest = island.restingRect
            // It goes up off the screen as it is, not folded away.
            island.displaced = true
            verify(island.offTop)
            compare(island.tucked, false)
            tryCompare(island, "lift", 1)
            compare(island.height, 32)
            verify(island.shapeRect.y + island.shapeRect.height < 0, island.shapeRect.y)
            compare(island.inputRect, island.shapeRect)
            // Where it belongs doesn't move with it: that decides what's behind it.
            compare(island.restingRect, rest)
            // Other alerts still come out, and the panel still opens.
            island.showAlert({ kind: "volume", value: 40, muted: false }, 400)
            compare(island.offTop, false)
            tryCompare(island, "lift", 0)
            tryCompare(island, "mode", "idle", 2000)
            tryCompare(island, "lift", 1)
            island.open = true
            compare(island.offTop, false)
            tryCompare(island, "lift", 0)
            tryVerify(() => island.height > 300)
            island.open = false
            tryCompare(island, "lift", 1)
            // When they've gone, it comes back down.
            island.displaced = false
            tryCompare(island, "lift", 0)
            compare(island.shapeRect.y, island.y)
        }

        function test_edge_brings_the_island_out_over_notifications() {
            const { island } = make(null)
            island.revealDelay = 300
            tryCompare(island, "height", 32)
            island.displaced = true
            compare(island.hiddenBy, "notifications")
            tryCompare(island, "lift", 1)
            compare(island.overNotifications, false)
            // Waiting at the edge brings it back down, in front of them.
            island.edgeX = middleOf(island)
            verify(island.edgeGlow)
            tryCompare(island, "revealed", true, 1000)
            compare(island.offTop, false)
            verify(island.overNotifications)
            tryCompare(island, "lift", 0)
            // Once the pointer has gone, it goes up again.
            island.edgeX = -1
            tryCompare(island, "offTop", true, 1500)
            compare(island.overNotifications, false)
            tryCompare(island, "lift", 1)
            // When they're gone, it's simply back, and starts away next time.
            island.edgeX = middleOf(island)
            tryCompare(island, "revealed", true, 1000)
            island.displaced = false
            compare(island.revealed, false)
            compare(island.offTop, false)
            island.edgeX = -1
            island.displaced = true
            compare(island.offTop, true)
        }

        function test_do_not_disturb_alert() {
            const { island } = make(null)
            island.showAlert({ kind: "dnd", on: true }, 2000)
            tryCompare(findChild(island, "dndAlert"), "visible", true)
            compare(findChild(island, "dndAlertText").text, "Do Not Disturb on")
            island.showAlert({ kind: "dnd", on: false }, 2000)
            compare(findChild(island, "dndAlertText").text, "Do Not Disturb off")
        }

        function test_hosted_notifications_in_the_panel() {
            const { island } = make(null)
            const done = [], removed = []
            const at = Date.now()
            const rows = [{ id: "r1", key: "a", app: "A", desktopEntry: "a", icon: "", title: "Live", body: "b", time: at, hostId: "5", session: "now" },
                          { id: "r2", key: "a", app: "A", desktopEntry: "a", icon: "", title: "Old", body: "b", time: at - 1000, hostId: "5", session: "before" }]
            island.history = { settings: { save: true }, items: rows, groups: [{ key: "a", app: "A", icon: "", rows: rows }], lastSeen: 0,
                               markSeen: id => done.push("seen " + id), remove: id => removed.push(id), removeGroup: key => removed.push("group " + key), clear: () => removed.push("all") }
            island.liveNotes = { "5": { id: "5", hasDefault: true, hasReply: true, buttons: [{ key: "k", label: "Mark" }] } }
            island.noteSession = "now"
            island.noteActivated.connect(id => done.push("open " + id))
            island.noteActionClicked.connect((id, key) => done.push("action " + id + " " + key))
            island.noteReplied.connect((id, text) => done.push("reply " + id + " " + text))
            island.noteClosed.connect(id => done.push("close " + id))
            const panel = openTab(island, "notifications")
            const tab = () => findChild(panel, "notificationsTab").item
            tryVerify(() => tab() && findChild(tab(), "actionButton0"))
            // The keyboard is needed for as long as one can be answered.
            compare(panel.wantsKeyboard, true)
            // Only the one from this run works, though both have the same id.
            const buttons = []
            const walk = item => { for (const c of item.children) { if (c.objectName === "notifButtons" && c.visible) buttons.push(c); walk(c) } }
            walk(tab())
            compare(buttons.length, 1)
            mouseClick(findChild(buttons[0], "actionButton0"))
            compare(done, ["seen r1", "action 5 k"])
            mouseClick(findChild(buttons[0], "replyButton"))
            tryCompare(tab(), "typing", true)
            compare(panel.typing, true)
            tryCompare(findChild(buttons[0], "replyInput"), "activeFocus", true)
            // Digits are typed, not taken for tabs.
            keyClick(Qt.Key_1)
            compare(panel.tab, "notifications")
            keyClick(Qt.Key_Return)
            compare(done.slice(2), ["seen r1", "reply 5 1"])
            tryCompare(tab(), "typing", false)
            // Removing one that works closes it too; an old one is only removed.
            tab().removeRequested("r2")
            compare(removed, ["r2"])
            compare(done.length, 4)
            tab().removeRequested("r1")
            compare(done[4], "close 5")
            tab().removeGroupRequested("a")
            tab().clearRequested()
            compare(done.slice(4), ["close 5", "close 5", "close 5"])
            compare(removed, ["r2", "r1", "group a", "all"])
            const configured = []
            island.noteConfigured.connect(row => configured.push(row.id))
            tab().configureRequested(rows[1])
            compare(configured, ["r2"])
            tab().activated("r1", "5")
            compare(done.slice(7), ["seen r1", "open 5"])
            compare(island.open, false)
        }

        function test_jobs_is_an_activity() {
            const { island } = make(null)
            island.jobs = jobsOf(1)
            tryCompare(island, "mode", "compact")
            compare(island.activity, "jobs")
            island.player = stage.fakePlayer({})
            compare(island.activities, ["music", "jobs"])
        }

        function test_jobs_compact_shows_summary() {
            const { island } = make(null)
            island.jobs = jobsOf(3)
            tryCompare(island, "width", island.sizes.compact.w)
            compare(findChild(island, "jobsTitle").text, "3 jobs")
            compare(findChild(island, "jobsPercent").text, "57%")
            const line = findChild(island, "jobsLine")
            tryVerify(() => Math.abs(line.width - line.parent.width * 0.57) <= 1)
        }

        function test_jobs_compact_elides() {
            const { island } = make(null)
            island.jobs = jobsOf(1, { descriptionValue2: "/tmp/" + "x".repeat(120) + ".iso" })
            tryCompare(island, "width", island.sizes.compact.w)
            const title = findChild(island, "jobsTitle")
            compare(title.text, "x".repeat(120) + ".iso")
            verify(title.truncated)
        }

        function test_jobs_peek_caps_rows() {
            const { island } = make(null)
            island.jobs = jobsOf(6)
            tryCompare(island, "mode", "compact")
            mouseMove(island, 10, 10)
            tryCompare(island, "height", 22 + 4 * 42)
            compare(island.width, 360)
            compare(findChild(island, "jobsMore").text, "+3 more")
            verify(findChild(island, "jobsList").visible)
        }

        function test_job_chip_on_music_turn() {
            const { island } = make({})
            island.cycleInterval = 100000
            island.jobs = jobsOf(3)
            compare(island.activity, "music")
            const chip = findChild(island, "jobChip")
            tryCompare(chip, "visible", true)
            compare(findChild(island, "jobChipText").text, "3 · 57%")
            island.jobs = jobsOf(1)
            compare(findChild(island, "jobChipText").text, "57%")
            island.jobs = { shown: [], count: 0, percent: 0 }
            tryCompare(chip, "visible", false)
        }

        function test_input_rect_follows_position() {
            const holder = createTemporaryObject(centeredComp, stage)
            const island = holder.island
            tryCompare(island, "width", 180)
            holder.width = 900
            compare(island.inputRect.x, 360)
            compare(island.inputRect.width, 180)
            compare(island.inputRect.height, 32)
        }

        function test_custom_shape() {
            const { island } = make(null)
            island.idleWidth = 200
            island.barHeight = 36
            tryCompare(island, "width", 200)
            tryCompare(island, "height", 36)
            island.player = stage.fakePlayer({})
            island.compactWidth = 300
            tryCompare(island, "width", 300)
        }

        function test_open_on_hover() {
            const { island } = make()
            island.openOnHover = true
            mouseMove(island, 10, 10)
            tryCompare(island, "open", true, 1500)
        }

        function test_settings_button() {
            const { island } = make()
            let asked = 0
            island.settingsRequested.connect(() => asked++)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            tryCompare(island, "height", island.size.h)
            mouseClick(findChild(island, "settingsButton"))
            compare(asked, 1)
            compare(island.open, false)
        }

        function test_idle_shows_clock_and_weather() {
            const { island } = make(null)
            island.weather = { temperature: 32, code: 3 }
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.refreshGlance()
            compare(findChild(island, "glanceTime").text, "16:35")
            compare(findChild(island, "glanceWeather").text, "32°")
        }

        function test_idle_shows_pending_updates() {
            const { island } = make(null)
            // As wide as what's in it, so that a count makes it wider.
            island.idleWidth = 60
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.glances = { events: true, battery: true, time: true, weather: true, updates: true }
            island.updates = 12
            island.refreshGlance()
            compare(findChild(island, "glanceUpdates").visible, true)
            compare(findChild(island, "glanceUpdates").text, "12")
            compare(findChild(island, "glanceAurIcon").visible, false)
            // AUR updates have their own count, with or without official ones.
            const width = island.size.w
            island.aurUpdates = 3
            compare(findChild(island, "glanceAurIcon").visible, true)
            compare(findChild(island, "glanceAurUpdates").text, "3")
            compare(findChild(island, "glanceUpdates").text, "12")
            tryVerify(() => island.size.w > width)
            island.updates = 0
            island.refreshGlance()
            compare(findChild(island, "glanceUpdates").visible, false)
            compare(findChild(island, "glanceAurUpdates").visible, true)
        }

        function desks(current) {
            return [1, 2, 3].map(n => ({ id: "desk" + n, number: n, name: "Desktop " + n, current: n === current }))
        }

        function test_pager_shows_every_desktop_and_marks_the_current_one() {
            const { island } = make(null)
            island.glances = ({ time: true, desktops: true })
            island.desktops = desks(2)
            const pager = findChild(island, "glancePager")
            tryVerify(() => pager.visible)
            const pills = [0, 1, 2].map(i => findChild(island, "desktopPill" + i))
            compare(pills.map(p => findChild(p, "desktopNumber").text), ["1", "2", "3"])
            const accent = island.palette.accent
            const ink = island.palette.windowText
            const grey = Qt.rgba(ink.r, ink.g, ink.b, 0.28)
            tryVerify(() => Qt.colorEqual(pills[1].color, accent))
            verify(Qt.colorEqual(pills[0].color, grey))
            verify(Qt.colorEqual(pills[2].color, grey))
            // Switching recolours the same pills.
            island.desktops = desks(3)
            tryVerify(() => Qt.colorEqual(pills[2].color, accent))
            tryVerify(() => Qt.colorEqual(pills[1].color, grey))
            compare(findChild(island, "desktopPill2"), pills[2])
            // A single desktop has no pager, like Plasma's; nor does one switched off.
            island.desktops = [desks(1)[0]]
            compare(pager.visible, false)
            island.desktops = desks(1)
            compare(pager.visible, true)
            island.glances = ({ time: true, desktops: false })
            compare(pager.visible, false)
        }

        function test_pager_click_picks_a_desktop_and_keeps_the_panel_closed() {
            const { island } = make(null)
            island.glances = ({ time: true, desktops: true })
            island.desktops = desks(1)
            const picked = []
            island.desktopPicked.connect(id => picked.push(id))
            tryVerify(() => findChild(island, "glancePager").visible)
            settle(island)
            waitForRendering(island)
            mouseClick(findChild(island, "desktopPill2"))
            compare(picked, ["desk3"])
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(island, "desktopPill1"))
            compare(picked, ["desk3", "desk2"])
            compare(island.open, false)
        }

        function test_activity_glance() {
            const { island } = make(null)
            island.glances = ({ time: true, activity: true })
            const name = findChild(island, "glanceActivity")
            compare(name.visible, false)
            island.kdeActivity = ({ id: "1", name: "Gaming", icon: "input-gaming" })
            tryVerify(() => name.visible)
            compare(name.text, "Gaming")
            compare(name.truncated, false)
            compare(findChild(island, "glanceActivityIcon").source, "input-gaming")
            // Names are shown as they are, never as markup, and long ones are cut short.
            compare(name.textFormat, Text.PlainText)
            island.kdeActivity = ({ id: "2", name: "A really long name for an Activity", icon: "" })
            compare(name.width, island.px(110))
            compare(findChild(island, "glanceActivityIcon").source, "activities")
        }

        Component {
            id: outputFake
            QtObject {
                property int index
                property string description
                property string iconName: "audio-headset"
                property int volume: 32768
                property bool muted: false
            }
        }

        function test_volumes_of_busy_outputs() {
            const { island } = make(null)
            const a = createTemporaryObject(outputFake, stage, { index: 1, description: "Headset" })
            const b = createTemporaryObject(outputFake, stage, { index: 2, description: "Monitor", volume: 65536 })
            island.glances = ({ time: true, volumes: true })
            const row = findChild(island, "glanceVolumes")
            // One output is nothing special.
            island.busyOutputs = [a]
            compare(row.visible, false)
            island.busyOutputs = [a, b]
            tryVerify(() => row.visible)
            // In the time's place: they're one of the overrides.
            compare(island.glance.kind, "volumes")
            compare(findChild(island, "glanceTime").visible, false)
            const text = i => findChild(findChild(island, "glanceVolume" + i), "volumeText").text
            compare(text(0), "50%")
            compare(text(1), "100%")
            // They follow the outputs.
            a.volume = 13107
            compare(text(0), "20%")
            b.muted = true
            compare(findChild(findChild(island, "glanceVolume1"), "volumeIcon").source, "audio-volume-muted")
            island.glances = ({ time: true, volumes: false })
            tryCompare(row, "visible", false)
            tryCompare(findChild(island, "glanceTime"), "visible", true)
        }

        function test_volume_alert_shows_every_output_in_use() {
            const { island } = make(null)
            const game = createTemporaryObject(outputFake, stage, { index: 7, description: "Game" })
            const chat = createTemporaryObject(outputFake, stage, { index: 9, description: "Chat", volume: 65536 })
            const show = (changed, outputs) => island.showAlert({ kind: "volume", value: changed.volume / 655.36, muted: changed.muted,
                                                                  outputs: outputs, changed: changed.index }, 3000)
            // A single output looks as it always has.
            show(game, [game])
            // Nothing in the alert is visible until it has faded in.
            tryCompare(findChild(island, "singleLevel"), "visible", true)
            tryCompare(island, "height", island.barHeight)
            compare(findChild(island, "volumeRows").visible, false)

            show(chat, [game, chat])
            tryCompare(island, "height", 64)
            tryCompare(island, "width", 400)
            compare(findChild(island, "singleLevel").visible, false)
            compare(findChild(island, "volumeRows").visible, true)
            const row = i => findChild(island, "volumeRow" + i)
            const part = (i, name) => findChild(row(i), name)
            compare([part(0, "volumeRowName").text, part(0, "volumeRowText").text], ["Game", "50"])
            compare([part(1, "volumeRowName").text, part(1, "volumeRowText").text], ["Chat", "100"])
            // The one that changed is in the accent colour.
            verify(Qt.colorEqual(part(1, "volumeRowFill").color, island.palette.accent))
            verify(Qt.colorEqual(part(0, "volumeRowFill").color, island.palette.windowText))

            // Another step moves the same rows, and both follow their outputs.
            const kept = row(0)
            game.volume = 13107
            chat.muted = true
            show(game, [game, chat])
            compare(row(0), kept)
            compare(part(0, "volumeRowText").text, "20")
            verify(Qt.colorEqual(part(0, "volumeRowFill").color, island.palette.accent))
            compare(part(1, "volumeRowIcon").source, "audio-volume-muted-symbolic")

            // Brightness is still a single level.
            island.showAlert({ kind: "brightness", value: 40, muted: false, outputs: [], changed: -1 }, 1000)
            compare(findChild(island, "volumeRows").visible, false)
            compare(findChild(island, "singleLevel").visible, true)
        }

        function test_volume_alert_survives_an_output_going_away() {
            const { island } = make(null)
            const game = createTemporaryObject(outputFake, stage, { index: 7, description: "Game" })
            const chat = outputFake.createObject(stage, { index: 9, description: "Chat" })
            island.showAlert({ kind: "volume", value: 50, muted: false, outputs: [game, chat], changed: 9 }, 3000)
            tryCompare(island, "height", 64)
            tryCompare(findChild(island, "volumeRow1"), "visible", true)
            failOnWarning(/TypeError|Unable to assign/)
            chat.destroy()
            // No empty row is left behind.
            tryCompare(findChild(island, "volumeRow1"), "visible", false)
            compare(findChild(island, "volumeRow0").visible, true)
            compare(findChild(findChild(island, "volumeRow0"), "volumeRowName").text, "Game")
            // Another alert while its object is gone.
            island.showAlert({ kind: "volume", value: 50, muted: false, outputs: [game], changed: 7 }, 300)
            compare(findChild(island, "singleLevel").visible, true)
        }

        // Four at most, in the place of everything else but the pills, on the narrowest island too.
        function test_volumes_fit_in_place_of_everything_else() {
            const { island } = make(null)
            const outs = [1, 2, 3, 4, 5].map(i => createTemporaryObject(outputFake, stage, { index: i, description: "Out " + i, volume: 65536 * 1.5 }))
            island.idleWidth = 100
            island.weather = { temperature: -12, code: 3 }
            island.updates = 123
            island.battery = 60
            island.kdeActivity = ({ id: "1", name: "Gaming", icon: "" })
            island.desktops = desks(1)
            island.glances = ({ battery: true, time: true, weather: true, updates: true, activity: true, desktops: true, volumes: true })
            island.busyOutputs = outs
            island.refreshGlance()
            compare(island.volumeOutputs.length, 4)
            compare(island.glance.kind, "volumes")
            const row = findChild(island, "glanceRow")
            for (const name of ["glanceActivity", "glancePager", "glanceTime", "glanceWeather", "batteryRing"])
                tryCompare(findChild(island, name), "visible", false, 1000, name)
            for (const [h, line] of [[24, 0], [32, 0], [48, 44]]) {
                island.barHeight = h
                island.wantedLine = line
                settle(island)
                const start = row.mapToItem(island, 0, 0).x, end = row.mapToItem(island, row.width, 0).x
                verify(start >= 11 && end <= island.width - 11, start + " to " + end + " of " + island.width + " at " + h)
                compare(findChild(island, "glanceVolume3").visible, true)
            }
        }

        function test_activity_click_asks_for_the_switcher() {
            const { island } = make(null)
            island.glances = ({ time: true, activity: true })
            island.kdeActivity = ({ id: "1", name: "Gaming", icon: "input-gaming" })
            let asked = 0
            island.activitySwitcherRequested.connect(() => asked++)
            tryVerify(() => findChild(island, "glanceActivity").visible)
            settle(island)
            waitForRendering(island)
            mouseClick(findChild(island, "glanceActivity"))
            compare(asked, 1)
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            // The icon counts too.
            mouseClick(findChild(island, "glanceActivityIcon"))
            compare(asked, 2)
            compare(island.open, false)
        }

        function test_activity_and_pager_fit_beside_the_battery_ring_data() {
            return [
                { tag: "everything", glances: { battery: true, time: true, weather: true, updates: true, activity: true, desktops: true }, battery: 60 },
                { tag: "no battery", glances: { battery: true, time: true, weather: true, activity: true, desktops: true }, battery: -1 },
                { tag: "pager and battery", glances: { battery: true, desktops: true }, battery: 60 },
                { tag: "activity only", glances: { activity: true }, battery: -1 }
            ]
        }
        function test_activity_and_pager_fit_beside_the_battery_ring(data) {
            const { island } = make(null)
            island.weather = { temperature: -12, code: 3 }
            island.updates = 123
            island.battery = data.battery
            island.kdeActivity = ({ id: "1", name: "A really long name for an Activity", icon: "" })
            island.desktops = Array.from({ length: 20 }, (x, i) => ({ id: "d" + i, number: i + 1, name: "", current: i === 14 }))
            island.glances = data.glances
            island.refreshGlance()
            const row = findChild(island, "glanceRow")
            const ring = findChild(island, "batteryRing")
            tryVerify(() => row.visible)
            settle(island)
            waitForRendering(island)
            const left = findChild(island, "glanceLeft")
            verify(left.width > 0)
            compare(left.mapToItem(island, 0, 0).x, 12)
            const leftEnd = left.mapToItem(island, left.width, 0).x
            const limit = ring.visible ? ring.mapToItem(island, 0, 0).x : island.width - 8
            verify(leftEnd <= limit, leftEnd + " <= " + limit)
            if (row.width > 0) {
                const start = row.mapToItem(island, 0, 0).x
                const end = row.mapToItem(island, row.width, 0).x
                verify(start >= leftEnd + island.endGap - 1, "starts at " + start + ", after " + leftEnd)
                verify(end <= limit, end + " <= " + limit)
            }
            verify(island.width <= 900, "width " + island.width)
        }

        // Like the battery ring and the notifications on the right.
        function test_activity_and_desktops_are_at_the_left_end() {
            const { island } = make(null)
            island.idleWidth = 600
            island.battery = 60
            island.kdeActivity = ({ id: "1", name: "Gaming", icon: "" })
            island.desktops = desks(1)
            const left = findChild(island, "glanceLeft"), row = findChild(island, "glanceRow"), ring = findChild(island, "batteryRing")
            const at = item => item.mapToItem(island, 0, 0).x
            const middle = () => at(row) + row.width / 2
            const show = glances => {
                island.glances = Object.assign({ time: true, battery: true }, glances)
                island.refreshGlance()
                settle(island)
                waitForRendering(island, 100)
            }
            show({ activity: true, desktops: true })
            compare(at(left), 12)
            compare(at(left), island.width - at(ring) - ring.width)
            verify(at(findChild(island, "glanceActivity")) < at(findChild(island, "glancePager")))
            // The time is in the very middle.
            fuzzyCompare(middle(), island.width / 2, 1)
            show({ desktops: true })
            compare(at(findChild(island, "glancePager")), 12)
            fuzzyCompare(middle(), island.width / 2, 1)
            // They can still be clicked there.
            const picked = []
            island.desktopPicked.connect(id => picked.push(id))
            mouseClick(findChild(island, "desktopPill2"))
            compare(picked.length, 1)
            compare(island.open, false)
            // Away, the time stays in the middle.
            show({})
            compare(left.width, 0)
            fuzzyCompare(middle(), island.width / 2, 1)

            // Without the room for that, the time goes as near the middle as it can, and the pill is
            // only as wide as it all needs.
            island.idleWidth = 100
            show({ activity: true, desktops: true })
            verify(at(row) >= at(left) + left.width + island.endGap - 1)
            verify(at(row) + row.width + island.endGap - 1 <= at(ring))
            // A notification takes its place beside the battery without covering anything.
            island.newNotifications = 3
            tryCompare(findChild(island, "historyChip"), "visible", true)
            settle(island)
            waitForRendering(island, 100)
            compare(at(left), 12)
            verify(at(row) + row.width <= at(findChild(island, "historyChip")))
        }

        // It has the same width on the way back from something else as before it.
        function test_the_ends_keep_their_room_while_something_else_shows() {
            const { island } = make(null)
            island.idleWidth = 100
            island.kdeActivity = ({ id: "1", name: "Gaming", icon: "" })
            island.desktops = desks(1)
            island.glances = ({ time: true, activity: true, desktops: true })
            island.refreshGlance()
            settle(island)
            const idle = island.sizes.idle.w
            island.showAlert({ kind: "volume", value: 40, muted: false }, 600)
            tryCompare(findChild(island, "glanceActivity"), "visible", false)
            compare(island.sizes.idle.w, idle)
            tryCompare(island, "mode", "idle", 3000)
            tryCompare(island, "width", idle)
        }

        // They're all the row has, with no line before them.
        function test_volumes_alone_in_the_middle_have_no_line() {
            const { island } = make(null)
            const outs = [1, 2].map(i => createTemporaryObject(outputFake, stage, { index: i, description: "Out " + i, volume: 65536 }))
            island.desktops = desks(1)
            island.glances = ({ desktops: true, volumes: true })
            island.busyOutputs = outs
            island.refreshGlance()
            const volumes = findChild(island, "glanceVolumes"), row = findChild(island, "glanceRow")
            tryCompare(volumes, "visible", true)
            waitForRendering(island, 100)
            compare(volumes.x, 0)
            compare(volumes.width, row.width)
        }

        function test_idle_shows_event_soon() {
            const { island } = make(null)
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.calendar = { upNext: () => [{ title: "Gym", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false }] }
            island.refreshGlance()
            compare(island.glance.kind, "event")
            tryCompare(findChild(island, "glanceTitle"), "text", "Gym")
            compare(findChild(island, "glanceDetail").text, "in 25 min")
        }

        Component {
            id: undoStoreFake
            QtObject {
                property var items: [{ id: "a", text: "Buy milk", done: false }]
                property var nextOpen: ({})
                property var log: []
                // TodoStore's API
                function add(t) {}
                function setDone(id, d) {}
                function remove(id) { log.push("remove:" + id); return { item: items[0], index: 0 } }
                function restore(r) { log.push("restore:" + r.item.id) }
                function clearDone() {}
                // ClipboardHistory's API
                function take(id) { log.push("take:" + id); return { item: { id: id }, index: 0 } }
                function discard(t) { log.push("discard:" + t.item.id) }
                function copy(id) {}
                function pin(id, on) {}
                function clear() {}
            }
        }

        // Opens the panel on a tab with the pointer resting on it, so it doesn't close by itself.
        function openTab(island, tab) {
            island.open = true
            const panel = findChild(island, "homePanel")
            panel.tab = tab
            tryCompare(island, "height", 420)
            mouseMove(island, island.width - 20, island.height - 20)
            return panel
        }

        function test_undo_deleted_task() {
            const { island } = make(null)
            const store = createTemporaryObject(undoStoreFake, stage)
            island.todos = store
            const panel = openTab(island, "todo")
            tryCompare(island, "height", 420)
            mouseClick(findChild(island, "todoDelete0"))
            compare(store.log, ["remove:a"])
            const bar = findChild(island, "undoBar")
            tryCompare(bar, "opacity", 1)
            compare(findChild(island, "undoText").text, "Task deleted")
            mouseClick(findChild(island, "undoButton"))
            compare(store.log, ["remove:a", "restore:a"])
            tryCompare(bar, "visible", false)
            compare(island.open, true)
        }

        function test_undo_runs_out_and_discards_clipboard_image() {
            const { island } = make(null)
            const store = createTemporaryObject(undoStoreFake, stage)
            store.items = [{ id: "c1", kind: "text", text: "hello", time: Date.now(), pinned: false }]
            island.clipboard = store
            const panel = openTab(island, "clipboard")
            panel.undoMs = 150
            tryCompare(island, "height", 420)
            const del = findChild(island, "clipDelete")
            verify(del)
            mouseClick(del)
            compare(store.log, ["take:c1"])
            compare(findChild(island, "undoText").text, "Clipboard item deleted")
            tryCompare(store, "log", ["take:c1", "discard:c1"], 2000)
            // It ran out while the panel stayed open.
            compare(island.open, true)
            tryCompare(findChild(island, "undoBar"), "visible", false)
        }

        function test_closing_panel_ends_undo() {
            const { island } = make(null)
            const store = createTemporaryObject(undoStoreFake, stage)
            store.items = [{ id: "c1", kind: "text", text: "hello", time: Date.now(), pinned: false }]
            island.clipboard = store
            openTab(island, "clipboard")
            tryCompare(island, "height", 420)
            mouseClick(findChild(island, "clipDelete"))
            island.open = false
            tryCompare(store, "log", ["take:c1", "discard:c1"])
        }

        Component {
            id: todoStoreFake
            QtObject {
                property var items: []
                property var nextOpen: ({})
                function add(t) {}
                function setDone(id, d) {}
                function remove(id) {}
                function clearDone() {}
            }
        }

        Component {
            id: todoFake
            QtObject {
                property var nextOpen: ({ id: "t1", text: "Send invoice", done: false })
            }
        }

        function test_idle_shows_next_task_and_ticks_it() {
            const { island } = make(null)
            settle(island)
            const idleWidth = island.width
            const todos = createTemporaryObject(todoFake, stage)
            island.todos = todos
            island.refreshGlance()
            compare(island.glance.kind, "todo")
            const title = findChild(island, "todoTitle")
            tryCompare(title, "text", "Send invoice")
            // The idle island's size.
            settle(island)
            compare(island.width, idleWidth)
            let ticked = ""
            island.todoDone.connect(id => ticked = id)
            mouseClick(findChild(island, "glanceTodoCheck"))
            compare(ticked, "t1")
            // Ticking never opens the panel.
            compare(island.open, false)
            todos.nextOpen = ({})
            island.refreshGlance()
            compare(island.glance.kind, "clock")
        }

        function test_join_button_opens_link() {
            const { island } = make(null)
            let link = ""
            island.linkRequested.connect(u => link = u)
            island.now = () => new Date(2026, 9, 23, 16, 58)
            island.calendar = { upNext: () => [{ title: "Sync", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false, link: "https://meet.google.com/x" }] }
            island.refreshGlance()
            const join = findChild(island, "glanceJoin")
            tryCompare(join, "visible", true)
            // Once it has opened and the event has come down.
            settle(island)
            compare(island.width, island.px(290))
            mouseClick(join)
            compare(link, "https://meet.google.com/x")
            compare(island.open, false)
        }

        function test_builtin_animation() {
            const { island } = make(null)
            island.idleMode = "animation"
            island.idleAnimation = "builtin:cat"
            compare(findChild(island, "idleArt").visible, true)
            compare(findChild(island, "idleArt").name, "cat")
            compare(findChild(island, "idleAnimation").visible, false)
        }

        function test_idle_animation_and_nothing() {
            const { island } = make(null)
            island.idleMode = "animation"
            island.idleAnimation = "file:///nonexistent.gif"
            compare(findChild(island, "idleAnimation").visible, true)
            compare(findChild(island, "glanceRow").visible, false)
            island.idleMode = "nothing"
            compare(findChild(island, "idleAnimation").visible, false)
            compare(findChild(island, "glanceRow").visible, false)
        }

        function test_history_chip_shows_count() {
            const { island } = make(null)
            island.newNotifications = 3
            const chip = findChild(island, "historyChip")
            tryCompare(chip, "visible", true)
            compare(findChild(island, "historyChipText").text, "3")
            island.newNotifications = 0
            compare(chip.visible, false)
        }

        function test_history_chip_opens_notifications() {
            const { island } = make(null)
            island.newNotifications = 2
            const chip = findChild(island, "historyChip")
            tryCompare(chip, "visible", true)
            // Wait for the pill to grow and the row to settle before clicking it.
            settle(island)
            waitForRendering(island)
            mouseClick(chip)
            compare(island.open, true)
            compare(findChild(island, "homePanel").tab, "notifications")
        }

        // The space above and below an item, and around a text's digits as they're drawn.
        function spaceAround(island, item) {
            return [item.mapToItem(island, 0, 0).y, island.height - item.mapToItem(island, 0, item.height).y]
        }
        function spaceAroundDigits(island, text) {
            const base = text.mapToItem(island, 0, text.baselineOffset).y
            fuzzyCompare(base, Math.round(base), 0.01, text.objectName + " is on a whole pixel")
            return [Math.round(base) - island.digitHeight, island.height - Math.round(base)]
        }

        function test_closed_contents_are_centered_and_match() {
            const { island } = make(null)
            island.battery = 81
            island.glances = ({ battery: true, time: true, updates: true, desktops: true })
            island.desktops = [{ id: "a", number: 1, current: true }, { id: "b", number: 2, current: false }, { id: "c", number: 3, current: false }]
            island.updates = 14
            island.newNotifications = 3
            island.micApps = ["Discord"]
            island.shelf = ["file:///a"]
            island.refreshGlance()
            const get = name => findChild(island, name)
            const ring = get("batteryRing")
            tryCompare(ring, "visible", true)
            for (const [h, line] of [[24, 0], [24, 20], [28, 0], [29, 0], [29, 12], [29, 18], [29, 25], [30, 0], [32, 0], [32, 21], [33, 40], [48, 0], [48, 44]]) {
                const at = " at " + h + " with line " + line
                island.barHeight = h
                island.wantedLine = line
                tryCompare(island, "height", h)
                tryVerify(() => island.width === island.size.w, 5000, "width" + at)
                waitForRendering(island, 100)
                for (const name of ["desktopPill0", "batteryRing", "historyChip", "micDot"]) {
                    const [above, below] = spaceAround(island, get(name))
                    compare(above, below, name + at)
                    if (name !== "micDot")
                        compare(get(name).height, island.chipHeight, name + at)
                }
                for (const name of ["desktopNumber", "glanceTime", "glanceUpdates", "historyChipText", "shelfCount"]) {
                    const [above, below] = spaceAroundDigits(island, get(name))
                    // An odd pixel can't be split; it goes below.
                    verify(below - above === 0 || below - above === 1, name + at + ": " + above + " above, " + below + " below")
                    compare(get(name).font.pointSize, get("glanceTime").font.pointSize, name + at)
                }
                // Nothing runs into its neighbour or off the end.
                const row = get("glanceRow"), chip = get("historyChip")
                const left = i => i.mapToItem(island, 0, 0).x, right = i => i.mapToItem(island, i.width, 0).x
                verify(left(row) >= 0, "row starts inside" + at)
                verify(right(row) <= left(chip), "row and chip" + at)
                verify(right(chip) <= left(ring), "chip and ring" + at)
                verify(right(ring) <= left(get("indicators")), "ring and indicators" + at)
            }
        }

        function test_line_height_matches_the_system_font() {
            const { island } = make(null)
            systemFont.font = Qt.application.font
            compare(island.lineHeight, Math.min(systemFont.height, L.lineMax(32)))
            if (Qt.application.font.pointSize > 0 && systemFont.height <= L.lineMax(32))
                fuzzyCompare(island.textPoints, Qt.application.font.pointSize, 0.001)
            // A line height of its own changes the text with it.
            island.wantedLine = 24
            systemFont.font.pointSize = island.textPoints
            fuzzyCompare(systemFont.height, 24, 1)
            compare(island.chipHeight, 24)
            island.barHeight = 33
            compare(island.chipHeight, 25)
            island.wantedLine = 0
            compare(island.lineHeight, Math.min(island.lineHeight, L.lineMax(33)))
        }

        function test_clock_never_runs_into_the_ring_on_the_narrowest_pill() {
            const { island } = make(null)
            island.idleWidth = 100
            island.battery = 81
            island.updates = 14
            island.weather = { temperature: -12, code: 0 }
            const ring = findChild(island, "batteryRing"), row = findChild(island, "glanceRow")
            for (const glances of [{ battery: true, time: true }, { battery: true, time: true, updates: true }, { battery: true, time: true, weather: true, updates: true }, { time: true, updates: true }]) {
                island.glances = glances
                island.refreshGlance()
                for (const [h, line] of [[24, 0], [29, 0], [29, 25], [48, 44]]) {
                    const at = JSON.stringify(glances) + " at " + h + " with line " + line
                    island.barHeight = h
                    island.wantedLine = line
                    waitForRendering(island, 100)
                    const right = () => row.mapToItem(island, row.width, 0).x
                    tryVerify(() => island.width === island.size.w && row.mapToItem(island, 0, 0).x >= 0
                              && right() <= (ring.visible ? ring.mapToItem(island, 0, 0).x : island.width), 5000, at)
                }
            }
        }

        function test_battery_glances_fit_the_narrowest_pill_data() {
            return [
                { tag: "low", show: { batteryLow: true }, battery: 12, plugged: false, state: "Discharging", kind: "batteryLow", detail: "plug in" },
                { tag: "charging", show: { batteryCharging: true }, battery: 62, plugged: true, state: "Charging", kind: "batteryCharging", detail: "1 h 20 min until full" },
                { tag: "plugged in", show: { batteryPlugged: true }, battery: 80, plugged: true, state: "Not charging", kind: "batteryPlugged", detail: "not charging" }
            ]
        }
        function test_battery_glances_fit_the_narrowest_pill(data) {
            const { island } = make(null)
            island.idleWidth = 100
            island.glances = Object.assign({ time: true, battery: true }, data.show)
            island.battery = data.battery
            island.charging = data.plugged
            island.batteryState = data.state
            island.batteryMinutes = 80
            for (const [h, line] of [[24, 0], [29, 0], [29, 25], [32, 0], [48, 44]]) {
                island.barHeight = h
                island.wantedLine = line
                island.refreshGlance()
                compare(island.glance.kind, data.kind)
                settle(island)
                const title = findChild(island, "glanceTitle")
                compare(title.text, data.battery + "%")
                compare(title.truncated, false, "at " + h)
                compare(findChild(island, "glanceDetail").text, data.detail)
                const row = findChild(island, "glanceRow")
                waitForRendering(island, 100)
                verify(row.mapToItem(island, 0, 0).x >= 0 && row.mapToItem(island, row.width, 0).x <= island.width,
                       row.width + " in " + island.width + " at " + h + " with line " + line)
                // The row takes the ring's place.
                compare(findChild(island, "batteryRing").visible, false)
            }
        }

        function test_low_battery_puts_a_mark_in_the_ring() {
            const { island } = make(null)
            island.glances = ({ time: true, battery: true })
            island.battery = 12
            island.charging = false
            island.refreshGlance()
            const ring = findChild(island, "batteryRing"), mark = findChild(island, "batteryWarning")
            // The time stays: only the ring changes.
            compare(island.glance.kind, "clock")
            tryCompare(ring, "visible", true)
            compare(findChild(island, "glanceTime").visible, true)
            compare(mark.visible, true)
            compare(mark.text, "!")
            settle(island)
            waitForRendering(island, 100)
            // Inside the ring, as high as the time's digits.
            const time = findChild(island, "glanceTime")
            const at = mark.mapToItem(island, 0, mark.baselineOffset)
            compare(at.y, time.mapToItem(island, 0, time.baselineOffset).y)
            const ringAt = ring.mapToItem(island, 0, 0)
            verify(at.x >= ringAt.x && at.x + mark.width <= ringAt.x + ring.width, at.x + " in ring at " + ringAt.x)
            island.battery = 15
            island.refreshGlance()
            compare(mark.visible, true)
            island.battery = 16
            island.refreshGlance()
            compare(mark.visible, false)
            island.battery = 12
            island.charging = true
            island.refreshGlance()
            compare(mark.visible, false)
            // The old warning is one of the overrides.
            island.charging = false
            island.glances = ({ time: true, battery: true, batteryLow: true })
            compare(island.glance.kind, "batteryLow")
            tryCompare(ring, "visible", false)
        }

        function test_switching_activity_shows_it_for_a_moment() {
            const { island } = make(null)
            // Long enough to look at it, even on a slow first run.
            island.activityFlashTime = 2500
            island.battery = 60
            island.glances = ({ time: true, battery: true, activityChange: true })
            island.desktops = desks(2)
            // Finding the first one isn't a switch.
            island.kdeActivity = ({ id: "1", name: "Work", icon: "" })
            compare(island.glance.kind, "clock")
            const flash = findChild(island, "flashActivity"), left = findChild(island, "glanceLeft")
            const row = findChild(island, "glanceRow")
            compare(flash.visible, false)
            island.kdeActivity = ({ id: "2", name: "Gaming", icon: "input-gaming" })
            compare(island.glance.kind, "activity")
            tryCompare(flash, "visible", true)
            compare(findChild(island, "flashActivityName").text, "Gaming")
            compare(findChild(island, "flashActivityIcon").source, "input-gaming")
            // The desktops on the left, the Activity on the right, and nothing else.
            compare(findChild(island, "flashPager").visible, true)
            compare(findChild(island, "flashDesktopPill1").visible, true)
            compare(findChild(island, "glancePager").visible, false)
            compare(findChild(island, "glanceTime").visible, false)
            compare(findChild(island, "batteryRing").visible, false)
            settle(island)
            waitForRendering(island, 100)
            const leftEnd = left.mapToItem(island, left.width, 0).x, flashAt = flash.mapToItem(island, 0, 0).x
            // Measured while it's still up.
            compare(flash.visible, true)
            verify(left.mapToItem(island, 0, 0).x >= 12 && leftEnd < flashAt, leftEnd + " < " + flashAt)
            verify(flash.mapToItem(island, flash.width, 0).x <= island.width - 12)
            // A rename isn't a switch either; the moment ends on its own.
            tryVerify(() => island.glance.kind === "clock", 3000)
            island.kdeActivity = ({ id: "2", name: "Games", icon: "" })
            compare(island.glance.kind, "clock")
            tryCompare(findChild(island, "glanceTime"), "visible", true)
            // Off, a switch changes nothing; with one desktop there's no pager.
            island.glances = ({ time: true, battery: true })
            island.kdeActivity = ({ id: "1", name: "Work", icon: "" })
            compare(island.glance.kind, "clock")
            island.glances = ({ time: true, battery: true, activityChange: true })
            island.desktops = [desks(1)[0]]
            island.kdeActivity = ({ id: "2", name: "Games", icon: "" })
            compare(island.glance.kind, "activity")
            tryCompare(flash, "visible", true)
            compare(findChild(island, "flashPager").visible, false)
        }

        function test_switching_desktop_without_the_pager_shows_the_desktops_alone() {
            const { island } = make(null)
            // Long enough to look at it, even on a slow first run.
            island.activityFlashTime = 1500
            island.battery = 60
            island.glances = ({ time: true, battery: true, activityChange: true })
            island.kdeActivity = ({ id: "1", name: "Work", icon: "" })
            // Finding them isn't a switch, and switching does nothing unless chosen.
            island.desktops = desks(1)
            island.desktops = desks(2)
            compare(island.glance.kind, "clock")
            island.glances = ({ time: true, battery: true, activityChange: true, desktopChange: true })
            island.desktops = desks(3)
            compare(island.glance.kind, "desktopSwitch")
            const middle = findChild(island, "flashPagerMiddle")
            tryCompare(middle, "visible", true)
            tryCompare(findChild(island, "flashMiddleDesktopPill2"), "color", island.palette.accent)
            // Only the desktops: no Activity, time, battery or override text.
            for (const name of ["flashActivity", "flashPager", "glanceTime", "batteryRing", "glanceIcon", "glanceTitle"])
                compare(findChild(island, name).visible, false, name)
            settle(island)
            waitForRendering(island, 100)
            const centre = middle.mapToItem(island, middle.width / 2, 0).x
            verify(Math.abs(centre - island.width / 2) <= 1, centre + " vs " + island.width / 2)
            tryVerify(() => island.glance.kind === "clock", 3000)
            tryCompare(middle, "visible", false)
            tryCompare(findChild(island, "glanceTime"), "visible", true)
        }

        function test_switching_desktop_with_the_pager_shows_the_idle_island() {
            const { island } = make(null)
            island.activityFlashTime = 1500
            island.battery = 10
            island.charging = false
            island.glances = ({ time: true, desktops: true, desktopChange: true })
            island.desktops = desks(1)
            // Hidden behind a window, a switch brings the idle island out for the moment, pager and all.
            island.dodge = true
            island.windowsBehind = bigWindow
            compare(island.tucked, true)
            island.desktops = desks(2)
            compare(island.glance.kind, "clock")
            compare(island.tucked, false)
            tryCompare(island, "height", island.barHeight)
            tryCompare(findChild(island, "glancePager"), "visible", true)
            compare(findChild(island, "flashPagerMiddle").visible, false)
            tryCompare(island, "tucked", true, 3000)
            // From the ultra-compact layout too.
            island.miniWhenHidden = true
            compare(island.mini, true)
            island.desktops = desks(3)
            compare(island.mini, false)
            tryCompare(island, "height", island.barHeight)
            tryCompare(island, "mini", true, 3000)
            // Not from behind a full-screen app.
            island.coveredByFullScreen = true
            island.desktops = desks(1)
            compare(island.tucked, true)
            island.coveredByFullScreen = false
            tryVerify(() => !island.desktopFlash, 3000)
            // Out in the open, an override gives way for the moment, so the pager can be seen.
            island.windowsBehind = []
            island.glances = ({ time: true, desktops: true, desktopChange: true, batteryLow: true })
            compare(island.glance.kind, "batteryLow")
            island.desktops = desks(2)
            compare(island.glance.kind, "clock")
            tryCompare(findChild(island, "glancePager"), "visible", true)
            tryVerify(() => island.glance.kind === "batteryLow", 3000)
        }

        function test_activity_flash_is_as_wide_for_every_activity() {
            const { island } = make(null)
            island.activityFlashTime = 1500
            island.glances = ({ time: true, activityChange: true })
            island.desktops = desks(1)
            island.activityNames = ["Art", "Gaming station", "Work"]
            island.kdeActivity = ({ id: "1", name: "Work", icon: "" })
            const flash = findChild(island, "flashActivity"), name = findChild(island, "flashActivityName")
            const icon = findChild(island, "flashActivityIcon")
            // A short name gets the room of the longest one, with the icon and name at its right end.
            island.kdeActivity = ({ id: "2", name: "Art", icon: "" })
            tryCompare(flash, "visible", true)
            settle(island)
            const first = { island: island.width, flash: flash.width }
            verify(Math.abs(name.mapToItem(flash, name.width, 0).x - flash.width) <= 0.5, "the name ends at the right")
            verify(icon.mapToItem(flash, 0, 0).x > 20, "the room left over is on the left")
            tryVerify(() => island.glance.kind === "clock", 3000)
            // The long one: the same size.
            island.kdeActivity = ({ id: "3", name: "Gaming station", icon: "" })
            tryCompare(flash, "visible", true)
            settle(island)
            compare(flash.width, first.flash)
            compare(island.width, first.island)
            verify(name.width >= name.implicitWidth, name.width + " vs " + name.implicitWidth)
            verify(Math.abs(name.mapToItem(flash, name.width, 0).x - flash.width) <= 0.5)
            tryVerify(() => island.glance.kind === "clock", 3000)
            // Without the list, as wide as its own name.
            island.activityNames = []
            island.kdeActivity = ({ id: "2", name: "Art", icon: "" })
            tryCompare(flash, "visible", true)
            verify(flash.width < first.flash, flash.width + " vs " + first.flash)
        }

        function test_turn_dots_stay_below_the_title() {
            const { island } = make({ track: "gypq" }, true)
            for (const h of [24, 29, 32, 48]) {
                island.barHeight = h
                tryCompare(island, "height", h)
                const dots = findChild(island, "dots")
                const title = findChild(island, "compactTitle")
                tryVerify(() => title.mapToItem(island, 0, title.height).y <= dots.mapToItem(island, 0, 0).y, 1000, "at " + h)
            }
        }

        function test_closed_music_and_timer_are_centered() {
            const music = make({}).island
            const timer = make(null, true).island
            for (const [h, line] of [[24, 0], [29, 0], [29, 25], [32, 0], [48, 44]]) {
                const at = " at " + h + " with line " + line
                for (const island of [music, timer]) {
                    island.barHeight = h
                    island.wantedLine = line
                    tryCompare(island, "height", h)
                }
                const title = findChild(music, "compactTitleText"), bars = findChild(music, "bars")
                tryVerify(() => { const [above, below] = spaceAround(music, bars); return above === below }, 1000, "bars" + at)
                compare(bars.height, music.chipHeight)
                tryVerify(() => Math.abs(title.mapToItem(music, 0, title.baselineOffset).y % 1) < 0.01, 1000, "title settles" + at)
                for (const [island, text] of [[music, title], [timer, findChild(timer, "timerText")]]) {
                    const [above, below] = spaceAroundDigits(island, text)
                    verify(below - above === 0 || below - above === 1, text.objectName + at + ": " + above + " above, " + below + " below")
                }
                const box = findChild(music, "compactTitle")
                verify(box.mapToItem(music, box.width, 0).x < bars.mapToItem(music, 0, 0).x)
            }
        }

        function test_battery_ring_tooltip() {
            const { island } = make(null)
            island.battery = 82
            island.charging = true
            island.batteryState = "Charging"
            island.batteryMinutes = 80
            island.refreshGlance()
            const ring = findChild(island, "batteryRing")
            tryCompare(ring, "visible", true)
            settle(island)
            waitForRendering(island)
            compare(ring.tip, "82% · Charging · 1 h 20 min until full")
            mouseMove(ring, ring.width / 2, ring.height / 2)
            tryCompare(ring, "tipShown", true)
            // Hovering the ring doesn't open anything.
            compare(island.open, false)
            island.batteryState = "Discharging"
            island.batteryMinutes = 125
            compare(ring.tip, "82% · 2 h 5 min left")
            island.batteries = [{ percent: 100, state: "Full", minutes: -1 }, { percent: 77, state: "Discharging", minutes: 80 }]
            compare(ring.tip, "Total: 82% · 2 h 5 min left\nBattery 1: 100% · Fully charged\nBattery 2: 77% · 1 h 20 min left")
        }

        function test_battery_ring_colour_data() {
            return [
                { tag: "on battery", battery: 60, plugged: false, state: "Discharging", inverted: false },
                { tag: "charging", battery: 60, plugged: true, state: "Charging", inverted: true },
                { tag: "charging at 99%", battery: 99, plugged: true, state: "Charging", inverted: true },
                { tag: "charging at 100%", battery: 100, plugged: true, state: "Charging", inverted: false },
                { tag: "full", battery: 100, plugged: true, state: "Full", inverted: false },
                { tag: "held at a charge limit", battery: 80, plugged: true, state: "Not charging", inverted: false },
                { tag: "just unplugged", battery: 60, plugged: false, state: "Charging", inverted: false }
            ]
        }

        function test_battery_ring_colour(data) {
            const { island } = make(null)
            island.battery = data.battery
            island.charging = data.plugged
            island.batteryState = data.state
            island.refreshGlance()
            const level = findChild(findChild(island, "batteryRing"), "batteryLevel")
            verify(level)
            for (const [accent, inverse] of [["#aa0000", "#55ffff"], ["#0a84ff", "#f57b00"]]) {
                island.palette.accent = accent
                tryVerify(() => Qt.colorEqual(level.strokeColor, data.inverted ? inverse : accent), 1000, accent + " gave " + level.strokeColor)
            }
        }

        function test_battery_ring_drains_clockwise() {
            const { island } = make(null)
            island.battery = 75
            island.refreshGlance()
            const ring = findChild(island, "batteryRing")
            tryCompare(ring, "visible", true)
            settle(island)
            const level = findChild(ring, "batteryLevel")
            const arc = level.pathElements[0]
            compare(arc.objectName, "batteryArc")
            compare(arc.startAngle, -90)
            tryCompare(arc, "sweepAngle", -270)
            // The gap is from 12 to 3 o'clock; the other three quarters are filled.
            island.palette.accent = "#0a84ff"
            waitForRendering(island)
            const at = (dx, dy) => {
                const p = ring.mapToItem(island, ring.width * (7 + dx * 3.9) / 14, ring.height * (7 + dy * 3.9) / 14)
                return grabImage(island).pixel(Math.floor(p.x), Math.floor(p.y))
            }
            const blue = c => c.b > 0.5 && c.b > c.r + 0.3
            tryVerify(() => blue(at(1, 1)) && blue(at(-1, 1)) && blue(at(-1, -1)) && !blue(at(1, -1)))
        }

        function test_history_chip_hidden_outside_glances() {
            const { island } = make(null)
            island.newNotifications = 3
            island.idleMode = "animation"
            compare(findChild(island, "historyChip").visible, false)
            island.idleMode = "nothing"
            compare(findChild(island, "historyChip").visible, false)
        }

        function test_history_chip_hidden_off_idle() {
            const { island } = make({})
            island.newNotifications = 3
            compare(island.mode, "compact")
            compare(findChild(island, "historyChip").visible, false)
        }

        function test_history_chip_widens_idle() {
            const { island } = make(null)
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.calendar = { upNext: () => [{ title: "Quarterly planning review with the whole design team", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false }] }
            island.refreshGlance()
            tryCompare(island, "width", island.px(230))
            island.newNotifications = 3
            tryVerify(() => island.width > island.px(230))
            settle(island)
            const chip = findChild(island, "historyChip")
            const row = findChild(island, "glanceRow")
            const chipX = chip.mapToItem(island, 0, 0).x
            const rowEnd = row.mapToItem(island, row.width, 0).x
            verify(chipX >= rowEnd, chipX + " >= " + rowEnd)
            // The event stays in the island's middle.
            const rowMiddle = row.mapToItem(island, row.width / 2, 0).x
            verify(Math.abs(rowMiddle - island.width / 2) <= 1, rowMiddle + " vs " + island.width / 2)
        }

        function test_pills_give_way_to_overrides() {
            const { island } = makePills({ position: 0, length: 200000000 }, true, 2)
            island.newNotifications = 1
            settle(island)
            for (const name of ["musicPill", "timerPill", "jobsPill", "historyChip"])
                compare(findChild(island, name).visible, true, name)
            island.todos = { nextOpen: { id: "t", text: "Send invoice" } }
            island.refreshGlance()
            compare(island.glance.kind, "todo")
            // Under a task they keep their places, unseen; new notifications stay.
            const shows = name => { let o = 1; for (let it = findChild(island, name); it && it !== island; it = it.parent) o *= it.visible ? it.opacity : 0; return o > 0 }
            for (const name of ["musicPill", "timerPill", "jobsPill"])
                tryVerify(() => !shows(name), 1000, name)
            tryVerify(() => shows("historyChip"), 2000)
            settle(island)
            compare(island.width, island.sizes.idle.w)
            island.todos = null
            island.refreshGlance()
            tryVerify(() => shows("musicPill"))
        }

        function test_preview_shows_every_glance_thats_on() {
            const { island } = make(null)
            island.activityPills = true
            island.idleWidth = 100
            island.battery = -1
            island.glances = ({ time: true, weather: true, updates: true, activity: true, desktops: true, battery: true, todo: true })
            island.todos = { nextOpen: { id: "t", text: "Send invoice" } }
            island.refreshGlance()
            compare(island.glance.kind, "todo")
            settle(island)
            const width = island.width
            island.previewGlances = true
            // No override, and all of them, with or without something to show.
            compare(island.glance.kind, "clock")
            settle(island)
            const shown = ["glanceActivity", "glancePager", "glanceTime", "glanceWeather", "glanceUpdates", "musicPill", "timerPill", "jobsPill", "historyChip", "batteryRing"]
            for (const name of shown)
                tryCompare(findChild(island, name), "visible", true, 1000, name)
            compare(findChild(island, "glanceActivity").text, "Activity")
            compare(findChild(island, "glanceWeather").text, "–°")
            compare(findChild(island, "glanceUpdates").text, "0")
            compare(findChild(island, "timerPillText").text, "0:00")
            verify(findChild(island, "desktopPill2") !== null)
            compare(findChild(island, "glanceTodoCheck").visible, false)
            verify(island.width > width)
            // Each in its section, none running into the next.
            const row = ["glanceLeft", "glanceRow", "glanceRight"].map(n => findChild(island, n))
            compare(row[0].mapToItem(island, 0, 0).x, 12)
            for (let i = 1; i < row.length; ++i)
                verify(row[i].mapToItem(island, 0, 0).x >= row[i - 1].mapToItem(island, row[i - 1].width, 0).x + 7, row[i].objectName)
            // Only those that are on.
            island.pills = ({ music: false, timer: true, jobs: true })
            compare(findChild(island, "musicPill").visible, false)
            island.glances = Object.assign({}, island.glances, { notifications: false, weather: false })
            compare(findChild(island, "historyChip").visible, false)
            compare(findChild(island, "glanceWeather").visible, false)
            // An animation gives way to it too, and it brings the island out.
            island.idleAnimation = "builtin:aurora"
            island.idleMode = "animation"
            compare(findChild(island, "idleArt").visible, false)
            compare(findChild(island, "glanceTime").visible, true)
            island.coveredByFullScreen = true
            compare(island.tucked, false)
            island.previewGlances = false
            compare(island.tucked, true)
            island.coveredByFullScreen = false
            compare(findChild(island, "glanceTime").visible, false)
        }

        // Like the other glances, they can go anywhere, or nowhere.
        function test_history_chip_can_move() {
            const { island } = make(null)
            island.battery = 60
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.newNotifications = 2
            island.glanceLayout = L.glanceLayout(JSON.stringify({ left: ["notifications"], center: ["time"], right: ["battery"] }))
            island.refreshGlance()
            const chip = findChild(island, "historyChip")
            tryCompare(chip, "visible", true)
            settle(island)
            compare(chip.mapToItem(island, 0, 0).x, 12)
            const time = findChild(island, "glanceTime")
            verify(chip.mapToItem(island, chip.width, 0).x < time.mapToItem(island, 0, 0).x)
            // It still opens the Notifications tab.
            mouseClick(chip)
            compare(island.open, true)
            compare(island.requestedTab, "notifications")
            island.open = false
            tryCompare(island, "mode", "idle")
            // Over an override glance it stays where it is, as the pills do.
            island.todos = { nextOpen: { id: "t", text: "Send invoice" } }
            island.refreshGlance()
            compare(island.glance.kind, "todo")
            tryCompare(chip, "visible", true)
            island.glances = Object.assign({ notifications: false }, island.glances)
            compare(chip.visible, false)
        }

        function test_history_chip_beside_battery_ring() {
            const { island } = make(null)
            island.battery = 60
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.refreshGlance()
            island.newNotifications = 3
            const ring = findChild(island, "batteryRing")
            const chip = findChild(island, "historyChip")
            tryCompare(chip, "visible", true)
            verify(ring.visible)
            settle(island)
            waitForRendering(island, 100)
            verify(chip.mapToItem(island, chip.width, 0).x + 5 <= ring.mapToItem(island, 0, 0).x)
        }

        function test_timer_only_is_compact() {
            const { island } = make(null, true)
            compare(island.mode, "compact")
            compare(island.activity, "timer")
            compare(findChild(island, "timerText").text, "4:32")
            compare(findChild(island, "dots").visible, false)
        }

        // Several timers: the one that ends first, "+N" for the others, and a row each on hover.
        function test_several_timers() {
            const { island } = make(null)
            const timers = createTemporaryObject(timersComp, island)
            island.timers = timers
            island.timer = Qt.binding(() => timers.soonest)
            timers.start(10, "Tea")
            timers.start(3)
            compare(island.activity, "timer")
            compare(island.mode, "compact")
            compare(island.timerCount, 2)
            compare(findChild(island, "timerText").text, "3:00")
            const more = findChild(island, "timerMore")
            tryCompare(more, "visible", true)
            compare(more.text, "+1")
            mouseMove(island, island.width / 2, island.height / 2)
            tryCompare(island, "mode", "peek")
            tryCompare(island, "height", 22 + 2 * 42)
            compare(findChild(island, "timersList").visible, true)
            compare(findChild(island, "peekTimerToggle").visible, false)
            compare(findChild(island, "peekTimerTime-0").text, "10:00")
            compare(findChild(island, "peekTimerTime-1").text, "3:00")
            mouseClick(findChild(island, "peekTimerToggle-0"))
            compare(timers.timers[0].paused, true)
            // One left: as before.
            timers.remove(timers.timers[1])
            compare(island.timerCount, 1)
            compare(findChild(island, "timersList").visible, false)
            tryCompare(island, "height", 60)
            // The right-click menu's timers start another.
            island.pickMenu("timers", 5)
            compare(timers.count, 2)
        }

        function test_cycles_between_activities() {
            const { island } = make({}, true)
            compare(island.activities, ["music", "timer"])
            compare(island.activity, "music")
            compare(findChild(island, "dots").visible, true)
            tryCompare(island, "activity", "timer", 1000)
            tryCompare(island, "activity", "music", 1000)
        }

        function test_swipe_switches_and_pauses_cycle() {
            const { island } = make({}, true)
            island.cycleInterval = 60000
            mouseWheel(island, 10, 10, -120, 0)
            compare(island.activity, "timer")
            compare(island.cyclePaused, true)
            wait(400)
            mouseWheel(island, 10, 10, 120, 0)
            compare(island.activity, "music")
        }

        function test_one_swipe_is_one_step() {
            const { island } = make({}, true)
            island.cycleInterval = 60000
            // A touchpad swipe arrives as a burst of wheel events, including momentum after lift-off.
            for (let i = 0; i < 8; ++i)
                mouseWheel(island, 10, 10, -60, 0)
            compare(island.activity, "timer")
            wait(400)
            mouseWheel(island, 10, 10, -120, 0)
            compare(island.activity, "music")
        }

        SignalSpy { id: volumeSpy; signalName: "volumeStep" }

        function test_scroll_up_down_changes_volume() {
            const { island } = make({})
            volumeSpy.target = island
            volumeSpy.clear()
            mouseWheel(island, 10, 10, 0, 120)
            compare(volumeSpy.count, 1)
            compare(volumeSpy.signalArguments[0][0], 1)
            mouseWheel(island, 10, 10, 0, -240)
            compare(volumeSpy.signalArguments[1][0], -2)
            // Small touchpad deltas add up to one step.
            mouseWheel(island, 10, 10, 0, 60)
            compare(volumeSpy.count, 2)
            mouseWheel(island, 10, 10, 0, 60)
            compare(volumeSpy.count, 3)
            // Scrolling never switches the turn.
            compare(island.activity, "music")
        }

        function test_scroll_idle_changes_volume() {
            const { island } = make(null)
            volumeSpy.target = island
            volumeSpy.clear()
            mouseWheel(island, 10, 10, 0, 120)
            compare(volumeSpy.count, 1)
        }

        function test_scroll_idle_can_be_turned_off() {
            const { island } = make(null)
            volumeSpy.target = island
            volumeSpy.clear()
            island.idleScroll = false
            mouseWheel(island, 10, 10, 0, 120)
            compare(volumeSpy.count, 0)
        }
        function test_scroll_over_music_works_with_idle_scroll_off() {
            const { island } = make()
            volumeSpy.target = island
            volumeSpy.clear()
            island.idleScroll = false
            mouseWheel(island, 10, 10, 0, 120)
            compare(volumeSpy.count, 1)
        }
        // Volume only on music's own view and, when that's on, the idle island: not the jobs' list.
        function test_scroll_on_the_jobs_list_leaves_the_volume() {
            const { island } = make(null)
            island.activityPills = true
            island.glances = ({ time: true, jobsOverride: true })
            island.jobs = { shown: [{ id: "3", startMs: 0, title: "Downloading", descriptionValue2: "/tmp/big.iso", percent: 40 }], count: 1, percent: 40 }
            island.refreshGlance()
            settle(island)
            volumeSpy.target = island
            volumeSpy.clear()
            const title = findChild(island, "glanceTitle")
            mouseMove(title, title.width / 2, title.height / 2)
            mouseWheel(title, title.width / 2, title.height / 2, 0, -120)
            tryCompare(island, "mode", "peek", 1500)
            compare(island.activity, "jobs")
            mouseWheel(island, island.width / 2, island.height / 2, 0, 120)
            mouseWheel(island, island.width / 2, island.height / 2, 0, -120)
            compare(volumeSpy.count, 0)
        }

        // A new job behind a window: the island comes out with it for a moment, then goes back.
        function test_a_new_job_comes_out_for_a_moment() {
            const { island } = make(null)
            island.glances = ({ time: true, jobsOverride: true })
            island.jobFlashTime = 800
            island.dodge = true
            island.windowsBehind = bigWindow
            island.miniWhenHidden = true
            tryCompare(island, "shownMini", true, 2000)
            compare(island.mini, true)
            island.jobs = { shown: [{ id: "3", startMs: 0, title: "Downloading", descriptionValue2: "/tmp/big.iso", percent: 40 }], count: 1, percent: 40 }
            island.refreshGlance()
            compare(island.jobFlash, true)
            compare(island.mini, false)
            tryVerify(() => island.shownGlance.kind === "jobs" && !island.shownMini, 3000)
            // Then back, the job still going on.
            tryCompare(island, "jobFlash", false, 3000)
            compare(island.mini, true)
            tryCompare(island, "shownMini", true, 3000)
            // The same job's progress brings it no further; another job does.
            island.jobs = { shown: [{ id: "3", startMs: 0, title: "Downloading", descriptionValue2: "/tmp/big.iso", percent: 60 }], count: 1, percent: 60 }
            compare(island.jobFlash, false)
            island.jobs = { shown: [{ id: "3", startMs: 0, title: "Downloading", percent: 60 }, { id: "4", startMs: 0, title: "Copying", percent: 5 }], count: 2, percent: 30 }
            compare(island.jobFlash, true)
        }

        function test_scroll_over_timer_changes_minutes() {
            const { island, timer } = make(null, true)
            volumeSpy.target = island
            volumeSpy.clear()
            compare(island.activity, "timer")
            mouseWheel(island, 10, 10, 0, 120)
            compare(timer.addedMinutes, 1)
            mouseWheel(island, 10, 10, 0, -360)
            compare(timer.addedMinutes, -2)
            compare(volumeSpy.count, 0)
        }

        function test_scroll_ignored_while_open() {
            const { island } = make({})
            volumeSpy.target = island
            volumeSpy.clear()
            island.open = true
            mouseWheel(island, 10, 10, 0, 120)
            compare(volumeSpy.count, 0)
        }

        function test_middle_click_plays_and_pauses() {
            const { island } = make({})
            mouseClick(island, 10, 10, Qt.MiddleButton)
            compare(stage.calls.playPause, 1)
            wait(400)
            compare(island.open, false)
        }

        function test_click_on_music_opens_at_once() {
            const { island } = make({})
            mouseClick(island, 10, 10)
            compare(island.open, true)
            compare(stage.calls.next, 0)
        }

        function test_click_without_music_opens_at_once() {
            const { island } = make(null)
            mouseClick(island, 10, 10)
            compare(island.open, true)
        }

        function test_peek_seek_bar_jumps() {
            const { island } = make({ position: 0, length: 200000000 })
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            tryCompare(island, "height", 60)
            const seek = findChild(island, "peekSeekArea")
            verify(findChild(island, "peekSeek").visible)
            mouseClick(seek, seek.width / 2, seek.height / 2)
            compare(island.player.position, 100000000)
            // Seeking never opens the panel.
            wait(400)
            compare(island.open, false)
        }

        function test_peek_seek_bar_drags() {
            const { island } = make({ position: 0, length: 200000000 })
            mouseMove(island, 10, 10)
            tryCompare(island, "height", 60)
            const seek = findChild(island, "peekSeekArea")
            const bar = findChild(island, "peekSeek")
            const x = Math.round(seek.width / 4)
            mousePress(seek, 2, seek.height / 2)
            mouseMove(seek, x, seek.height / 2)
            // The bar follows the pointer before the player is told.
            compare(bar.fraction, x / seek.width)
            compare(island.player.position, 0)
            mouseRelease(seek, x, seek.height / 2)
            compare(island.player.position, Math.round(x / seek.width * 200000000))
            compare(bar.dragFraction, -1)
        }

        // Music, the timer and jobs as small pills on the idle island.
        function makePills(props, withTimer, jobs) {
            const made = make(props, withTimer)
            made.island.activityPills = true
            made.island.battery = 60
            made.island.desktops = desks(1)
            made.island.glances = ({ time: true, battery: true, desktops: true })
            if (jobs)
                made.island.jobs = jobsOf(jobs)
            made.island.refreshGlance()
            return made
        }
        // Where the pills that show start and end, in the island.
        function pillSpan(island) {
            const shown = ["musicPill", "timerPill", "jobsPill"].map(n => findChild(island, n)).filter(p => p.visible)
            return { start: Math.min(...shown.map(p => p.mapToItem(island, 0, 0).x)), end: Math.max(...shown.map(p => p.mapToItem(island, p.width, 0).x)) }
        }
        function settle(island) {
            // What the idle island shows is laid out a frame later, and the width follows it.
            // And done changing over to or from an override.
            tryVerify(() => island.changePhase === "", 2000)
            waitForRendering(island, 100)
            tryVerify(() => island.width === island.size.w && island.height === island.size.h)
            waitForRendering(island, 100)
        }

        function test_pills_leave_the_idle_island_as_it_is() {
            const { island } = makePills({ position: 0, length: 200000000 }, true, 2)
            island.newNotifications = 2
            tryCompare(findChild(island, "historyChip"), "visible", true)
            settle(island)
            compare(island.mode, "idle")
            compare(island.activities, [])
            for (const name of ["glanceTime", "glancePager", "batteryRing", "musicPill", "timerPill", "jobsPill"])
                compare(findChild(island, name).visible, true, name)
            compare(findChild(island, "pillBars").running, true)
            compare(findChild(island, "timerPillText").text, "4:32")
            compare(findChild(island, "jobsPillText").text, "2 · 57%")
            // In order, without touching each other or anything else.
            const row = ["glanceLeft", "glanceRow", "musicPill", "timerPill", "jobsPill", "historyChip", "batteryRing"].map(name => findChild(island, name))
            for (let i = 1; i < row.length; ++i) {
                const end = row[i - 1].mapToItem(island, row[i - 1].width, 0).x, start = row[i].mapToItem(island, 0, 0).x
                verify(start - end >= 5, row[i - 1].objectName + " ends at " + end + ", " + row[i].objectName + " starts at " + start)
            }
            verify(row[6].mapToItem(island, row[6].width, 0).x <= island.width)
            // Rounded, and as tall as the desktops beside the time.
            const pill = findChild(island, "timerPill").children.find(c => c.radius !== undefined)
            compare([pill.height, pill.radius], [island.chipHeight, island.chipHeight / 2])
            // Each is only there for as long as it's going on.
            island.jobs = jobsOf(0)
            compare(findChild(island, "jobsPill").visible, false)
            island.timer = null
            compare(findChild(island, "timerPill").visible, false)
            island.player = null
            compare(findChild(island, "musicPill").visible, false)
            compare(island.shownGlances.right, ["notifications", "battery"])
        }

        function test_each_pill_can_be_left_out() {
            const { island } = makePills({ position: 0, length: 200000000 }, true, 2)
            settle(island)
            island.pills = ({ music: false, timer: true, jobs: true })
            compare(island.goingOn, ["timer", "jobs"])
            compare(findChild(island, "musicPill").visible, false)
            compare(findChild(island, "timerPill").visible, true)
            compare(island.wantsLevel, false)
            island.pills = ({ music: true, timer: false, jobs: false })
            compare(island.goingOn, ["music"])
            compare(findChild(island, "timerPill").visible, false)
            compare(findChild(island, "jobsPill").visible, false)
            compare(island.wantsLevel, true)
            island.pills = ({ music: false, timer: false, jobs: false })
            compare(island.shownGlances.right, ["battery"])
            settle(island)
            compare(island.width, island.size.w)
            // Taking the island's place, they're all there whatever the pills say.
            island.activityPills = false
            compare(island.goingOn, ["music", "timer", "jobs"])
        }

        function test_pointing_at_a_pill_opens_its_peek_data() {
            return [{ tag: "music", w: 390, h: 60 }, { tag: "timer", w: 330, h: 60 }, { tag: "jobs", w: 360, h: 22 + 2 * 42 }]
        }
        function test_pointing_at_a_pill_opens_its_peek(data) {
            const { island } = makePills({ position: 0, length: 200000000 }, true, 2)
            settle(island)
            compare(island.peekDelay, 400)
            const modes = []
            island.modeChanged.connect(() => modes.push(island.mode))
            // Not from anywhere else.
            mouseMove(findChild(island, "glanceTime"))
            wait(600)
            compare(island.mode, "idle")
            const pill = findChild(island, data.tag + "Pill"), shape = findChild(island, data.tag + "PillShape")
            // Not from just above or below the pill, though that's still the island.
            verify(shape.height < pill.height - 2)
            mouseMove(pill, pill.width / 2, (pill.height - shape.height) / 4)
            wait(600)
            compare(island.mode, "idle")
            compare(island.pointedAt, "")
            mouseMove(pill, pill.width / 2, pill.height / 2)
            wait(250)
            compare(island.mode, "idle")
            tryCompare(island, "mode", "peek", 400)
            compare(island.activity, data.tag)
            tryCompare(island, "width", data.w)
            tryCompare(island, "height", data.h)
            // It stays while the pointer's anywhere on it, and then goes straight back.
            mouseMove(island, 20, 20)
            wait(500)
            compare(island.mode, "peek")
            mouseMove(stage, 2, stage.height - 2)
            tryCompare(island, "mode", "idle")
            compare(modes, ["peek", "idle"])
            compare(island.peeking, "")
        }

        // Jobs are a new list every second: that mustn't start the wait over.
        function test_pointing_at_a_pill_isnt_interrupted_by_updates() {
            const { island } = makePills({ position: 0, length: 200000000 }, true, 2)
            settle(island)
            const pill = findChild(island, "jobsPill")
            mouseMove(pill, pill.width / 2, pill.height / 2)
            for (let i = 0; i < 5; ++i) {
                wait(60)
                island.jobs = Object.assign({}, jobsOf(2), { percent: 58 + i })
                compare(findChild(island, "jobsPill"), pill)
            }
            compare(island.mode, "idle")
            tryCompare(island, "mode", "peek", 350)
            compare(island.activity, "jobs")
        }

        function test_moving_between_pills_starts_the_wait_again() {
            const { island } = makePills({ position: 0, length: 200000000 }, true, 0)
            settle(island)
            const music = findChild(island, "musicPill"), timer = findChild(island, "timerPill")
            mouseMove(music, music.width / 2, music.height / 2)
            wait(250)
            mouseMove(timer, timer.width / 2, timer.height / 2)
            compare(island.pointedAt, "timer")
            wait(250)
            compare(island.mode, "idle")
            tryCompare(island, "mode", "peek", 400)
            compare(island.activity, "timer")
            // Leaving one in time opens nothing.
            mouseMove(stage, 2, stage.height - 2)
            tryCompare(island, "mode", "idle")
            settle(island)
            mouseMove(music, music.width / 2, music.height / 2)
            wait(150)
            mouseMove(stage, 2, stage.height - 2)
            wait(500)
            compare(island.mode, "idle")
        }

        // Pausing from its peek leaves both, so that it can be played again from there. How long
        // it has a player for is PlayerSource's (pauseTimeoutMs).
        function test_paused_music_keeps_its_pill() {
            const { island, fake } = makePills({ position: 0, length: 200000000 })
            settle(island)
            const pill = findChild(island, "musicPill"), bars = findChild(island, "pillBars")
            compare(island.wantsLevel, true)
            mouseMove(pill, pill.width / 2, pill.height / 2)
            tryCompare(island, "mode", "peek", 1000)
            island.player = Object.assign({}, fake, { playbackStatus: L.Status.Paused })
            wait(100)
            compare(island.mode, "peek")
            compare(island.activity, "music")
            mouseMove(stage, 2, stage.height - 2)
            tryCompare(island, "mode", "idle")
            compare(pill.visible, true)
            compare(bars.running, false)
            // Nothing's measured for bars that don't move.
            compare(island.wantsLevel, false)
            island.player = Object.assign({}, fake, { playbackStatus: L.Status.Playing })
            tryCompare(bars, "running", true)
            // Its peek goes with it.
            settle(island)
            mouseMove(pill, pill.width / 2, pill.height / 2)
            tryCompare(island, "mode", "peek", 1000)
            island.player = null
            compare(island.mode, "idle")
            compare(island.peeking, "")
            compare(pill.visible, false)
        }

        function test_clicking_a_pill_opens_the_panel() {
            const { island } = makePills({ position: 0, length: 200000000 }, true, 0)
            settle(island)
            mouseClick(findChild(island, "timerPill"))
            compare(island.open, true)
            // It doesn't come back as a peek.
            compare(island.peeking, "")
            island.open = false
            wait(100)
            compare(island.mode, "idle")
        }

        function test_pills_fit_whatever_else_shows_data() {
            return [{ tag: "narrow", idleWidth: 100 }, { tag: "yours", idleWidth: 279 }, { tag: "animation", idleMode: "animation" }, { tag: "nothing", idleMode: "nothing" }]
        }
        function test_pills_fit_whatever_else_shows(data) {
            const { island } = makePills({ position: 0, length: 200000000 }, true, 3)
            if (data.idleWidth)
                island.idleWidth = data.idleWidth
            if (data.idleMode) {
                island.idleAnimation = "builtin:aurora"
                island.idleMode = data.idleMode
            }
            settle(island)
            const pills = findChild(island, "musicPill")
            compare(pills.visible, true)
            const { start, end } = pillSpan(island)
            verify(start >= 12 && end <= island.width - 8, start + " to " + end + " of " + island.width)
            if (data.idleMode === "animation") {
                const art = findChild(island, "idleArt")
                verify(art.mapToItem(island, art.width, 0).x <= start)
            } else if (!data.idleMode) {
                const row = findChild(island, "glanceRow"), ring = findChild(island, "batteryRing")
                verify(row.mapToItem(island, row.width, 0).x <= start)
                verify(end <= ring.mapToItem(island, 0, 0).x)
            }
            // The width is the same while an alert shows, and after it.
            const idle = island.sizes.idle.w
            island.showAlert({ kind: "volume", value: 40, muted: false }, 400)
            tryCompare(pills, "visible", false)
            compare(island.sizes.idle.w, idle)
            tryCompare(island, "mode", "idle", 3000)
            compare(island.restingRect.width, idle)
        }

        // Its size can be worked out after the alert has gone, but before the mode has changed: which
        // comes first can change as the pointer moves onto it or off it.
        function test_closing_an_alert_never_looks_for_it() {
            failOnWarning(/TypeError/)
            for (const pills of [true, false]) {
                for (const props of [null, { position: 0, length: 200000000 }]) {
                    const { island } = make(props, true)
                    island.activityPills = pills
                    island.battery = 60
                    island.jobs = jobsOf(1)
                    for (const alert of [{ kind: "job", ok: true, title: "Done", body: "a file", folder: "" }, { kind: "volume", value: 40, muted: false }]) {
                        island.showAlert(alert, 150)
                        tryCompare(island, "mode", "alert")
                        island.jobs = jobsOf(0)
                        tryVerify(() => island.alert === null)
                        verify(island.mode !== "alert")
                        verify(island.size.w > 0)
                        // And by hand, as when one's clicked.
                        for (const at of [[], [true], [true, false], [true, false, true]]) {
                            island.showAlert(alert, 5000)
                            tryCompare(island, "mode", "alert")
                            for (const on of at) {
                                on ? mouseMove(island, island.width / 2, 8) : mouseMove(stage, 2, stage.height - 2)
                                tryCompare(island, "hovered", on)
                            }
                            island.alert = null
                            verify(island.mode !== "alert")
                            verify(island.size.w > 0)
                            mouseMove(stage, 2, stage.height - 2)
                            tryCompare(island, "hovered", false)
                        }
                    }
                    island.destroy()
                }
            }
        }

        // Where Main.qml puts it.
        function centre(island) {
            island.anchors.horizontalCenter = stage.horizontalCenter
            island.anchors.horizontalCenterOffset = Qt.binding(() => island.shift)
            island.screenMiddle = Qt.binding(() => stage.width / 2 - island.x)
        }
        function middleOnScreen(item) { return item.mapToItem(stage, item.width / 2, 0).x - stage.width / 2 }
        function settleShift(island) {
            settle(island)
            tryVerify(() => Math.abs(island.shift - (island.mode === "idle" ? island.idleShiftNow : 0)) < 0.01)
            waitForRendering(island, 100)
        }

        function test_what_stays_centred_data() {
            const rows = []
            for (const centered of ["island", "middle", "both"]) {
                // More on the right, then on the left, then the same width as always.
                rows.push({ tag: centered + ", wide right", centered: centered, idleWidth: 279, right: true, name: "" })
                rows.push({ tag: centered + ", wide left", centered: centered, idleWidth: 100, right: false, name: "A long name for it" })
                rows.push({ tag: centered + ", room to spare", centered: centered, idleWidth: 900, right: true, name: "" })
            }
            return rows
        }
        function test_what_stays_centred(data) {
            const { island } = makePills(data.right ? { position: 0, length: 200000000 } : null, data.right, data.right ? 2 : 0)
            centre(island)
            island.idleWidth = data.idleWidth
            island.centered = data.centered
            if (data.name) {
                island.kdeActivity = ({ id: "1", name: data.name, icon: "" })
                island.glances = ({ time: true, battery: true, desktops: true, activity: true })
                island.refreshGlance()
            } else {
                island.newNotifications = 3
            }
            settleShift(island)
            compare(island.centring, data.centered)
            const time = middleOnScreen(findChild(island, "glanceRow")), middle = middleOnScreen(island)
            if (data.centered !== "middle")
                verify(Math.abs(middle) <= 0.5, "the island is " + middle + " from the middle")
            if (data.centered !== "island")
                verify(Math.abs(time) <= 0.5, "the time is " + time + " from the middle")
            if (data.centered === "middle" && data.idleWidth < 900)
                verify(data.right ? middle > 5 : middle < -5, "the island is " + middle + " from the middle")
            if (data.idleWidth === 900 && data.centered !== "island")
                compare([island.width, Math.round(middle)], [900, 0])
            // Both is only as wide as it has to be, and the middle's never wider than that.
            compare(island.width, data.centered === "both" ? 2 * Math.max(island.idleSides.left, island.idleSides.right)
                                  : data.centered === "middle" ? island.idleSides.left + island.idleSides.right : island.sizes.idle.w)
            // Nothing touches, or is outside of it.
            const row = ["glanceLeft", "glanceRow", "glanceRight"].map(name => findChild(island, name)).filter(i => i.visible && i.width > 0)
            compare(row[0].mapToItem(island, 0, 0).x, 12)
            for (let i = 1; i < row.length; ++i)
                verify(row[i].mapToItem(island, 0, 0).x - row[i - 1].mapToItem(island, row[i - 1].width, 0).x >= 7, row[i - 1].objectName + " and " + row[i].objectName)
            compare(Math.round(island.width - row[row.length - 1].mapToItem(island, row[row.length - 1].width, 0).x), 12)
            // What hides it from windows goes by where it is.
            const rect = island.restingRect
            verify(Math.abs(rect.x - island.x) <= 1 && rect.width === island.width, rect.x + " is not " + island.x)
        }

        // Only the edges move as something comes and goes, not even by the half pixel it's rounded by.
        function test_the_centred_time_stays_still_data() { return [{ tag: "middle" }, { tag: "both" }] }
        function test_the_centred_time_stays_still(data) {
            const { island } = makePills(null, false, 0)
            centre(island)
            island.idleWidth = 221
            island.centered = data.tag
            settleShift(island)
            const row = findChild(island, "glanceRow")
            const start = middleOnScreen(row), left = island.x, width = island.width
            let moved = 0, leftMoved = 0, frames = 0
            const watch = () => {
                for (let i = 0; i < 45; ++i) {
                    moved = Math.max(moved, Math.abs(middleOnScreen(row) - start))
                    leftMoved = Math.max(leftMoved, Math.abs(island.x - left))
                    ++frames
                    wait(10)
                }
            }
            island.player = stage.fakePlayer({ position: 0, length: 200000000 })
            island.jobs = jobsOf(2)
            island.newNotifications = 4
            watch()
            settleShift(island)
            verify(island.width > width + 40, island.width + " from " + width)
            // The left side is as it was if only the right one needed more.
            if (data.tag === "middle")
                verify(leftMoved <= 1, "the left edge moved " + leftMoved)
            else
                verify(leftMoved > 20)
            island.player = null
            island.jobs = jobsOf(0)
            island.newNotifications = 0
            watch()
            settleShift(island)
            compare(island.width, width)
            verify(frames > 50 && moved < 0.05, "the time moved " + moved)
        }

        // However far out the pill is, its peek is under the pointer, so it stays.
        function test_a_peek_reaches_its_pill_data() {
            const rows = []
            for (const centered of ["island", "middle", "both"]) {
                for (const name of ["music", "timer", "jobs"])
                    rows.push({ tag: centered + ", " + name, centered: centered, name: name })
            }
            return rows
        }
        function test_a_peek_reaches_its_pill(data) {
            const { island } = makePills({ position: 0, length: 200000000 }, true, 1)
            centre(island)
            island.centered = data.centered
            island.idleWidth = 800
            settleShift(island)
            const pill = findChild(island, data.name + "Pill")
            const at = pill.mapToItem(stage, pill.width - 2, pill.height / 2)
            verify(at.x - stage.width / 2 > 200, "it's only " + (at.x - stage.width / 2) + " out")
            const modes = []
            island.modeChanged.connect(() => modes.push(island.mode))
            mouseMove(stage, at.x, at.y)
            tryCompare(island, "mode", "peek", 1500)
            wait(1300)
            compare(modes, ["peek"])
            compare(island.activity, data.name)
            // In the middle of the screen, whatever the idle one was.
            settleShift(island)
            verify(Math.abs(middleOnScreen(island)) <= 0.5)
            verify(at.x < island.x + island.width)
            mouseMove(stage, 2, stage.height - 2)
            tryCompare(island, "mode", "idle")
            compare(island.peekReach, 0)
            settleShift(island)
        }

        function test_centring_other_things_data() {
            const rows = []
            for (const centered of ["middle", "both"]) {
                rows.push({ tag: centered + ", animation", centered: centered, idleMode: "animation" })
                rows.push({ tag: centered + ", event", centered: centered, event: true })
            }
            return rows
        }
        function test_centring_other_things(data) {
            const { island } = makePills({ position: 0, length: 200000000 }, true, 1)
            centre(island)
            island.centered = data.centered
            let what
            if (data.event) {
                island.now = () => new Date(2026, 9, 23, 14, 48)
                island.calendar = { upNext: () => [{ title: "A meeting with a name that's much too long to fit", start: new Date(2026, 9, 23, 15, 0), end: new Date(2026, 9, 23, 16, 0), allDay: false, link: "https://meet.google.com/abc" }] }
                island.glances = Object.assign({ events: true }, island.glances)
                island.refreshGlance()
                compare(island.glance.kind, "event")
                what = findChild(island, "glanceRow")
            } else {
                island.idleAnimation = "builtin:aurora"
                island.idleMode = "animation"
                what = findChild(island, "idleArt")
            }
            settleShift(island)
            if (data.event) {
                // An override is in the island's middle, and the island keeps the idle island's centre.
                const inIsland = what.mapToItem(island, what.width / 2, 0).x - island.width / 2
                verify(Math.abs(inIsland) <= 1, "it's " + inIsland + " from the island's middle")
                verify(Math.abs(island.shift - island.idleCenterShift) < 0.01, island.shift + " vs " + island.idleCenterShift)
            } else {
                verify(Math.abs(middleOnScreen(what)) <= 1, "it's " + middleOnScreen(what) + " from the middle")
            }
            verify(what.mapToItem(island, 0, 0).x >= 0)
            // The pills give way to an override; an animation leaves them room.
            if (data.event) {
                compare(findChild(island, "musicPill").visible, false)
                verify(what.mapToItem(island, what.width, 0).x <= island.width - 5)
            } else {
                verify(what.mapToItem(island, what.width, 0).x <= pillSpan(island).start)
            }
            if (data.centered === "both")
                verify(Math.abs(middleOnScreen(island)) <= 0.5)
        }

        // The button takes its room from the name, with or without pills and wherever it's centred.
        function test_a_long_event_leaves_room_for_join_data() {
            const rows = []
            for (const centered of ["island", "middle", "both"]) {
                for (const pills of [true, false])
                    rows.push({ tag: centered + (pills ? " with pills" : ""), centered: centered, pills: pills })
            }
            return rows
        }
        function test_a_long_event_leaves_room_for_join(data) {
            const { island } = makePills(data.pills ? { position: 0, length: 200000000 } : null, data.pills, data.pills ? 1 : 0)
            centre(island)
            island.centered = data.centered
            island.now = () => new Date(2026, 9, 23, 14, 48)
            island.calendar = { upNext: () => [{ title: "A meeting with a name that's much too long to fit", start: new Date(2026, 9, 23, 15, 0), end: new Date(2026, 9, 23, 16, 0), allDay: false, link: "https://meet.google.com/abc" }] }
            island.glances = Object.assign({ events: true }, island.glances)
            island.refreshGlance()
            settleShift(island)
            const row = findChild(island, "glanceRow")
            compare(findChild(island, "glanceJoin").visible, true)
            verify(findChild(island, "glanceTitle").truncated)
            verify(findChild(island, "glanceTitle").width > 60)
            const start = row.mapToItem(island, 0, 0).x, end = row.mapToItem(island, row.width, 0).x
            verify(start >= 5, "starts at " + start)
            // The pills give way to it.
            compare(findChild(island, "musicPill").visible, false)
            const limit = island.width - 5
            verify(end <= limit, "ends at " + end + " of " + limit)
        }

        // Nothing goes off the screen: without the room, it's the island that's centred.
        function test_without_room_the_island_is_centred() {
            const { island } = makePills({ position: 0, length: 200000000 }, true, 1)
            centre(island)
            for (const centered of ["middle", "both"]) {
                island.centered = centered
                island.idleWidth = 300
                compare(island.centring, centered)
                island.idleWidth = stage.width
                compare(island.centring, "island")
                compare(island.idleShift, 0)
            }
        }

        function test_without_pills_they_take_turns_as_before() {
            const { island } = make({ position: 0, length: 200000000 }, true)
            compare(island.activityPills, false)
            compare(island.mode, "compact")
            compare(island.activities, ["music", "timer"])
            compare(findChild(island, "musicPill").visible, false)
            compare(island.shownGlances.right.filter(k => L.PILLS.includes(k)), [])
            // And paused music has no turn.
            island.player = Object.assign({}, island.player, { playbackStatus: L.Status.Paused })
            compare(island.activities, ["timer"])
        }

        function test_website_icon_stands_in_for_a_cover() {
            const { island } = make({ position: 0, length: 200000000, iconName: "zen-icon" })
            // Every cover there is: on the pill, the Home card, the Music page and the one that flies between them.
            const covers = () => {
                const out = []
                const walk = item => { for (const c of item.children) { if (c.fallbackIcon !== undefined && c.source !== undefined && c.radius !== undefined) out.push(c); walk(c) } }
                walk(island)
                return out
            }
            openTab(island, "todo")
            const panel = findChild(island, "homePanel")
            panel.tab = "music"
            tryVerify(() => covers().length >= 3)
            const all = covers()
            verify(all.every(c => c.fallbackIcon === "zen-icon"), all.map(c => c.fallbackIcon).join())
            island.siteIcon = "file:///site.png"
            verify(all.every(c => c.fallbackIcon === "file:///site.png"), all.map(c => c.fallbackIcon).join())
            // Only in a cover's place.
            verify(all.every(c => String(c.source) === ""))
            island.siteIcon = ""
            verify(all.every(c => c.fallbackIcon === "zen-icon"))
        }

        // As a notification's line is.
        function test_peek_seek_bar_is_along_the_top() {
            const { island } = make({ position: 50000000, length: 200000000 })
            compare(findChild(island, "peekSeek").visible, false)
            mouseMove(island, 10, 30)
            tryCompare(island, "height", 60)
            tryCompare(island, "width", 390)
            const bar = findChild(island, "peekSeek"), fill = findChild(island, "peekSeekFill"), area = findChild(island, "peekSeekArea")
            compare(bar.visible, true)
            const edges = () => { const at = fill.mapToItem(island, 0, 0); return [at.x, at.y, bar.width] }
            compare(edges(), [-island.earSize, 0, island.width + 2 * island.earSize])
            compare(fill.height, 3)
            verify(Math.abs(fill.width - bar.width * bar.fraction) < 1)
            // Only the line: a track would hide a see-through island's background.
            compare(bar.children.length, 2)
            // Thicker to use, and clear of the buttons.
            mouseMove(area, area.width / 2, 1)
            tryCompare(fill, "height", 5)
            for (const name of ["peekPrevious", "peekNext"])
                verify(findChild(island, name).mapToItem(island, 0, 0).y >= area.height, name)
            // The screen's very edge works, and dragging past the end goes to the start.
            mouseClick(area, area.width / 2, 0)
            compare(island.player.position, 100000000)
            mousePress(area, area.width / 2, 2)
            mouseMove(area, -30, 2)
            mouseRelease(area, -30, 2)
            compare(island.player.position, 0)
            // Floating, it keeps inside the rounded corners.
            island.pill = true
            mouseMove(island, 10, 30)
            tryCompare(island, "width", 390)
            tryVerify(() => bar.topR > 0 && bar.ear === 0)
            compare(edges(), [0, 0, island.width])
        }

        function test_peek_seek_bar_hidden_without_length() {
            const { island } = make({ length: 0 })
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(findChild(island, "peekSeek").visible, false)
        }

        SignalSpy { id: menuSpy; signalName: "menuAction" }

        function test_right_click_opens_menu() {
            const { island } = make({})
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            compare(island.mode, "menu")
            tryCompare(island, "height", 16 + 3 * 36)
            verify(findChild(island, "menu-dnd-hour").visible)
            verify(findChild(island, "menu-settings").visible)
            // The panel never opens from a right click.
            wait(400)
            compare(island.open, false)
        }

        // The right-click menu keeps the idle island's width and place, unless it needs more.
        function test_menu_keeps_the_idle_islands_size() {
            const { island } = make(null)
            island.glances = ({ time: true, battery: true })
            island.battery = 50
            island.centered = "middle"
            island.idleWidth = 420
            settle(island)
            tryCompare(island, "width", island.idleW)
            verify(island.idleW > island.menuLeastWidth, island.idleW)
            const x = island.x, shift = island.shift
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            compare(island.mode, "menu")
            tryCompare(island, "height", island.sizes.menu.h)
            compare(island.width, island.idleW)
            compare(island.shift, shift)
            compare(island.x, x)
            island.menuOpen = false
            settle(island)
            // Narrower than the menu: as wide as the menu needs.
            island.idleWidth = 180
            settle(island)
            verify(island.idleW < island.menuLeastWidth, island.idleW)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            compare(island.mode, "menu")
            tryCompare(island, "width", island.menuLeastWidth)
            compare(island.shift, 0)
        }

        function test_menu_glances_go_down_and_options_fade_in_from_the_top() {
            const { island } = make(null)
            island.glances = ({ time: true })
            settle(island)
            const idle = findChild(island, "idleSlide"), shift = idle.offset
            compare(shift.y, 0)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            compare(island.mode, "menu")
            const rows = island.menuRows.map(r => findChild(island, "menu-" + r.key).parent)
            // The glances keep to the bottom edge as the island grows: straight down, not sideways,
            // fading out as they go.
            let seen = false
            const t0 = Date.now()
            while (Date.now() - t0 < 400) {
                waitForRendering(island, 20)
                compare(shift.x, 0)
                compare(shift.y, (island.height - island.barHeight) / 2)
                if (idle.opacity > 0 && idle.opacity < 1 && shift.y > 10)
                    seen = true
                // The options come in from the top: none ahead of the one above it.
                for (let i = 1; i < rows.length; ++i)
                    verify(rows[i].opacity <= rows[i - 1].opacity + 0.001, "row " + i + " ahead of row " + (i - 1))
            }
            verify(seen, "the glances were seen on their way down")
            tryCompare(island, "height", 16 + 3 * 36)
            for (const row of rows)
                tryCompare(row, "opacity", 1)
            compare(idle.opacity, 0)
            // Closing it, they come back up with the bottom edge.
            mouseClick(island, island.width / 2, island.height - 3)
            compare(island.mode, "idle")
            waitForRendering(island, 50)
            verify(island.menuShape)
            compare(shift.y, (island.height - island.barHeight) / 2)
            tryCompare(island, "height", island.barHeight)
            compare(island.menuShape, false)
            compare(shift.y, 0)
            tryCompare(idle, "opacity", 1)
        }

        function test_menu_timer_row_is_centered() {
            const { island } = make(null)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            settle(island)
            tryCompare(island, "height", island.size.h)
            const menu = findChild(island, "pillMenu")
            const left = i => i.mapToItem(menu, 0, 0).x
            const chips = [5, 10, 25].map(m => findChild(island, "menu-timer-" + m))
            const last = chips[2]
            // The same space at both ends, and the buttons are equally wide.
            compare(left(findChild(island, "menu-timer-icon")), 10)
            fuzzyCompare(menu.width - (left(last) + last.width), 10, 0.1)
            fuzzyCompare(chips[0].width, chips[1].width, 0.1)
            fuzzyCompare(chips[1].width, last.width, 0.1)
        }

        function test_menu_rows_send_actions() {
            const { island } = make(null)
            menuSpy.target = island
            menuSpy.clear()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            tryCompare(island, "height", island.size.h)
            mouseClick(findChild(island, "menu-dnd-hour"))
            compare(menuSpy.count, 1)
            compare(menuSpy.signalArguments[0][0], "dnd-hour")
            compare(island.menuOpen, false)

            island.dnd = true
            mouseClick(island, 10, 10, Qt.RightButton)
            tryCompare(island, "height", island.size.h)
            verify(findChild(island, "menu-dnd-off").visible)
            mouseClick(findChild(island, "menu-settings"))
            compare(menuSpy.signalArguments[1][0], "settings")
        }

        function test_menu_starts_timer() {
            const { island, timer } = make(null, true)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            tryCompare(island, "height", island.size.h)
            mouseClick(findChild(island, "menu-timer-10"))
            compare(timer.startedMinutes, 10)
            compare(island.menuOpen, false)
        }

        function test_menu_closes_when_pointer_leaves() {
            const { island } = make(null)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            compare(island.mode, "menu")
            mouseMove(stage, 1090, 510)
            tryCompare(island, "menuOpen", false, 2000)
            tryCompare(island, "mode", "idle")
        }

        function test_left_click_closes_menu_without_opening() {
            const { island } = make(null)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            tryCompare(island, "height", island.size.h)
            // Below the rows, in the menu's padding.
            mouseClick(island, island.width / 2, island.height - 3)
            compare(island.menuOpen, false)
            compare(island.open, false)
        }

        // A window over the whole top of the screen, and the middle of the hidden pill.
        readonly property var bigWindow: [Qt.rect(-500, 0, 3000, 1000)]
        function middleOf(island) { return island.restingRect.x + island.restingRect.width / 2 }

        function test_dodge_hides_behind_windows() {
            const { island } = make(null)
            const rest = island.restingRect
            compare(rest.height, island.barHeight)
            island.windowsBehind = bigWindow
            compare(island.tucked, false)
            island.dodge = true
            compare(island.tucked, true)
            tryCompare(island, "height", 0)
            // Where it belongs doesn't change while it's hidden.
            compare(island.restingRect, rest)
            // A window that's only beside or below it doesn't count.
            island.windowsBehind = [Qt.rect(rest.x + rest.width, 0, 400, 400), Qt.rect(rest.x, rest.y + rest.height, 400, 400)]
            compare(island.tucked, false)
            tryCompare(island, "height", island.barHeight)
            // Alerts and the panel still come out.
            island.windowsBehind = bigWindow
            tryCompare(island, "height", 0)
            island.showAlert({ kind: "volume", value: 40, muted: false }, 300)
            compare(island.tucked, false)
            tryCompare(island, "tucked", true)
            island.toggleFromKeyboard()
            compare(island.tucked, false)
        }

        function test_dodge_edge_glows_then_reveals() {
            const { island } = make(null)
            island.dodge = true
            island.revealDelay = 400
            island.windowsBehind = bigWindow
            tryCompare(island, "height", 0)
            // Along the edge, but not above the pill.
            island.edgeX = island.restingRect.x - 5
            compare(island.edgeGlow, false)
            island.edgeX = middleOf(island)
            compare(island.edgeGlow, true)
            wait(200)
            compare(island.revealed, false)
            // Leaving early starts the wait over.
            island.edgeX = -1
            compare(island.edgeGlow, false)
            wait(300)
            compare(island.revealed, false)
            island.edgeX = middleOf(island)
            wait(250)
            compare(island.tucked, true)
            tryCompare(island, "revealed", true, 500)
            compare(island.tucked, false)
            compare(island.edgeGlow, false)
            tryCompare(island, "height", island.barHeight)
            // It stays out while the pointer is at the edge, and hides after it has gone.
            wait(900)
            compare(island.revealed, true)
            island.edgeX = -1
            tryCompare(island, "tucked", true, 1500)
        }

        function test_dodge_stays_out_while_pointed_at() {
            const { island } = make(null)
            island.dodge = true
            island.revealDelay = 0
            island.windowsBehind = bigWindow
            tryCompare(island, "height", 0)
            island.edgeX = middleOf(island)
            tryCompare(island, "revealed", true)
            tryCompare(island, "height", island.barHeight)
            settle(island)
            mouseMove(island, 20, 10)
            mouseMove(island, 22, 12)
            island.edgeX = -1
            tryCompare(island, "hovered", true)
            wait(900)
            compare(island.revealed, true)
            mouseMove(stage, 1090, 510)
            tryCompare(island, "tucked", true, 1500)
            // With the window gone it's simply back, and starts fresh next time.
            island.windowsBehind = []
            compare(island.tucked, false)
            island.windowsBehind = bigWindow
            compare(island.revealed, false)
            compare(island.tucked, true)
        }

        function test_dodge_lingers_after_a_switch() {
            const { island } = make(null)
            island.dodge = true
            // Any other window hides it at once.
            island.windowsBehind = bigWindow
            compare(island.tucked, true)
            island.windowsBehind = []
            compare(island.tucked, false)
            // Switching to a desktop with one hides it 300 ms later.
            compare(island.switchLinger, 300)
            island.desktopSwitched()
            wait(80)
            island.windowsBehind = bigWindow
            compare(island.tucked, false)
            wait(200)
            compare(island.tucked, false)
            tryCompare(island, "tucked", true, 400)
            // Between two desktops that both have one, it stays hidden.
            island.desktopSwitched()
            compare(island.tucked, true)
            island.windowsBehind = [Qt.rect(-400, 0, 2900, 900)]
            compare(island.tucked, true)
            // On the way through an empty one, it comes out and then stays a moment too.
            island.desktopSwitched()
            island.windowsBehind = []
            compare(island.tucked, false)
            island.windowsBehind = bigWindow
            compare(island.tucked, false)
            tryCompare(island, "tucked", true, 600)
        }

        function test_dodge_lingers_from_the_last_switch() {
            const { island } = make(null)
            island.dodge = true
            island.desktopSwitched()
            island.windowsBehind = bigWindow
            wait(200)
            island.desktopSwitched()
            wait(200)
            compare(island.tucked, false)
            tryCompare(island, "tucked", true, 400)
        }

        function test_dodge_linger_runs_out() {
            const { island } = make(null)
            island.dodge = true
            // Nothing came with the switch, so a window opened later hides it at once.
            island.desktopSwitched()
            compare(island.lingering, true)
            tryCompare(island, "lingering", false, 1000)
            island.windowsBehind = bigWindow
            compare(island.tucked, true)
        }

        function test_dodge_switch_from_full_screen_stays_hidden() {
            for (const why of ["coveredByFullScreen"]) {
                const { island } = make(null)
                island.dodge = true
                island.windowsBehind = bigWindow
                island[why] = true
                island.desktopSwitched()
                island[why] = false
                compare(island.tucked, true, why)
                compare(island.lingering, false, why)
                // Same with the states the other way round.
                island.windowsBehind = []
                tryCompare(island, "lingering", false, 1000)
                island.desktopSwitched()
                island[why] = true
                compare(island.tucked, true, why)
            }
        }

        function test_dodge_leaves_full_screen_alone() {
            const { island } = make(null)
            island.dodge = true
            island.revealDelay = 0
            island.windowsBehind = bigWindow
            island.edgeX = middleOf(island)
            tryCompare(island, "revealed", true)
            for (const why of ["coveredByFullScreen"]) {
                island[why] = true
                compare(island.tucked, true, why)
                compare(island.edgeGlow, false, why)
                wait(50)
                compare(island.revealed, false, why)
                island[why] = false
                tryCompare(island, "revealed", true)
            }
        }

        function test_ultra_compact_while_a_window_hides_it() {
            const { island } = make(null)
            island.dodge = true
            island.windowsBehind = bigWindow
            compare(island.tucked, true)
            // Off unless chosen.
            compare(island.mini, false)
            island.miniWhenHidden = true
            compare(island.mini, true)
            compare(island.tucked, false)
            compare(island.away, true)
            // Just the time, in the island's own text size, as small as that allows.
            const time = findChild(island, "miniTime")
            compare(time.text, L.clockText(new Date()))
            compare(time.font.pointSize, island.textPoints)
            tryCompare(findChild(island, "miniSlide"), "opacity", 1)
            tryCompare(island, "height", island.sizes.mini.h)
            verify(island.height < island.barHeight, island.height)
            tryCompare(island, "width", island.sizes.mini.w)
            verify(island.width <= Math.ceil(time.implicitWidth) + 2 * island.miniPad.x, island.width)
            verify(island.miniPad.x < island.chipHeight / 2, island.miniPad.x)
            verify(island.miniPad.bottom < island.chipHeight / 6, island.miniPad.bottom)
            // As the notch, the time goes right up to the screen edge; as the pill, it's in the middle.
            compare(island.miniPad.top, 0)
            compare(island.height, island.chipHeight + island.miniPad.bottom)
            island.pill = true
            tryCompare(island, "height", island.chipHeight + 2 * island.miniPad.bottom)
            compare(island.miniPad.top, island.miniPad.bottom)
            island.pill = false
            tryCompare(island, "height", island.chipHeight + island.miniPad.bottom)
            // With the island's own corners, and in the middle.
            compare(island.size.r, Math.min(island.cornerRadius, island.height / 2))
            compare(island.shift, 0)
            // The mic and camera dots while they're in use, and nothing else of the idle island.
            const narrow = island.width
            island.micApps = ["Discord"]
            island.cameraApps = ["Zoom"]
            verify(findChild(island, "miniMic").visible)
            verify(findChild(island, "miniCamera").visible)
            compare(findChild(island, "indicators").visible, false)
            // Rows are laid out again on the next frame.
            tryVerify(() => island.width > narrow)
            // It takes no clicks: they go to the window behind it. It's still blurred behind.
            compare(island.inputRect.width, 0)
            compare(island.inputRect.height, 0)
            compare(island.shapeRect.width, island.width)
            verify(island.blurShows)
            // Pointing at it sends it up off the screen after a moment, as it is, with nothing blurred behind it then.
            // Within 20 px of it counts as pointing at it.
            island.pointer = Qt.point(island.x + island.width + 22, island.y + 4)
            compare(island.miniPointedAt, false)
            island.pointer = Qt.point(island.x + island.width + 19, island.y + 4)
            verify(island.miniPointedAt)
            island.pointer = Qt.point(island.x + island.width / 2, island.y + 4)
            verify(island.miniPointedAt)
            tryCompare(island, "lift", 1)
            compare(island.opacity, 1)
            verify(island.shapeRect.y + island.shapeRect.height < 0)
            compare(island.blurShows, false)
            // It stays away while the pointer is in a zone 60 px further out in every direction.
            compare(island.miniZoneMargin, 60)
            island.pointer = Qt.point(island.x + island.width + 50, island.y + 4)
            compare(island.miniPointedAt, false)
            verify(island.miniInZone)
            wait(400)
            compare(island.lift, 1)
            island.pointer = Qt.point(island.x - 50, island.y + island.height + 50)
            wait(300)
            compare(island.lift, 1)
            // Out of the zone, it comes back.
            island.pointer = Qt.point(island.x + island.width + 70, island.y + 4)
            compare(island.miniInZone, false)
            tryCompare(island, "lift", 0)
            verify(island.blurShows)
            // Coming into the zone doesn't fade it: only pointing at it does.
            island.pointer = Qt.point(island.x + island.width + 40, island.y + 4)
            wait(400)
            compare(island.lift, 0)
            // Faded, touching the screen edge brings it back.
            island.pointer = Qt.point(island.x + island.width / 2, island.y + 4)
            tryCompare(island, "lift", 1)
            island.revealDelay = 5000
            island.edgeX = middleOf(island)
            island.pointer = Qt.point(island.x + island.width / 2, island.y)
            verify(island.pointerAtEdge)
            tryCompare(island, "lift", 0)
            island.edgeX = -1
            island.pointer = Qt.point(island.x + island.width + 50, island.y + 4)
            tryCompare(island, "lift", 0)
            // At the edge it doesn't fade: it grows into the idle island.
            island.revealDelay = 300
            island.pointer = Qt.point(island.x + island.width / 2, island.y)
            island.edgeX = middleOf(island)
            verify(island.edgeGlow)
            compare(island.miniPointedAt, false)
            wait(200)
            compare(island.lift, 0)
            tryCompare(island, "revealed", true, 1000)
            compare(island.mini, false)
            compare(island.inputRect, island.shapeRect)
            tryCompare(island, "height", island.barHeight)
            // And goes back once the pointer has gone.
            island.edgeX = -1
            island.pointer = Qt.point(-1, -1)
            tryCompare(island, "mini", true, 1500)
            // Not over a full-screen app.
            island.coveredByFullScreen = true
            compare(island.mini, false)
            compare(island.tucked, true)
            island.coveredByFullScreen = false
            tryVerify(() => !island.timeMoving, 1000)
            tryCompare(island, "height", island.sizes.mini.h)
            // With notifications up it goes up off the screen as it is, and comes back down after.
            island.displaced = true
            compare(island.mini, true)
            compare(island.tucked, false)
            compare(island.timeMoving, false)
            verify(island.offTop)
            tryCompare(island, "lift", 1)
            compare(island.height, island.sizes.mini.h)
            island.displaced = false
            compare(island.mini, true)
            tryCompare(island, "lift", 0)
        }

        function test_time_moves_from_the_mini_island_to_its_idle_place() {
            const { island } = make(null)
            // Centred, as Main.qml has it.
            island.anchors.horizontalCenter = stage.horizontalCenter
            island.battery = 60
            island.glances = ({ time: true, battery: true, weather: false, desktops: true })
            island.desktops = desks(1)
            island.dodge = true
            island.miniWhenHidden = true
            island.windowsBehind = bigWindow
            tryCompare(island, "height", island.sizes.mini.h)
            settle(island)
            const idleTime = findChild(island, "glanceTime"), miniTime = findChild(island, "miniTime")
            const flyer = findChild(island, "timeFlyer")
            verify(island.idleTime === idleTime)
            // The window goes: the island grows, and the time moves from the middle to its place.
            island.windowsBehind = []
            verify(island.timeMoving)
            verify(flyer.visible)
            compare(idleTime.opacity, 0)
            compare(miniTime.opacity, 0)
            // It starts where the small island's time was, in the middle.
            const start = flyer.mapToItem(stage, flyer.width / 2, 0).x
            verify(Math.abs(start - stage.width / 2) <= 2, start + " vs " + stage.width / 2)
            const path = []
            tryVerify(() => { path.push(flyer.mapToItem(stage, 0, 0)); return !island.timeMoving }, 1000)
            compare(flyer.visible, false)
            compare(idleTime.opacity, 1)
            // In one smooth line, never turning back as the island springs past its size, onto the idle time.
            const end = idleTime.mapToItem(stage, 0, 0)
            verify(path.length > 3, path.length)
            const dx = Math.sign(end.x - path[0].x), dy = Math.sign(end.y - path[0].y)
            for (let i = 1; i < path.length; ++i) {
                verify((path[i].x - path[i - 1].x) * dx >= -0.05, "x turned back at " + i + ": " + path.map(p => p.x.toFixed(1)))
                verify((path[i].y - path[i - 1].y) * dy >= -0.05, "y turned back at " + i + ": " + path.map(p => p.y.toFixed(1)))
            }
            const last = path[path.length - 2]
            verify(Math.abs(last.x - end.x) <= 0.5 && Math.abs(last.y - end.y) <= 0.5, last + " vs " + end)
            // Without the time among the glances it just fades, as before.
            island.glances = ({ battery: true })
            island.windowsBehind = bigWindow
            tryCompare(island, "mini", true)
            island.windowsBehind = []
            compare(island.timeMoving, false)
            // Turning back on the way, it goes back from where it is, and lands in the small island.
            island.glances = ({ time: true, battery: true })
            island.windowsBehind = bigWindow
            tryCompare(island, "mini", true)
            tryVerify(() => !island.timeMoving, 1000)
            island.windowsBehind = []
            verify(island.timeMoving)
            wait(100)
            const turned = flyer.mapToItem(stage, 0, 0)
            island.windowsBehind = bigWindow
            verify(island.timeMoving)
            const back = flyer.mapToItem(stage, 0, 0)
            verify(Math.abs(back.x - turned.x) <= 0.5 && Math.abs(back.y - turned.y) <= 0.5, back + " vs " + turned)
            tryVerify(() => !island.timeMoving, 1000)
            compare(miniTime.opacity, 1)
        }

        function test_sides_come_out_from_behind_the_moving_time_and_go_back() {
            const { island } = make(null)
            island.anchors.horizontalCenter = stage.horizontalCenter
            // The desktops on the left, the time alone in the middle, updates and the rest on the right.
            island.glanceLayout = L.glanceLayout('{"left":["activity","desktops"],"center":["time","weather"],"right":["updates","music","timer","jobs","battery","notifications"]}')
            island.glances = ({ time: true, desktops: true, updates: true })
            island.updates = 4
            island.desktops = [1, 2, 3, 4].map(n => ({ id: "d" + n, number: n, name: "Desktop " + n, current: n === 2 }))
            island.micApps = ["Discord"]
            island.dodge = true
            island.miniWhenHidden = true
            island.windowsBehind = bigWindow
            tryCompare(island, "height", island.sizes.mini.h)
            settle(island)
            const flyer = findChild(island, "timeFlyer"), miniTime = findChild(island, "miniTime"), idle = findChild(island, "idleSlide")
            const left = findChild(island, "glanceLeft"), right = findChild(island, "glanceRight"), dots = findChild(island, "indicators")
            const clips = ["glanceLeftClip", "glanceRightClip"].map(n => findChild(island, n))
            // Each side, pinned to its edge, shows only on its own side of the time; and the idle island in full.
            function check(tag) {
                const t = flyer.mapToItem(stage, 0, 0).x
                const leftEnd = Math.min(left.mapToItem(stage, left.width, 0).x, clips[0].mapToItem(stage, clips[0].width, 0).x)
                const rightStart = Math.max(right.mapToItem(stage, 0, 0).x, clips[1].mapToItem(stage, 0, 0).x)
                const dotsStart = Math.max(dots.mapToItem(stage, 0, 0).x, dots.parent.mapToItem(stage, 0, 0).x)
                verify(leftEnd <= t + 0.5, tag + ": the left side reaches " + leftEnd + ", past the time at " + t)
                verify(rightStart >= t + flyer.width - 0.5, tag + ": the right side starts at " + rightStart + ", before the time ends at " + (t + flyer.width))
                verify(dotsStart >= t + flyer.width - 0.5, tag + ": the dots start at " + dotsStart)
                compare(left.mapToItem(island, 0, 0).x, 12, tag + ": the left side is pinned to its edge")
                compare(idle.opacity, 1, tag + ": the idle island shows in full")
                // Each side fades out on the way to the time: the side next to it.
                verify(clips[0].active && clips[1].active, tag + ": both sides keep to their side")
                compare(clips[0].timeAt, "right")
                compare(clips[1].timeAt, "left")
            }
            function follow(tag) {
                const path = []
                const t0 = Date.now()
                while (island.timeMoving && Date.now() - t0 < 1500) {
                    check(tag)
                    path.push(flyer.mapToItem(stage, 0, 0))
                    waitForRendering(stage, 20)
                }
                verify(!island.timeMoving, tag + " never ended")
                return path
            }
            island.windowsBehind = []
            verify(island.timeMoving)
            verify(follow("growing").length > 3)
            // Once it's there, the sides are free again.
            compare(clips[0].clip, false)
            compare(clips[0].width, island.width)
            compare(findChild(island, "glanceTime").opacity, 1)
            settle(island)
            // Back into the small island: the time moves to its place there, the sides going behind it.
            const from = findChild(island, "glanceTime").mapToItem(stage, 0, 0)
            island.windowsBehind = bigWindow
            verify(island.timeMoving)
            verify(island.timeShrinking)
            const path = follow("shrinking")
            verify(path.length > 3)
            verify(Math.abs(path[0].x - from.x) <= 1, path[0] + " vs " + from)
            const to = miniTime.mapToItem(stage, 0, 0), last = path[path.length - 1]
            verify(Math.abs(last.x - to.x) <= 0.5 && Math.abs(last.y - to.y) <= 0.5, last + " vs " + to)
            for (let i = 1; i < path.length; ++i)
                verify((path[i].x - path[i - 1].x) * Math.sign(to.x - from.x) >= -0.05, "turned back at " + i)
            compare(miniTime.opacity, 1)
            compare(findChild(island, "miniMic").opacity, 1)
            compare(flyer.visible, false)
        }

        function test_mini_island_can_show_an_animation() {
            const { island } = make(null)
            island.anchors.horizontalCenter = stage.horizontalCenter
            island.glances = ({ time: true, battery: true })
            island.battery = 60
            island.dodge = true
            island.miniWhenHidden = true
            island.windowsBehind = bigWindow
            tryCompare(island, "height", island.sizes.mini.h)
            const timeWidth = island.width
            const time = findChild(island, "miniTime"), art = findChild(island, "miniArt"), slot = findChild(island, "miniSlot")
            compare(art.visible, false)
            // An animation in place of the time, with a little more room, playing as it shows.
            island.miniShows = "builtin:cat"
            compare(time.opacity, 0)
            verify(art.visible)
            verify(art.playing)
            compare(art.name, "cat")
            verify(slot.width >= Math.round(island.chipHeight * 2.5))
            tryVerify(() => island.width > timeWidth)
            // Not while nobody is there to watch it.
            island.userIdle = true
            compare(art.playing, false)
            island.userIdle = false
            // Growing back, the time comes out from where it was, and moves to its place.
            settle(island)
            const middle = slot.mapToItem(stage, slot.width / 2, 0).x
            island.windowsBehind = []
            verify(island.timeMoving)
            const flyer = findChild(island, "timeFlyer")
            const start = flyer.mapToItem(stage, flyer.width / 2, 0).x
            verify(Math.abs(start - middle) <= 1, start + " vs " + middle)
            tryVerify(() => !island.timeMoving, 1000)
            // A file of one's own.
            island.windowsBehind = bigWindow
            island.miniShows = Qt.resolvedUrl("data/dot.gif")
            tryVerify(() => findChild(island, "miniAnimation").visible)
            tryVerify(() => findChild(island, "miniAnimation").status === AnimatedImage.Ready, 3000)
            compare(art.visible, false)
            island.miniShows = "time"
            // Once it's in place.
            tryCompare(time, "opacity", 1)
        }

        function test_full_screen_edge_brings_the_island_out() {
            const { island } = make(null)
            island.revealDelay = 300
            island.coveredByFullScreen = true
            tryCompare(island, "height", 0)
            // Off, the edge does nothing over a full-screen app.
            island.edgeX = middleOf(island)
            compare(island.edgeGlow, false)
            wait(400)
            compare(island.tucked, true)
            island.edgeX = -1
            island.fullScreenEdge = true
            island.edgeX = middleOf(island)
            compare(island.edgeGlow, true)
            // In front, so the glow can be seen over the app.
            verify(island.wantsFront)
            tryCompare(island, "revealed", true, 1000)
            compare(island.tucked, false)
            tryCompare(island, "height", island.barHeight)
            verify(island.wantsFront)
            // Once the pointer has gone, it folds away again.
            island.edgeX = -1
            tryCompare(island, "tucked", true, 1500)
            tryCompare(island, "wantsFront", false, 1500)
        }

        function test_going_full_screen_hides_a_revealed_island() {
            const { island } = make(null)
            island.dodge = true
            island.fullScreenEdge = true
            island.revealDelay = 0
            island.windowsBehind = bigWindow
            island.edgeX = middleOf(island)
            tryCompare(island, "revealed", true)
            island.edgeX = -1
            island.coveredByFullScreen = true
            compare(island.hiddenBy, "fullScreen")
            compare(island.revealed, false)
            compare(island.tucked, true)
        }

        function test_panel_stays_inside_the_island_while_it_opens() {
            const { island } = make(null)
            settle(island)
            const clip = findChild(island, "panelClip")
            compare(clip.clip, false)
            island.open = true
            // While it grows to fit the panel, nothing in it reaches past its edges.
            verify(island.height < island.size.h)
            compare(clip.clip, true)
            compare([clip.x, clip.y, clip.width, clip.height], [0, 0, island.width, island.height])
            // Once it's there, nothing is cut off, so menus and the like can reach out.
            tryCompare(island, "height", island.size.h)
            tryCompare(clip, "clip", false)
        }

        function test_tour_steps_through_and_finishes() {
            const { island } = make({})
            let finished = 0
            island.tourFinished.connect(() => finished++)
            island.startTour()
            compare(island.mode, "tour")
            tryCompare(island, "height", 116)
            compare(findChild(island, "tourTitle").text, L.TOUR[0].title)
            mouseClick(findChild(island, "tourNext"))
            compare(island.tourStep, 1)
            compare(findChild(island, "tourTitle").text, L.TOUR[1].title)
            mouseClick(findChild(island, "tourNext"))
            compare(findChild(island, "tourSkip").visible, false)
            mouseClick(findChild(island, "tourNext"))
            compare(island.tourActive, false)
            compare(finished, 1)
            tryCompare(island, "mode", "compact")
        }

        function test_tour_text_fits() {
            const { island } = make(null)
            island.startTour()
            tryCompare(island, "height", 116)
            for (let i = 0; i < L.TOUR.length; ++i) {
                island.tourStep = i
                wait(0)
                compare(findChild(island, "tourBody").truncated, false, "step " + i)
            }
        }

        function test_tour_skip_and_no_accidental_open() {
            const { island } = make(null)
            let finished = 0
            island.tourFinished.connect(() => finished++)
            island.startTour()
            tryCompare(island, "height", 116)
            // A click on the card's text area does nothing.
            mouseClick(island, 100, 30)
            wait(300)
            compare(island.open, false)
            compare(island.mode, "tour")
            mouseClick(findChild(island, "tourSkip"))
            compare(finished, 1)
            compare(island.mode, "idle")
        }

        function test_tour_closes_open_panel() {
            const { island } = make(null)
            island.open = true
            island.startTour()
            compare(island.open, false)
            compare(island.mode, "tour")
        }

        // Like the Music tab's Open button, when the player can be brought forward.
        function test_home_cover_brings_the_player_forward() {
            const { island } = make({ canRaise: true })
            island.requestedTab = "home"
            island.open = true
            tryCompare(island, "height", island.size.h)
            const area = findChild(island, "cardCoverArea")
            compare(area.enabled, true)
            waitForRendering(island)
            mouseClick(area)
            compare(stage.calls.raise, 1)
            island.player = stage.fakePlayer({ canRaise: false })
            compare(area.enabled, false)
            island.player = null
            compare(area.enabled, false)
        }

        function test_keyboard_switches_tabs() {
            const { island } = make({})
            island.toggleFromKeyboard()
            tryCompare(island, "mode", "open")
            const panel = findChild(island, "homePanel")
            panel.forceActiveFocus()
            compare(panel.tab, "home")
            keyClick(Qt.Key_2)
            compare(panel.tab, "music")
            keyClick(Qt.Key_Tab)
            compare(panel.tab, "timer")
            keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
            compare(panel.tab, "music")
            // Past the last tab number nothing happens.
            keyClick(Qt.Key_9)
            compare(panel.tab, "music")
            keyClick(Qt.Key_1)
            keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
            compare(panel.tab, panel.tabKeys[panel.tabKeys.length - 1])
        }

        function test_keyboard_plays_and_seeks() {
            const { island } = make({ position: 60000000, length: 200000000 })
            island.toggleFromKeyboard()
            tryCompare(island, "mode", "open")
            const panel = findChild(island, "homePanel")
            panel.forceActiveFocus()
            keyClick(Qt.Key_Space)
            compare(stage.calls.playPause, 1)
            // Fakes are copied into the panel, so read its copy.
            keyClick(Qt.Key_Right)
            // Skips go from the counted time, which moves on a little between key presses.
            fuzzyCompare(panel.player.position, 65000000, 100000)
            keyClick(Qt.Key_Left)
            keyClick(Qt.Key_Left)
            fuzzyCompare(panel.player.position, 55000000, 100000)
        }

        function test_typing_in_a_tab_keeps_its_keys() {
            const { island } = make({})
            island.todos = createTemporaryObject(todoStoreFake, stage)
            island.toggleFromKeyboard()
            tryCompare(island, "mode", "open")
            const panel = findChild(island, "homePanel")
            panel.tab = "todo"
            const input = findChild(island, "todoInput")
            verify(input)
            input.forceActiveFocus()
            keyClick(Qt.Key_2)
            keyClick(Qt.Key_Space)
            compare(panel.tab, "todo")
            compare(input.text, "2 ")
            compare(stage.calls.playPause, 0)
        }

        function test_cover_colour_tints_music() {
            const { island } = make({ position: 50000000, length: 200000000 })
            compare(findChild(island, "bars").color, Qt.color("#e8e2d0"))
            compare(island.musicTint, island.palette.accent)
            island.coverTinted = true
            island.coverTint = "#e0403a"
            tryCompare(findChild(island, "bars"), "color", Qt.color("#e0403a"))
            compare(island.musicTint, Qt.color("#e0403a"))
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(findChild(island, "peekSeekFill").color, Qt.color("#e0403a"))
            island.open = true
            tryCompare(island, "height", island.size.h)
            compare(findChild(island, "cardProgressFill").color, Qt.color("#e0403a"))
            // No usable colour: back to the usual look.
            island.coverTinted = false
            compare(findChild(island, "cardProgressFill").color, Qt.color("#e8e2d0"))
        }

        function test_cover_flies_into_the_panel() {
            const { island } = make({})
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            island.open = true
            const flyer = findChild(stage, "coverFlyer")
            verify(flyer)
            compare(flyer.visible, true)
            const panel = findChild(island, "homePanel")
            compare(panel.coverHidden, true)
            compare(findChild(island, "cardCover").opacity, 0)
            // It lands on the card's cover and hands over to it.
            tryCompare(flyer, "visible", false, 2000)
            compare(panel.coverHidden, false)
            compare(findChild(island, "cardCover").opacity, 1)
            const card = findChild(island, "cardCover").mapToItem(stage, 0, 0)
            compare(Math.round(flyer.x), Math.round(card.x))
            compare(Math.round(flyer.y), Math.round(card.y))
            compare(Math.round(flyer.width), 56)
        }

        function test_closing_mid_flight_drops_the_flyer() {
            const { island } = make({})
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            island.open = true
            const flyer = findChild(stage, "coverFlyer")
            compare(flyer.visible, true)
            island.open = false
            compare(flyer.visible, false)
        }

        function test_no_flight_without_music() {
            const { island } = make(null)
            island.open = true
            const flyer = findChild(stage, "coverFlyer")
            compare(flyer.visible, false)
            compare(findChild(island, "homePanel").coverHidden, false)
        }

        function test_no_flight_to_a_tab_without_cover() {
            const { island } = make({})
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            island.requestedTab = "timer"
            island.open = true
            compare(findChild(stage, "coverFlyer").visible, false)
        }

        Component {
            id: lyricsFake
            QtObject {
                property bool enabled: true
                property bool wanted: false
                property string state: "synced"
                property var lines: [{ ms: 0, text: "First line" }, { ms: 30000, text: "Second line" }, { ms: 90000, text: "Third line" }]
                property string plain: ""
            }
        }

        function test_lyrics_toggle_and_seek() {
            const { island } = make({ position: 40000000, length: 200000000, canSeek: true })
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            island.animateOpen = false
            const panel = openTab(island, "music")
            const toggle = findChild(island, "lyricsToggle")
            verify(toggle.visible)
            compare(findChild(island, "lyricsView").visible, false)
            mouseClick(toggle)
            compare(lyrics.wanted, true)
            const view = findChild(island, "lyricsView")
            verify(view.visible)
            // 40 s into the song: the second line is current.
            tryCompare(view, "current", 1)
            const third = findChild(island, "lyricLine2")
            verify(third)
            // Two clicks within the double-click time count as one double-click in tests, wherever they land.
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            // Jump ahead so the list starts scrolling, then click a line straight away, mid-scroll.
            view.positionMs = 95000
            compare(view.current, 2)
            const area = findChild(island, "lyricsClickArea")
            const p = third.mapToItem(area, third.width / 2, third.height / 2)
            mouseClick(area, p.x, p.y)
            // The Music tab holds its own copy of the fake.
            compare(findChild(island, "musicPlayer").player.position, 90000000)
            // Closing the panel stops asking for lyrics.
            island.open = false
            compare(lyrics.wanted, false)
        }

        // The Music tab is made again on each open; its time must come from the island's one clock,
        // not a new one starting from Plasma's stale copy.
        function test_music_tab_shares_the_song_clock() {
            const { island } = make({ position: 40000000, length: 200000000 })
            island.animateOpen = false
            openTab(island, "music")
            const tab = findChild(island, "musicPlayer")
            verify(tab.clock !== null)
            compare(tab.clock.value, island.livePosition)
        }

        function test_lyrics_button_hidden_when_off() {
            const { island } = make({})
            const lyrics = createTemporaryObject(lyricsFake, stage)
            lyrics.enabled = false
            island.lyrics = lyrics
            island.requestedTab = "music"
            island.open = true
            tryCompare(island, "height", island.size.h)
            compare(findChild(island, "lyricsToggle").visible, false)
        }

        function test_bars_follow_sound_level() {
            const { island } = make({})
            compare(island.wantsLevel, true)
            const bar = findChild(findChild(island, "bars"), "bar1")
            island.audioLevel = 0
            tryCompare(bar, "height", 3 * findChild(island, "bars").grow)
            island.audioLevel = 1
            tryVerify(() => bar.height > 8)
            island.audioLevel = 0
            tryCompare(bar, "height", 3 * findChild(island, "bars").grow)
            // Paused: no level wanted and the bars rest.
            const paused = make({ playbackStatus: L.Status.Paused }).island
            compare(paused.wantsLevel, false)
        }

        function test_level_only_wanted_while_bars_show() {
            const { island } = make({})
            compare(island.wantsLevel, true)
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(island.wantsLevel, false)
        }

        function test_light_theme_reaches_everything() {
            const { island } = make({})
            const fill = findChild(island, "islandFill")
            compare(fill.fillColor, Qt.color("#000000"))
            island.lightTheme = true
            compare(island.palette.window, Qt.color(L.themeColors(true).window))
            compare(fill.fillColor, Qt.color(L.themeColors(true).window))
            // A faint edge keeps a light pill from melting into a light wallpaper.
            compare(fill.strokeWidth, 1)
            island.open = true
            tryCompare(island, "height", island.size.h)
            // Children inherit the palette: the panel's tabs and text follow.
            const panel = findChild(island, "homePanel")
            compare(panel.palette.windowText, Qt.color(L.themeColors(true).windowText))
        }

        function test_opacity_and_custom_colour() {
            const { island } = make(null)
            const fill = findChild(island, "islandFill")
            compare(fill.fillColor.a, 1)
            compare(island.translucent, false)
            island.fillOpacity = 0.6
            verify(Math.abs(fill.fillColor.a - 0.6) < 0.01)
            compare(island.translucent, true)
            // A custom colour fills the island and sets the palette around it.
            island.customColor = "#0b1f33"
            compare(Qt.rgba(fill.fillColor.r, fill.fillColor.g, fill.fillColor.b, 1), Qt.color("#0b1f33"))
            compare(island.palette.window, Qt.color("#0b1f33"))
            compare(island.palette.windowText, Qt.color("#ffffff"))
            compare(island.lightLook, false)
            // A pale one gets dark text and the faint edge.
            island.customColor = "#fff4dc"
            compare(island.palette.windowText, Qt.color("#111113"))
            compare(island.lightLook, true)
            compare(fill.strokeWidth, 1)
            // Back to the theme.
            island.customColor = "transparent"
            compare(island.palette.window, Qt.color("#000000"))
        }

        function test_player_chips_pick_a_player() {
            const { island } = make({ objectName: "brave", identity: "Brave" })
            island.playerChoices = [stage.fakePlayer({ objectName: "brave", identity: "Brave" }), stage.fakePlayer({ objectName: "spotify", identity: "Spotify" })]
            let picked = null
            island.playerPicked.connect(p => picked = p)
            openTab(island, "music")
            const chips = findChild(island, "playerChips")
            verify(chips.visible)
            compare(findChild(island, "playerChip0").current, true)
            compare(findChild(island, "playerChip1").current, false)
            mouseClick(findChild(island, "playerChip1"))
            compare(picked.identity, "Spotify")
            // One player: no chips.
            island.playerChoices = [stage.fakePlayer({ objectName: "brave", identity: "Brave" })]
            compare(chips.visible, false)
        }

        function test_clipboard_item_saves_as_a_new_note() {
            const { island } = make(null)
            const written = []
            island.notes = { notes: [], newId: () => "20261129-1", read: () => "", write: (id, text) => { written.push([id, text]); return true } }
            island.clipboard = { readOnly: true, items: [{ id: "a", kind: "text", text: "Keep this", pinned: false, time: Date.now() }] }
            const panel = openTab(island, "clipboard")
            const button = findChild(panel, "clipSaveNote")
            verify(button.visible)
            button.clicked()
            compare(written, [["20261129-1", "Keep this"]])
        }

        function test_clipboard_shortcut_opens_search() {
            const { island } = make(null)
            const store = createTemporaryObject(undoStoreFake, stage)
            store.items = [{ id: "c1", kind: "text", text: "hello", time: Date.now(), pinned: false }]
            island.clipboard = store
            island.openTabFromKeyboard("clipboard")
            compare(island.open, true)
            compare(island.openedByKeyboard, true)
            const panel = findChild(island, "homePanel")
            compare(panel.tab, "clipboard")
            tryVerify(() => findChild(island, "clipSearch").activeFocus)
            // Typing goes straight into the search.
            keyClick(Qt.Key_H)
            compare(findChild(island, "clipSearch").text, "h")
            // Again closes it.
            island.openTabFromKeyboard("clipboard")
            compare(island.open, false)
        }

        function test_clipboard_shortcut_switches_open_panel() {
            const { island } = make(null)
            const store = createTemporaryObject(undoStoreFake, stage)
            store.items = []
            island.clipboard = store
            island.open = true
            const panel = findChild(island, "homePanel")
            compare(panel.tab, "home")
            island.openTabFromKeyboard("clipboard")
            compare(island.open, true)
            compare(panel.tab, "clipboard")
        }

        function test_pomodoro_colours_the_countdown() {
            const { island, timer } = make(null, true)
            const text = findChild(island, "timerText")
            compare(text.color, island.palette.brightText)
            timer.pomodoro = true
            timer.phase = "work"
            compare(text.color, Qt.color("#ff6b5a"))
            timer.phase = "break"
            compare(text.color, Qt.color("#30d158"))
        }

        function test_update_count_opens_the_list() {
            const { island } = make(null)
            island.glances = ({ events: true, battery: true, time: true, weather: true, updates: true })
            island.updates = 2
            island.updatePackages = [{ name: "linux", from: "6.1-1", to: "6.2-1" }, { name: "mesa", from: "3:26.2.5-1", to: "3:26.2.6-1" }]
            island.aurUpdates = 1
            island.aurPackages = [{ name: "foo-bin", from: "1.0-1", to: "1.1-1" }]
            island.aurHelper = true
            island.refreshGlance()
            const count = findChild(island, "glanceUpdates")
            tryVerify(() => count.visible)
            // The row lays itself out on the next frame, and the pill grows to fit.
            settle(island)
            waitForRendering(island)
            mouseClick(count)
            compare(island.open, true)
            const panel = findChild(island, "homePanel")
            compare(panel.tab, "updates")
            compare(findChild(island, "updatesStatus").text, "2 updates")
            compare(findChild(island, "aurStatus").text, "1 update")
            tryVerify(() => findChild(island, "updatesRow1") !== null)
            tryVerify(() => findChild(island, "aurRow0") !== null)
            const asked = []
            island.upgradeRequested.connect(() => asked.push("official"))
            island.aurUpgradeRequested.connect(() => asked.push("aur"))
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(island, "updatesUpgrade"))
            compare(asked, ["official"])
            compare(island.open, false)
        }

        function test_updates_tab_labels_flatpaks() {
            const { island } = make(null)
            island.updates = 2
            island.updatePackages = [{ name: "linux", from: "6.1-1", to: "6.2-1" }, { name: "Zen", from: "1.24", to: "1.25", flatpak: true }]
            island.requestedTab = "updates"
            island.open = true
            tryVerify(() => findChild(island, "updatesChecksum1") !== null)
            compare(findChild(island, "updatesStatus").text, "2 updates")
            compare(findChild(island, "updatesChecksum0").visible, false)
            tryCompare(findChild(island, "updatesChecksum1"), "visible", true)
            compare(findChild(island, "updatesChecksum1").text, "Flatpak")
            compare(findChild(island, "updatesLink1").visible, false)
            verify(findChild(island, "updatesUpgrade").toolTip.includes("Flatpaks"))
            island.updatePackages = [{ name: "linux", from: "6.1-1", to: "6.2-1" }]
            verify(!findChild(island, "updatesUpgrade").toolTip.includes("Flatpaks"))
        }

        function test_updates_tab_keeps_the_aur_apart() {
            const { island } = make(null)
            island.updates = 0
            island.aurUpdates = 1
            island.aurPackages = [{ name: "foo-bin", from: "1.0-1", to: "1.1-1", link: "https://example.org/diff", diff: true },
                                  { name: "bar", from: "1-1", to: "2-1", link: "https://example.org/log", diff: false }]
            island.requestedTab = "updates"
            island.open = true
            tryVerify(() => findChild(island, "aurStatus") !== null)
            compare(findChild(island, "aurStatus").text, "needs paru or yay")
            tryVerify(() => findChild(island, "aurLink1") !== null)
            compare(findChild(island, "aurLink0").text, "Diff")
            compare(findChild(island, "aurLink1").text, "History")
            island.aurHelper = true
            compare(findChild(island, "aurStatus").text, "1 update")
            compare(findChild(island, "updatesStatus").text, "up to date")
            compare(findChild(island, "updatesUpgrade").visible, false)
            const asked = []
            island.upgradeRequested.connect(() => asked.push("official"))
            island.aurUpgradeRequested.connect(() => asked.push("aur"))
            const button = findChild(island, "aurUpgrade")
            tryCompare(button, "visible", true)
            tryVerify(() => island.width === island.size.w && island.height === island.size.h)
            mouseClick(button)
            compare(asked, ["aur"])
            compare(island.open, false)
        }

        // The island itself has a row above the AUR, and a new version counts in the glance.
        function test_updates_tab_has_the_island_itself() {
            const { island } = make(null)
            island.glances = ({ events: true, battery: true, time: true, weather: true, updates: true })
            island.updates = 0
            island.aurUpdates = 0
            const updater = createTemporaryObject(fakeUpdater, island)
            island.updater = updater
            island.requestedTab = "updates"
            island.open = true
            tryVerify(() => findChild(island, "islandUpdatesStatus") !== null)
            const row = findChild(island, "islandUpdates"), status = findChild(island, "islandUpdatesStatus"), button = findChild(island, "islandUpgrade")
            compare(row.visible, true)
            compare(row.height, 34)
            compare(status.text, "up to date")
            const changes = findChild(island, "islandChanges"), issue = findChild(island, "islandUpdateIssue")
            compare(changes.visible, false)
            compare(issue.visible, false)
            compare(button.visible, false)
            // Above the AUR, in the same column.
            const aur = findChild(island, "aurStatus")
            verify(aur.mapToItem(null, 0, 0).y > row.mapToItem(null, 0, 0).y + row.height)
            compare(Math.round(aur.parent.mapToItem(null, 0, 0).x), Math.round(row.mapToItem(null, 0, 0).x))
            updater.changes = ["One", "Two"]
            updater.state = "available"
            compare(status.text, "2 new changes")
            tryCompare(button, "visible", true)
            // What's new, as in Settings.
            compare(changes.visible, true)
            compare(changes.text, "• One\n• Two")
            compare(issue.visible, false)
            // What stands in the way, in a yellow box.
            updater.blocked = "changes"
            compare(button.visible, false)
            compare(issue.visible, true)
            verify(findChild(island, "islandUpdateIssueText").text.includes("commit or stash"))
            updater.blocked = ""
            compare(issue.visible, false)
            // A check that didn't work says so in the box.
            updater.state = "failed"
            compare(issue.visible, true)
            compare(status.text, "couldn't check")
            updater.state = "available"
            compare(issue.visible, false)
            const asked = []
            island.islandUpgradeRequested.connect(() => asked.push("island"))
            tryVerify(() => island.width === island.size.w && island.height === island.size.h)
            mouseClick(button)
            compare(asked, ["island"])
            compare(island.open, false)
            // It counts with the AUR's, the number glowing yellow.
            island.refreshGlance()
            compare(island.glance.updates, 0)
            compare(island.glance.aurUpdates, 1)
            compare(island.glance.selfUpdate, true)
            const count = findChild(island, "glanceAurUpdates")
            tryVerify(() => count.visible)
            compare(count.color, Qt.color(L.SELF_UPDATE_COLOR))
            island.aurUpdates = 2
            island.refreshGlance()
            compare(island.glance.aurUpdates, 3)
            updater.state = "current"
            island.refreshGlance()
            compare(island.glance.aurUpdates, 2)
            compare(island.glance.selfUpdate, false)
            verify(count.color !== Qt.color(L.SELF_UPDATE_COLOR))
        }

        // An override coming or going: what's there goes up out of view as the island compacts to the
        // micro island's size in its centre, then the new rises in as it opens, keeping the idle
        // island's centre. Nothing shows past the island's edges.
        function test_override_changes_over() {
            // Placed as Main.qml places it: its middle at the screen's, moved by its shift.
            const island = createTemporaryObject(shiftedComp, stage).island
            island.glances = ({ time: true, battery: true, weather: true, deviceLow: true })
            island.battery = 50
            island.weather = { temperature: 21, code: 0 }
            island.idleWidth = 60
            island.centered = "middle"
            settle(island)
            tryVerify(() => island.width === island.sizes.idle.w)
            verify(Math.abs(island.idleShift) >= 1, "the idle island is off the screen's middle: " + island.idleShift)
            const idle = findChild(island, "idleSlide")
            verify(idle.clip)
            verify(findChild(island, "miniSlide").clip)
            const centre = island.x + island.width / 2
            const idleWidth = island.width
            island.btDevices = [{ name: "Noise Earbuds", battery: 9, icon: "audio-headset", path: "/x" }]
            island.refreshGlance()
            compare(island.glance.kind, "deviceLow")
            // A picture of the glances goes up while the island changes straight to its new size,
            // never smaller than either, with the override waiting above out of view.
            const ghost = findChild(island, "changeGhost")
            tryCompare(island, "changePhase", "out", 500)
            compare(island.ghostFrom, idle)
            compare(island.shownGlance.kind, "deviceLow")
            compare(island.size.w, island.px(230))
            let up = false, least = island.width, centred = true, early = false
            tryVerify(() => {
                if (island.changePhase === "out") {
                    least = Math.min(least, island.width)
                    if (ghost.y < -5)
                        up = true
                    if (idle.rise !== -island.barHeight)
                        early = true
                    if (Math.abs(island.x + island.width / 2 - centre) > 1)
                        centred = false
                }
                return island.changePhase === "in"
            }, 1500)
            verify(up)
            verify(!early)
            verify(centred)
            verify(least >= idleWidth - 0.5, least + " vs " + idleWidth)
            // Then the override comes down from the top: once the glances have gone up and the island
            // is most of the way to its new size.
            compare(island.contentOut, 1)
            verify(island.openProgress >= 0.8, island.openProgress)
            compare(island.shownGlance.kind, "deviceLow")
            verify(idle.rise < 0, idle.rise)
            compare(findChild(island, "glanceTitle").text, "Noise Earbuds")
            tryCompare(island, "changePhase", "", 1000)
            compare(idle.rise, 0)
            tryCompare(island, "width", island.px(230))
            verify(Math.abs(island.x + island.width / 2 - centre) <= 1, (island.x + island.width / 2) + " vs " + centre)
            // And back, the same way.
            island.btDevices = []
            island.refreshGlance()
            tryCompare(island, "changePhase", "out", 500)
            tryVerify(() => island.changePhase === "in", 1000)
            compare(island.shownGlance.kind, "clock")
            verify(idle.rise < 0, idle.rise)
            tryCompare(island, "changePhase", "", 1500)
            compare(island.shownGlance.kind, "clock")
            tryCompare(island, "width", idleWidth)
            verify(Math.abs(island.x + island.width / 2 - centre) <= 1)
        }

        // The next task is the idle island's size, its check mark at the left end, the task after it.
        function test_todo_is_the_idle_islands_size() {
            const { island } = make(null)
            // Its width follows its glances, not the least width.
            island.idleWidth = 60
            island.newNotifications = 3
            settle(island)
            const idleWidth = island.width
            const todos = createTemporaryObject(todoFake, stage)
            island.todos = todos
            island.refreshGlance()
            settle(island)
            compare(island.width, idleWidth)
            const check = findChild(island, "glanceTodoCheck"), title = findChild(island, "todoTitle")
            compare(Math.round(check.mapToItem(island, 0, 0).x), 12)
            verify(title.mapToItem(island, 0, 0).x > check.mapToItem(island, check.width, 0).x)
            // The glances under it don't show.
            const shows = name => { let o = 1; for (let it = findChild(island, name); it && it !== island; it = it.parent) o *= it.visible ? it.opacity : 0; return o > 0 }
            compare(shows("glanceTime"), false)
            compare(shows("historyChip"), true)
            // A long one is cut short before new notifications at the right end.
            todos.nextOpen = { id: "t2", text: "Write the quarterly report for the whole team, with every chart and table", done: false }
            island.refreshGlance()
            settle(island)
            compare(island.width, idleWidth)
            verify(title.width < title.implicitWidth)
            const count = findChild(island, "glance-notifications")
            verify(count.visible)
            verify(title.mapToItem(island, title.width, 0).x <= count.mapToItem(island, 0, 0).x - island.px(7) + 0.5,
                   title.mapToItem(island, title.width, 0).x + " vs " + count.mapToItem(island, 0, 0).x)
            // The idle island's size follows its glances, though they don't show.
            island.glances = Object.assign({}, island.glances, { weather: true })
            island.weather = { temperature: 21, code: 0 }
            island.refreshGlance()
            settle(island)
            verify(island.width > idleWidth, island.width + " vs " + idleWidth)
            compare(island.shownGlance.kind, "todo")
            compare(Math.round(check.mapToItem(island, 0, 0).x), 12)
        }

        // Between two things that both show new notifications, their chip moves from where it was to
        // where it's going, instead of going up and coming down with the rest. A moment's flash of
        // the Activity doesn't show it at all.
        function test_new_notifications_move_to_their_place() {
            const island = createTemporaryObject(shiftedComp, stage).island
            island.glances = ({ time: true, deviceLow: true, activityChange: true })
            island.newNotifications = 3
            island.activityFlashTime = 3000
            settle(island)
            const chip = findChild(island, "historyChip"), flyer = findChild(island, "chipFlyer")
            verify(chip.visible)
            const from = chip.mapToItem(stage, 0, 0)
            island.btDevices = [{ name: "Noise Earbuds", battery: 9, icon: "audio-headset", path: "/x" }]
            island.refreshGlance()
            tryVerify(() => island.chipFlying, 1000)
            compare(chip.opacity, 0)
            verify(flyer.visible)
            // Smoothly, with the island's edge it keeps to (its spring included), never jumping.
            let last = flyer.mapToItem(stage, 0, 0).x, steady = true, upOrDown = false
            tryVerify(() => {
                if (island.chipFlying) {
                    const at = flyer.mapToItem(stage, 0, 0)
                    if (Math.abs(at.x - last) > 30)
                        steady = false
                    if (Math.abs(at.y - from.y) > 0.5)
                        upOrDown = true
                    last = at.x
                }
                return !island.chipFlying && island.changePhase === "" && island.settled
            }, 3000)
            verify(steady)
            verify(!upOrDown)
            compare(chip.opacity, 1)
            const to = chip.mapToItem(stage, 0, 0)
            verify(Math.abs(to.x - from.x) > 5, from.x + " to " + to.x)
            verify(Math.abs(last - to.x) < 2, last + " vs " + to.x)
            // An Activity's flash: no chip.
            island.btDevices = []
            island.refreshGlance()
            settle(island)
            island.kdeActivity = ({ id: "1", name: "Work", icon: "" })
            island.kdeActivity = ({ id: "2", name: "Games", icon: "" })
            tryVerify(() => island.shownGlance.kind === "activity", 2000)
            settle(island)
            compare(findChild(island, "glance-notifications").visible, false)
        }

        // An override going into the micro island goes as the idle island's sides do: the time comes
        // down from the top in the middle, and what was on either side of it closes in with the
        // island's edges and goes behind it. Nothing goes up.
        function test_override_into_the_micro_island() {
            const island = createTemporaryObject(shiftedComp, stage).island
            island.glances = ({ time: true, deviceLow: true })
            island.btDevices = [{ name: "Noise Earbuds", battery: 9, icon: "audio-headset", path: "/x" }]
            island.refreshGlance()
            settle(island)
            compare(island.shownGlance.kind, "deviceLow")
            const wide = island.width
            island.miniWhenHidden = true
            island.dodge = true
            island.windowsBehind = bigWindow
            compare(island.mini, true)
            tryCompare(island, "changePhase", "intoMini", 1000)
            const left = findChild(island, "intoMiniLeft"), right = findChild(island, "intoMiniRight"), mini = findChild(island, "miniSlide")
            compare(findChild(island, "changeGhost").visible, false)
            verify(left.visible && right.visible)
            let down = false, upward = false, lastRise = mini.rise, closing = true, lastLeft = left.width
            tryVerify(() => {
                if (island.changePhase === "intoMini") {
                    if (mini.rise < -1)
                        down = true
                    if (mini.rise < lastRise - 0.01)
                        upward = true
                    lastRise = mini.rise
                    // Each side ends where the time starts.
                    if (Math.abs(left.width - island.miniLeftEdge) > 0.5 || Math.abs(right.x - island.miniRightEdge) > 0.5)
                        closing = false
                }
                return island.changePhase === ""
            }, 2000)
            verify(down)
            verify(!upward)
            verify(closing)
            compare(island.shownMini, true)
            compare(mini.rise, 0)
            compare(island.width, island.sizes.mini.w)
            verify(island.width < wide)
        }

        // A moment's wait before any change-over (settleTime), everything as it is, like a debounce:
        // what's wanted by then is what comes. An override that changes in the meantime is the one
        // that shows; one that goes and comes straight back brings no change-over at all.
        function test_waits_to_know_what_to_show() {
            const { island } = make(null)
            island.glances = ({ time: true, deviceLow: true, events: true })
            settle(island)
            const width = island.width
            island.btDevices = [{ name: "Noise Earbuds", battery: 9, icon: "audio-headset", path: "/x" }]
            island.refreshGlance()
            compare(island.changePhase, "settle")
            // An event soon, which comes first, a moment later.
            wait(40)
            compare(island.changePhase, "settle")
            compare(island.shownGlance.kind, "clock")
            compare(island.width, width)
            island.now = () => new Date(2026, 9, 23, 16, 58)
            island.calendar = { upNext: () => [{ title: "Sync", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false }] }
            island.refreshGlance()
            compare(island.glance.kind, "event")
            const kinds = []
            tryVerify(() => {
                if (island.changePhase !== "settle" && island.changePhase !== "capture")
                    kinds.push(island.shownGlance.kind)
                return island.changePhase === "" && island.settled
            }, 3000)
            verify(!kinds.includes("deviceLow"), JSON.stringify(kinds))
            compare(island.shownGlance.kind, "event")
            compare(findChild(island, "glanceTitle").text, "Sync")
            // Going and coming straight back: nothing happens.
            const before = island.width
            island.calendar = { upNext: () => [] }
            island.refreshGlance()
            compare(island.changePhase, "settle")
            wait(30)
            island.calendar = { upNext: () => [{ title: "Sync", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false }] }
            island.refreshGlance()
            let moved = false
            const t0 = Date.now()
            while (Date.now() - t0 < 500) {
                if (island.changePhase === "out" || island.changePhase === "in" || island.width !== before)
                    moved = true
                wait(10)
            }
            verify(!moved)
            compare(island.shownGlance.kind, "event")
        }

        function test_override_from_the_micro_island() {
            const { island } = make(null)
            island.glances = ({ time: true, deviceLow: true })
            island.btDevices = [{ name: "Noise Earbuds", battery: 9, icon: "audio-headset", path: "/x" }]
            island.refreshGlance()
            island.dodge = true
            island.windowsBehind = bigWindow
            island.miniWhenHidden = true
            tryCompare(island, "shownMini", true)
            tryCompare(island, "changePhase", "", 1500)
            tryCompare(island, "height", island.sizes.mini.h)
            const mini = findChild(island, "miniSlide")
            // The pointer at the edge keeps it out.
            island.revealDelay = 5000
            island.edgeX = middleOf(island)
            island.revealed = true
            compare(island.mini, false)
            compare(island.timeMoving, false)
            // After a moment's wait, a change-over.
            compare(island.changePhase, "settle")
            tryVerify(() => island.changePhase === "capture" || island.changePhase === "outOfMini", 500)
            compare(island.leaving, "mini")
            compare(island.arriving, "idle")
            // As the idle island's sides come out: the override comes out from behind the time with the
            // island's edges, in two halves, and the time, which it doesn't show, shrinks and fades.
            const ghost = findChild(island, "changeGhost"), left = findChild(island, "outOfMiniLeft"), right = findChild(island, "outOfMiniRight")
            tryCompare(island, "changePhase", "outOfMini", 500)
            compare(island.ghostFrom, mini)
            verify(left.visible && right.visible)
            let up = false, sides = true, lastLeft = left.width
            tryVerify(() => {
                if (island.changePhase === "outOfMini") {
                    // The time shrinks and fades where it is.
                    if (ghost.scale < 0.9 && ghost.opacity < 0.9 && Math.abs(ghost.y) < 0.5)
                        up = true
                    // Each side ends where the time was, then the gap closes.
                    if (left.width < lastLeft - 0.5 && island.holeClosing === 0)
                        sides = false
                    lastLeft = left.width
                }
                return island.changePhase === ""
            }, 2000)
            verify(up)
            verify(sides)
            compare(island.shownMini, false)
            tryCompare(island, "changePhase", "", 1000)
            tryCompare(island, "width", island.px(230))
            compare(findChild(island, "glanceTitle").text, "Noise Earbuds")
            island.edgeX = -1
            island.revealed = false
            compare(island.mini, true)
            tryVerify(() => island.changePhase === "capture" || island.changePhase === "intoMini", 500)
            compare(island.leaving, "idle")
            compare(island.arriving, "mini")
            // Into the micro island as the idle island's sides go: its time comes down from the top.
            tryVerify(() => island.changePhase === "intoMini", 1000)
            verify(mini.rise < 0, mini.rise)
            compare(island.ghostFrom, findChild(island, "idleSlide"))
            tryCompare(island, "changePhase", "", 1500)
            compare(island.shownMini, true)
            tryCompare(island, "width", island.sizes.mini.w)
        }

        // Into the micro island, the time moves from where it is, however the island last came out:
        // here it never has, so the moving time hasn't been anywhere yet. With an override put away
        // the same, though the island came out through a change-over.
        function test_time_moves_from_where_it_is_into_the_micro_island_data() {
            return [{ tag: "glances", away: false }, { tag: "override put away", away: true }]
        }
        function test_time_moves_from_where_it_is_into_the_micro_island(data) {
            const island = createTemporaryObject(shiftedComp, stage).island
            island.glances = ({ time: true, battery: true, deviceLow: true })
            island.battery = 50
            island.hideOverrideScroll = true
            island.miniWhenHidden = true
            if (data.away) {
                island.btDevices = [{ name: "Noise Earbuds", battery: 9, icon: "audio-headset", path: "/x" }]
                island.refreshGlance()
                tryCompare(island, "changePhase", "", 2000)
                mouseWheel(island, island.width / 2, island.height / 2, 0, 120)
                tryCompare(island, "changePhase", "", 2000)
            }
            settle(island)
            const time = findChild(island, "glanceTime"), flyer = findChild(island, "timeFlyer")
            const was = time.mapToItem(stage, 0, 0)
            island.dodge = true
            island.windowsBehind = bigWindow
            compare(island.mini, true)
            verify(island.timeMoving)
            const start = flyer.mapToItem(stage, 0, 0)
            verify(Math.abs(start.x - was.x) <= 1 && Math.abs(start.y - was.y) <= 1, start + " vs " + was)
            // And in one smooth line, never a jump.
            let last = start.x
            tryVerify(() => {
                const x = flyer.mapToItem(stage, 0, 0).x
                if (Math.abs(x - last) > 40)
                    fail("jumped from " + last + " to " + x)
                last = x
                return !island.timeMoving
            }, 1000)
        }

        // Brought out from behind a window, it stays out with the pointer on it while it changes over,
        // compacting or not, however often: the pointer still counts as on it where it was.
        function test_stays_out_under_the_pointer_while_changing_over() {
            const { island } = make(null)
            island.glances = ({ time: true, deviceLow: true })
            island.hideOverrideScroll = true
            island.revealDelay = 100
            island.btDevices = [{ name: "Noise Earbuds", battery: 9, icon: "audio-headset", path: "/x" }]
            island.refreshGlance()
            island.dodge = true
            island.windowsBehind = bigWindow
            compare(island.tucked, true)
            island.edgeX = middleOf(island)
            tryCompare(island, "revealed", true, 1000)
            island.edgeX = -1
            settle(island)
            compare(island.shownGlance.kind, "deviceLow")
            // Near the override's right end: past where the glances will end.
            const wide = island.width
            mouseMove(island, island.width - 15, island.height / 2)
            verify(island.hovered)
            let lost = false
            const watch = () => { if (!island.hovered || !island.revealed) lost = true }
            // Up, down and up again, before it settles: it narrows to the glances, but the pointer
            // still counts as on it where it was, and clicks there are its.
            mouseWheel(island, island.width - 15, island.height / 2, 0, 120)
            tryVerify(() => { watch(); return island.changePhase === "in" }, 1500)
            verify(island.width < wide - 20, island.width + " vs " + wide)
            verify(L.pointIn(Qt.point(island.hoverHeld.x + wide - 15, island.y + 5), island.inputRect, 0))
            mouseWheel(island, island.width / 2, island.height / 2, 0, -120)
            tryVerify(() => { watch(); return island.changePhase === "in" }, 1500)
            mouseWheel(island, island.width / 2, island.height / 2, 0, 120)
            // Until it has settled: then it's narrower than where the pointer is.
            tryVerify(() => {
                if (island.settled && !island.holdingHover)
                    return true
                watch()
                return false
            }, 3000)
            verify(!lost)
            // Settled, it's narrower than where the pointer is: it goes, as with the pointer off it.
            tryCompare(island, "revealed", false, 2000)
        }

        function test_scrolling_back_and_forth_with_real_timing() {
            const { island } = make(null)
            island.glances = ({ time: true, todo: true })
            island.todos = createTemporaryObject(todoFake, stage)
            island.hideOverrideScroll = true
            island.miniWhenHidden = true
            island.revealDelay = 100
            island.dodge = true
            island.windowsBehind = bigWindow
            island.refreshGlance()
            tryCompare(island, "shownMini", true, 2000)
            tryVerify(() => island.settled, 2000)
            island.edgeX = middleOf(island)
            tryCompare(island, "revealed", true, 1000)
            island.edgeX = -1
            tryVerify(() => island.settled && island.changePhase === "" && !island.shownMini, 3000)
            compare(island.shownGlance.kind, "todo")
            const full = island.width
            const at = Qt.point(Math.round(island.width * 0.47), Math.round(island.height * 0.6))
            mouseMove(island, at.x, at.y)
            verify(island.hovered)
            wait(700)
            let least = full, hoverLost = false, closed = false
            const watch = () => {
                least = Math.min(least, island.width)
                if (!island.hovered)
                    hoverLost = true
                if (!island.revealed)
                    closed = true
            }
            const scroll = (up, after) => {
                const t0 = Date.now()
                while (Date.now() - t0 < after) {
                    watch()
                    wait(5)
                }
                mouseWheel(island, at.x, at.y, 0, up ? 120 : -120)
            }
            scroll(true, 0)
            scroll(false, 171)
            scroll(true, 738)
            scroll(false, 292)
            tryVerify(() => { watch(); return island.changePhase === "" && island.settled }, 3000)
            const t1 = Date.now()
            while (Date.now() - t1 < 900) {
                watch()
                wait(10)
            }
            verify(least > full - 2, "it shrank to " + least + " of " + full)
            verify(!hoverLost)
            verify(!closed)
            compare(island.overrideAway, false)
            compare(island.shownGlance.kind, "todo")
        }

        // An Activity's flash coming out of the micro island in place of a task is as wide as any:
        // the glances that showed under the task give back their room, though they stopped showing
        // while the island was hidden.
        function test_activity_flash_from_the_micro_island_after_a_task() {
            const flash = viaMini => {
                const island = createTemporaryObject(shiftedComp, stage).island
                island.activityFlashTime = 3000
                island.glanceLayout = L.glanceLayout('{"left":["activity","desktops","jobs"],"center":["time"],"right":["weather","music","timer","updates","battery","notifications"]}')
                island.glances = ({ activity: false, activityChange: true, battery: false, desktopChange: true, desktops: true, deviceLow: true, events: true,
                                    notifications: true, time: true, todo: true, updates: true, volumes: true, weather: true })
                island.newNotifications = 2
                island.desktops = [{ id: "a", name: "1", number: 1, current: true }, { id: "b", name: "2", number: 2, current: false }, { id: "c", name: "3", number: 3, current: false }]
                island.kdeActivity = ({ id: "1", name: "Work", icon: "" })
                island.todos = createTemporaryObject(todoFake, stage)
                island.refreshGlance()
                settle(island)
                if (viaMini) {
                    island.miniWhenHidden = true
                    island.dodge = true
                    island.windowsBehind = bigWindow
                    tryVerify(() => island.shownMini && island.changePhase === "" && !findChild(island, "idleSlide").visible, 3000)
                    // The switch: the desktop first, which brings it out, then the Activity.
                    island.desktops = [{ id: "a", name: "1", number: 1, current: false }, { id: "b", name: "2", number: 2, current: true }, { id: "c", name: "3", number: 3, current: false }]
                    compare(island.mini, false)
                    wait(78)
                    island.windowsBehind = []
                }
                island.kdeActivity = ({ id: "2", name: "Gaming", icon: "" })
                tryVerify(() => island.shownGlance.kind === "activity" && island.changePhase === "" && island.settled, 3000)
                const left = findChild(island, "glanceLeft")
                return { width: island.width, left: left.width }
            }
            const direct = flash(false), fromMini = flash(true)
            compare(fromMini.left, direct.left)
            compare(fromMini.width, direct.width)
        }

        // Troubleshooting: what each element is doing, at each animation's start and end and every
        // frame in between, and nothing at all with it off.
        function test_debug_log_tracks_elements_and_animations() {
            const { island } = make(null)
            island.glances = ({ time: true, deviceLow: true })
            settle(island)
            compare(island.debugAnimating, false)
            const snap = island.debugElements()
            verify(snap.includes("idleSlide@"), snap)
            verify(snap.includes("glanceTime@"), snap)
            // Unnamed ones too, by their type (and text or icon), after the named one around them.
            verify(/idleSlide>[A-Za-z]+@/.test(snap), snap)
            verify(island.debugIsland().includes("w=" + island.width.toFixed(1)))
            island.btDevices = [{ name: "Noise Earbuds", battery: 9, icon: "audio-headset", path: "/x" }]
            island.refreshGlance()
            verify(island.debugAnimating)
            tryVerify(() => island.changePhase === "in", 2000)
            const during = island.debugElements()
            verify(during.includes("glanceTitle@"), during)
            settle(island)
            compare(island.debugAnimating, false)
        }

        // Scrolling up on an override puts it away: it goes up and the glances come down from above.
        // Down brings it back, after the glances have gone. Not the volume.
        function test_scroll_puts_an_override_away() {
            const { island } = make(null)
            island.glances = ({ time: true, deviceLow: true })
            island.hideOverrideScroll = true
            island.btDevices = [{ name: "Noise Earbuds", battery: 9, icon: "audio-headset", path: "/x" }]
            island.refreshGlance()
            tryCompare(island, "changePhase", "", 1500)
            tryCompare(island, "width", island.px(230))
            let volume = 0
            island.volumeStep.connect(n => volume += n)
            const idle = findChild(island, "idleSlide")
            mouseWheel(island, island.width / 2, island.height / 2, 0, 120)
            compare(island.overrideAway, true)
            // The override goes up as the island changes straight to the glances' size: no smaller
            // than that but for the spring's dip past it, never down to the micro island's.
            let least = island.width
            tryVerify(() => {
                if (island.changePhase === "out")
                    least = Math.min(least, island.width)
                return island.changePhase === "in"
            }, 1000)
            verify(least >= island.idleW - 0.1 * (island.px(230) - island.idleW), least + " vs " + island.idleW)
            compare(island.shownGlance.kind, "clock")
            // From the top.
            verify(idle.rise < 0)
            tryCompare(island, "changePhase", "", 1000)
            compare(island.glance.kind, "deviceLow")
            tryCompare(island, "width", island.idleW)
            verify(island.width < island.px(230))
            // Up again: nothing more.
            mouseWheel(island, island.width / 2, island.height / 2, 0, 120)
            compare(island.changePhase, "")
            // Down: back.
            mouseWheel(island, island.width / 2, island.height / 2, 0, -120)
            compare(island.overrideAway, false)
            tryCompare(island, "changePhase", "", 1500)
            compare(island.shownGlance.kind, "deviceLow")
            tryCompare(island, "width", island.px(230))
            compare(volume, 0)
            // Put away only while it shows: hidden in the micro island, it's back to the override.
            mouseWheel(island, island.width / 2, island.height / 2, 0, 120)
            compare(island.overrideAway, true)
            tryCompare(island, "changePhase", "", 1500)
            island.dodge = true
            island.windowsBehind = bigWindow
            island.miniWhenHidden = true
            compare(island.mini, true)
            // From the glances, the time moves to the micro island as usual.
            compare(island.timeMoving, true)
            compare(island.changePhase, "")
            tryCompare(island, "overrideAway", false)
            tryCompare(island, "timeMoving", false, 1000)
            compare(island.changePhase, "")
            compare(island.shownMini, true)
            // The override is what's under it now, for when it comes out.
            compare(island.shownGlance.kind, "deviceLow")
            island.revealDelay = 5000
            island.edgeX = middleOf(island)
            island.revealed = true
            // Out of it to the override: a change-over (a picture of it taken first).
            verify(["settle", "capture", "out"].includes(island.changePhase), island.changePhase)
            compare(island.timeMoving, false)
            tryCompare(island, "changePhase", "", 1500)
            compare(island.shownGlance.kind, "deviceLow")
            island.edgeX = -1
            island.revealed = false
            island.dodge = false
            island.miniWhenHidden = false
            tryCompare(island, "changePhase", "", 1500)
            // Folded away, the same.
            mouseWheel(island, island.width / 2, island.height / 2, 0, 120)
            compare(island.overrideAway, true)
            tryCompare(island, "changePhase", "", 1500)
            island.dodge = true
            island.windowsBehind = bigWindow
            compare(island.tucked, true)
            tryCompare(island, "overrideAway", false)
            island.dodge = false
            tryCompare(island, "changePhase", "", 1500)
            tryVerify(() => island.shownGlance.kind === "deviceLow")
            // Without the override the wheel is the volume's again.
            island.btDevices = []
            island.refreshGlance()
            tryCompare(island, "changePhase", "", 1500)
            mouseWheel(island, island.width / 2, island.height / 2, 0, 120)
            compare(volume, 1)
        }

        function test_low_bluetooth_device_glance() {
            const { island } = make(null)
            island.btDevices = [{ name: "Noise Earbuds", battery: 9, icon: "audio-headset", path: "/x" }]
            island.refreshGlance()
            compare(island.glance.kind, "deviceLow")
            tryCompare(findChild(island, "glanceTitle"), "text", "Noise Earbuds")
            compare(findChild(island, "glanceDetail").text, "9%")
            tryCompare(island, "width", island.px(230))
        }

        function fakeCalendar() {
            const today = new Date()
            const at = (dayOffset, h) => new Date(today.getFullYear(), today.getMonth(), today.getDate() + dayOffset, h, 0)
            const pickedDay = new Date(today.getFullYear(), today.getMonth(), 15)
            const onPicked = h => ({ title: "Event " + h, start: new Date(pickedDay.getFullYear(), pickedDay.getMonth(), 15, h), end: new Date(pickedDay.getFullYear(), pickedDay.getMonth(), 15, h + 1), allDay: false, link: "" })
            return {
                configured: true, loaded: true, ok: true, lastSuccess: new Date(),
                upNext: n => [{ title: "Standup", start: at(0, 23), end: at(0, 23), allDay: false, link: "" }],
                // Six events on the 15th, none on other days.
                occurrences: (from, to) => new Date(from).getDate() === 15 && new Date(to).getDate() === 15 ? [9, 10, 11, 12, 13, 14].map(onPicked)
                    : new Date(from).getDate() !== new Date(to).getDate() ? [onPicked(9)] : []
            }
        }

        function test_calendar_day_shows_its_events() {
            const { island } = make(null)
            island.calendar = fakeCalendar()
            island.open = true
            tryCompare(island, "height", island.size.h)
            mouseMove(island, island.width - 30, island.height - 30)
            const upNext = findChild(island, "upNext")
            compare(findChild(island, "upNextHeading").text, "UP NEXT")
            const now = new Date()
            const day15 = findChild(island, "day-" + now.getFullYear() + "-" + (now.getMonth() + 1) + "-15")
            verify(day15)
            mouseClick(day15)
            compare(upNext.day.getDate(), 15)
            compare(upNext.events.length, 6)
            // Four shown, then "+2 more".
            compare(upNext.shown.length, 4)
            compare(findChild(island, "upNextMore").text, "+2 more")
            verify(findChild(island, "pickedDay").visible)
            verify(findChild(island, "upNextBack").visible)
            // The heading names the day.
            compare(findChild(island, "upNextHeading").text, upNext.day.getDate() === now.getDate() ? "TODAY" : findChild(island, "upNextHeading").text)
            // Clicking it again goes back to what's next.
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(day15)
            compare(upNext.day, null)
            compare(findChild(island, "upNextHeading").text, "UP NEXT")
            // So does "Upcoming".
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(day15)
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(island, "upNextBack"))
            compare(upNext.day, null)
            compare(findChild(island, "pickedDay"), null)
            // The panel stayed open the whole time: nothing went to the browser.
            compare(island.open, true)
        }

        function fakeHolidays() {
            const t = new Date()
            const on = (day, title, note) => ({ title: title, note: note, allDay: true, link: "",
                                                 start: new Date(t.getFullYear(), t.getMonth(), day), end: new Date(t.getFullYear(), t.getMonth(), day + 1) })
            const today = { title: "Festival Today", note: "Observance", allDay: true, link: "",
                            start: new Date(t.getFullYear(), t.getMonth(), t.getDate()), end: new Date(t.getFullYear(), t.getMonth(), t.getDate() + 1) }
            const all = [on(8, "Diwali", "Public holiday"), on(15, "Guru Nanak Jayanti", "Public holiday"), on(15, "Some Observance", "Observance"), on(20, "Chhath Puja", "Observance")]
            return {
                upNext: n => [today],
                occurrences: (from, to) => {
                    const a = new Date(from), b = new Date(to)
                    return all.filter(e => e.start >= new Date(a.getFullYear(), a.getMonth(), a.getDate()) && e.start <= new Date(b.getFullYear(), b.getMonth(), b.getDate()))
                }
            }
        }

        function test_holidays_on_the_calendar_and_up_next() {
            const { island } = make(null)
            island.calendar = fakeCalendar()
            island.holidays = fakeHolidays()
            island.open = true
            tryCompare(island, "height", island.size.h)
            mouseMove(island, island.width - 30, island.height - 30)
            const upNext = findChild(island, "upNext")
            // Today's festival leads Up next.
            compare(upNext.events[0].title, "Festival Today")
            const now = new Date()
            const y = now.getFullYear(), m = now.getMonth() + 1
            // Public holidays show in orange on the month; festivals get an orange dot.
            verify(findChild(island, "festivalDot") !== null || now.getDate() === 20)
            // Picking the 15th lists both its holidays, tagged, with its own events.
            mouseClick(findChild(island, "day-" + y + "-" + m + "-15"))
            const titles = upNext.events.map(e => e.title)
            verify(titles.indexOf("Guru Nanak Jayanti") >= 0)
            verify(titles.indexOf("Some Observance") >= 0)
            verify(titles.indexOf("Event 9") >= 0)
            // Festivals switched off: only the public holiday stays.
            island.observances = false
            const after = upNext.events.map(e => e.title)
            verify(after.indexOf("Guru Nanak Jayanti") >= 0)
            compare(after.indexOf("Some Observance"), -1)
        }

        function test_empty_day_says_so() {
            const { island } = make(null)
            island.calendar = fakeCalendar()
            island.open = true
            tryCompare(island, "height", island.size.h)
            mouseMove(island, island.width - 30, island.height - 30)
            const now = new Date()
            mouseClick(findChild(island, "day-" + now.getFullYear() + "-" + (now.getMonth() + 1) + "-16"))
            compare(findChild(island, "upNextEmpty").text, "Nothing on this day")
        }

        Component {
            id: weatherFake
            QtObject {
                property real temperature: 31
                property int code: 2
                property real high: 33
                property real low: 24
                property string city: "Chhindwara"
                property var hours: []
                property bool ok: true
                property string forecastUrl: "https://weather.com/weather/tenday/l/22.06,78.94"
            }
        }

        function test_weather_click_opens_forecast() {
            const { island } = make(null)
            island.weather = createTemporaryObject(weatherFake, stage)
            let opened = ""
            island.linkRequested.connect(u => opened = u)
            island.open = true
            tryCompare(island, "height", island.size.h)
            mouseMove(island, island.width - 30, island.height - 30)
            const card = findChild(island, "homePanel")
            // The temperature text sits in the card.
            const deg = findChild(island, "weatherCard")
            verify(deg)
            mouseClick(deg, 20, 20)
            compare(opened, "https://weather.com/weather/tenday/l/22.06,78.94")
            compare(island.open, false)
        }

        function test_peek_shows_current_activity() {
            const { island, timer } = make(null, true)
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(findChild(island, "peekTimerText").visible, true)
            mouseClick(findChild(island, "peekTimerToggle"))
            compare(timer.pauseCalls, 1)
        }

        function test_pill_is_a_capsule_when_closed() {
            const { island } = make(null)
            island.pill = true
            tryCompare(findChild(island, "islandShape"), "r", 16)
            island.open = true
            tryCompare(findChild(island, "islandShape"), "r", 30)
        }

        function test_idle_without_player() {
            const { island } = make(null)
            compare(island.mode, "idle")
            tryCompare(island, "width", 180)
            tryCompare(island, "height", 32)
        }

        function test_compact_with_player() {
            const { island } = make()
            compare(island.mode, "compact")
            tryCompare(island, "width", 260)
            tryCompare(island, "height", 32)
            compare(findChild(island, "bars").running, true)
            const paused = make({ playbackStatus: L.Status.Paused }).island
            // A paused player no longer takes a turn; the pill goes back to idle.
            compare(paused.mode, "idle")
        }

        function test_hover_peek() {
            const { island } = make()
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(findChild(island, "title").text, "Evaluasi")
        }

        function test_click_open_and_controls() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "mode", "open")
            tryCompare(island, "height", island.size.h)
            mouseClick(findChild(island, "tab-music"))
            mouseClick(findChild(island, "playPause"))
            compare(stage.calls.playPause, 1)
            mouseClick(findChild(island, "next"))
            compare(stage.calls.next, 1)
        }

        function test_disabled_prev_ignores_click() {
            const { island } = make({ canGoPrevious: false })
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            tryCompare(island, "height", island.size.h)
            mouseClick(findChild(island, "tab-music"))
            const prev = findChild(island, "prev")
            mouseClick(prev)
            compare(stage.calls.previous, 0)
            fuzzyCompare(prev.opacity, 0.35, 0.01)
        }

        function test_open_without_player() {
            const { island } = make(null)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "mode", "open")
            tryCompare(island, "width", 860)
        }

        function test_open_survives_player_leaving() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "mode", "open")
            island.player = null
            compare(island.mode, "open")
        }

        function test_home_tab_fits_its_content() {
            for (const props of [null, {}]) {
                const { island } = make(props)
                mouseMove(island, 10, 10)
                mouseClick(island, 10, 10)
                tryCompare(island, "mode", "open")
                tryCompare(island, "height", island.size.h)
                const content = findChild(island, "tabContent")
                compare(findChild(island, "homeTab").implicitHeight, content.height)
                if (props === null)
                    verify(island.height < 420)
                mouseClick(findChild(island, "tab-music"))
                tryCompare(island, "height", 420)
                island.open = false
            }
        }

        function test_panel_shows_clock() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            tryCompare(island, "height", island.size.h)
            const panel = findChild(island, "homePanel")
            panel.now = () => new Date(2026, 9, 23, 9, 5)
            panel.refreshClock()
            compare(findChild(island, "panelTime").text, "09:05")
            compare(findChild(island, "panelDate").text, Qt.formatDate(new Date(2026, 9, 23), "ddd d MMM"))

            island.panelTime = false
            compare(findChild(island, "panelTime").visible, false)
            compare(findChild(island, "panelDate").visible, true)
            island.panelDate = false
            compare(findChild(island, "panelDate").visible, false)
        }

        function test_only_open_tab_shows_name() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            tryCompare(island, "height", island.size.h)
            tryCompare(findChild(island, "tabLabel-home"), "opacity", 1)
            compare(findChild(island, "tabLabel-music").opacity, 0)
            mouseClick(findChild(island, "tab-music"))
            tryCompare(findChild(island, "tabLabel-music"), "opacity", 1)
            tryCompare(findChild(island, "tabLabel-home"), "opacity", 0)
        }

        function test_quick_link_opens() {
            const { island } = make()
            island.links = [{ name: "Reports", url: "https://example.com" }]
            let opened = ""
            island.linkRequested.connect(url => opened = url)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            tryCompare(island, "height", island.size.h)
            mouseClick(findChild(island, "tab-more"))
            mouseClick(findChild(island, "menu-links"))
            mouseClick(findChild(island, "link-0"))
            compare(opened, "https://example.com")
            compare(island.open, false)
        }

        function test_color_tab_picks_and_copies() {
            const { island } = make()
            island.colors = ["#ff375f"]
            let picks = 0, copied = ""
            island.colorPickRequested.connect(() => picks++)
            island.copyRequested.connect(t => copied = t)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            tryCompare(island, "height", island.size.h)
            mouseClick(findChild(island, "tab-more"))
            mouseClick(findChild(island, "menu-color"))
            mouseClick(findChild(island, "format-rgb"))
            compare(copied, "rgb(255, 55, 95)")
            mouseClick(findChild(island, "pickColor"))
            compare(picks, 1)
            compare(island.open, false)
        }

        function openPanel(island) {
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            tryCompare(island, "height", island.size.h)
            return findChild(island, "homePanel")
        }
        // The panel's tab bar, as keys, left to right; "|" for the divider.
        function tabsOf(panel) {
            return panel.tabList.map(t => t.divider ? "|" : t.key)
        }

        function test_more_menu_picks_extra_tab() {
            const { island } = make()
            const panel = openPanel(island)
            // Before any is picked, the menu's first two are in the bar, after a divider.
            compare(tabsOf(panel), ["home", "music", "timer", "mixer", "todo", "|", "clipboard", "notes", "more"])
            mouseClick(findChild(island, "tab-more"))
            const menu = findChild(island, "moreMenu")
            compare(menu.visible, true)
            mouseClick(findChild(island, "menu-shelf"))
            compare(menu.visible, false)
            compare(panel.tab, "shelf")
            compare(island.recentPages[0], "shelf")
            // The two used last, in the menu's order.
            compare(tabsOf(panel).slice(-3), ["clipboard", "shelf", "more"])
            mouseClick(findChild(island, "tab-more"))
            mouseClick(findChild(island, "menu-notes"))
            compare(panel.tab, "notes")
            compare(island.recentPages.slice(0, 2), ["notes", "shelf"])
            compare(tabsOf(panel).slice(-3), ["notes", "shelf", "more"])
            compare(findChild(island, "tabLabel-notes").text, "Notes")
            compare(island.wantsKeyboard, true)
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(island, "tab-home"))
            compare(panel.tab, "home")
            compare(island.wantsKeyboard, false)
        }

        // The pages' menu can reach past the panel's edge; it takes clicks there too.
        function test_more_menu_takes_clicks_past_the_panels_edge() {
            const { island } = make()
            const panel = openPanel(island)
            compare(island.inputExtra.length, 0)
            mouseClick(findChild(island, "tab-more"))
            const menu = findChild(island, "moreMenu")
            compare(menu.visible, true)
            compare(island.inputExtra.length, 1)
            const r = island.inputExtra[0]
            const at = menu.mapToItem(island.parent, 0, 0)
            compare(Qt.rect(Math.round(r.x), Math.round(r.y), r.width, r.height), Qt.rect(Math.round(at.x), Math.round(at.y), menu.width, menu.height))
            mouseClick(findChild(island, "menu-shelf"))
            compare(menu.visible, false)
            compare(island.inputExtra.length, 0)
            island.open = false
            tryCompare(island, "open", false)
            compare(island.inputExtra.length, 0)
        }

        function test_pages_can_be_off_and_moved() {
            const { island } = make()
            island.pageLayout = ({ bar: ["todo", "home", "clipboard"], menu: ["music", "timer", "mixer", "notifications", "notes", "shelf", "links", "color", "updates"] })
            island.pagesOff = ["timer", "mixer", "updates", "links", "color"]
            island.recentPages = ["shelf"]
            const panel = openPanel(island)
            // It opens on the bar's first page.
            compare(panel.tab, "todo")
            compare(tabsOf(panel), ["todo", "home", "clipboard", "|", "music", "shelf", "more"])
            compare(panel.tabKeys, ["todo", "home", "clipboard", "music", "shelf"])
            mouseClick(findChild(island, "tab-more"))
            compare(panel.pageTabs.menu, ["music", "notes", "shelf"])
            verify(findChild(island, "menu-music") !== null)
            compare(findChild(island, "menu-timer"), null)
            mouseClick(findChild(island, "menu-notes"))
            compare(tabsOf(panel).slice(-3), ["notes", "shelf", "more"])
            // With nothing in the menu, there's no ⋯ and no divider.
            island.pageLayout = ({ bar: ["home", "timer"], menu: [] })
            island.pagesOff = []
            compare(tabsOf(panel), ["home", "timer"])
            // A page that's off still opens when something asks for it.
            island.open = false
            tryCompare(island, "open", false)
            island.pagesOff = ["updates"]
            island.requestedTab = "updates"
            island.open = true
            tryVerify(() => findChild(island, "homePanel") !== null)
            compare(findChild(island, "homePanel").tab, "updates")
        }

        function test_volume_alert_then_back() {
            const { island } = make(null)
            island.showAlert({ kind: "volume", value: 64, muted: false }, 1000)
            compare(island.mode, "alert")
            tryCompare(island, "width", 300)
            compare(findChild(island, "alertLevelText").text, "64")
            tryCompare(island, "mode", "idle")
        }

        function test_keyboard_open_ignores_far_pointer() {
            const { island } = make(null)
            island.toggleFromKeyboard()
            tryCompare(island, "mode", "open")
            wait(1000)
            compare(island.open, true)
            mouseMove(island, 20, 20)
            mouseMove(stage, 1090, 510)
            tryCompare(island, "open", false, 1500)
        }

        function test_keyboard_toggle_and_escape() {
            const { island } = make(null)
            island.toggleFromKeyboard()
            tryCompare(island, "mode", "open")
            island.toggleFromKeyboard()
            compare(island.open, false)
            island.toggleFromKeyboard()
            tryCompare(island, "mode", "open")
            findChild(island, "homePanel").forceActiveFocus()
            keyClick(Qt.Key_Escape)
            compare(island.open, false)
            compare(island.openedByKeyboard, false)
        }

        function test_hides_behind_full_screen() {
            const { island } = make(null)
            island.coveredByFullScreen = true
            tryCompare(island, "height", 0)
            verify(!island.wantsFront)
            island.showAlert({ kind: "notification", title: "Rina", body: "hi", icon: "", desktopEntry: "" }, 400)
            verify(island.wantsFront)
            tryCompare(island, "height", 64)
            tryCompare(island, "height", 0, 2000)
            tryCompare(island, "wantsFront", false)
        }

        function test_tucked_pill_shows_nothing() {
            const { island } = make(null)
            island.coveredByFullScreen = true
            verify(island.clip)
            island.showAlert({ kind: "volume", value: 40, muted: false }, 1000)
            verify(!island.clip)
        }

        function test_repeated_levels_stay_in_front() {
            const { island } = make(null)
            island.coveredByFullScreen = true
            tryCompare(island, "height", 0)
            // Long enough to finish growing; the repeats below each keep it up for 300 ms.
            island.showAlert({ kind: "volume", value: 40, muted: false }, 1500)
            tryCompare(island, "height", 32)
            for (let i = 0; i < 4; ++i) {
                wait(150)
                island.showAlert({ kind: "volume", value: 45 + i * 5, muted: false }, 300)
                verify(island.wantsFront)
                verify(island.height > 20)
            }
        }

        function test_full_screen_ends_during_alert() {
            const { island } = make(null)
            island.coveredByFullScreen = true
            island.showAlert({ kind: "volume", value: 40, muted: false }, 2000)
            tryCompare(island, "height", 32)
            island.coveredByFullScreen = false
            verify(!island.wantsFront)
            island.alert = null
            tryCompare(island, "height", island.barHeight)
        }

        function test_never_in_front_without_full_screen() {
            const { island } = make(null)
            island.showAlert({ kind: "volume", value: 40, muted: false }, 300)
            verify(!island.wantsFront)
        }

        function test_capslock_alert() {
            const { island } = make(null)
            island.showAlert({ kind: "capslock", on: true }, 3000)
            compare(findChild(island, "capsLockAlertText").text, "Caps Lock on")
            island.showAlert({ kind: "capslock", on: false }, 3000)
            compare(findChild(island, "capsLockAlertText").text, "Caps Lock off")
        }

        function test_numlock_alert() {
            const { island } = make(null)
            island.showAlert({ kind: "numlock", on: true }, 3000)
            tryCompare(findChild(island, "numLockAlert"), "visible", true)
            compare(findChild(island, "capsLockAlert").visible, false)
            compare(findChild(island, "numLockAlertText").text, "Num Lock on")
            tryCompare(island, "height", 32)
            island.showAlert({ kind: "numlock", on: false }, 3000)
            compare(findChild(island, "numLockAlertText").text, "Num Lock off")
        }

        function test_privacy_alert() {
            const { island } = make(null)
            island.showAlert({ kind: "privacy", app: "Zoom", device: "microphone" }, 3000)
            tryCompare(island, "width", 330)
            compare(findChild(island, "privacyAlertApp").text, "Zoom")
            compare(findChild(island, "privacyAlertText").text, "is using the microphone")
            island.showAlert({ kind: "privacy", app: "Firefox", device: "camera" }, 3000)
            compare(findChild(island, "privacyAlertText").text, "is using the camera")
        }

        function test_notification_click_opens_app() {
            const { island } = make(null)
            let opened = ""
            island.notificationClicked.connect(e => opened = e)
            island.showAlert({ kind: "notification", title: "Rizky", body: "hi", icon: "discord", desktopEntry: "discord" }, 5000)
            tryCompare(island, "height", 64)
            compare(findChild(island, "alertTitle").text, "Rizky")
            mouseClick(island, 40, 30)
            compare(opened, "discord")
            compare(island.mode, "idle")
            compare(island.open, false)
        }

        function test_notification_buttons_run_actions() {
            const { island } = make(null)
            const ran = []
            let opened = ""
            island.notificationAction.connect((id, key) => ran.push(id + ":" + key))
            island.notificationClicked.connect(e => opened = e)
            island.showAlert({ kind: "notification", title: "Rina", body: "hi", icon: "", desktopEntry: "org.telegram.desktop",
                               serverId: 32, hasDefault: true, buttons: [{ key: "mark", label: "Mark as read" }, { key: "mute", label: "Mute" }] }, 5000)
            tryCompare(island, "height", 100)
            compare(findChild(island, "notificationButtons").visible, true)
            mouseClick(findChild(island, "notificationButton1"))
            compare(ran, ["32:mute"])
            compare(opened, "")
            compare(island.mode, "idle")
        }

        function test_notification_click_uses_default_action() {
            const { island } = make(null)
            const ran = []
            let opened = ""
            island.notificationAction.connect((id, key) => ran.push(id + ":" + key))
            island.notificationClicked.connect(e => opened = e)
            island.showAlert({ kind: "notification", title: "Rina", body: "hi", icon: "", desktopEntry: "org.telegram.desktop",
                               serverId: 7, hasDefault: true, buttons: [] }, 5000)
            tryCompare(island, "height", 64)
            compare(findChild(island, "notificationButtons").visible, false)
            mouseClick(island, 40, 30)
            compare(ran, ["7:default"])
            compare(opened, "")
        }

        function test_notification_waits_while_hovered() {
            const { island } = make(null)
            island.showAlert({ kind: "notification", title: "t", body: "", icon: "", desktopEntry: "" }, 200)
            mouseMove(island, 20, 20)
            wait(400)
            compare(island.mode, "alert")
            mouseMove(stage, 1090, 510)
            tryCompare(island, "mode", "idle")
        }

        function test_notification_line_runs_down() {
            const { island } = make(null)
            const note = title => ({ kind: "notification", title: title, body: "", icon: "", desktopEntry: "" })
            const line = findChild(island, "notificationLine"), fill = findChild(island, "notificationLineFill")
            island.showAlert(note("one"), 1500)
            tryCompare(line, "visible", true)
            tryCompare(island, "width", 400)
            verify(fill.width > line.width * 0.5, "starts long: " + fill.width + " of " + line.width)
            tryVerify(() => fill.width < line.width * 0.5, 1500)
            verify(island.alert !== null)
            // The next one starts over.
            island.showAlert(note("two"), 1500)
            compare(island.alertLeft, 1)
            const start = Date.now()
            tryVerify(() => island.alert === null, 3000)
            const took = Date.now() - start
            verify(took > 1300 && took < 2200, "closed after " + took + " ms")
            verify(island.alertLeft < 0.1, "nearly gone when it closes: " + island.alertLeft)
            // Other alerts have no line.
            island.showAlert({ kind: "volume", value: 40, muted: false }, 1000)
            tryCompare(findChild(island, "singleLevel"), "visible", true)
            compare(line.visible, false)
            tryVerify(() => island.alert === null, 2000)
        }

        function test_notification_line_waits_while_hovered() {
            const { island } = make(null)
            island.showAlert({ kind: "notification", title: "t", body: "", icon: "", desktopEntry: "" }, 1000)
            tryVerify(() => island.alertLeft < 0.7, 1000)
            mouseMove(island, 20, 20)
            tryCompare(island, "alertHeld", true)
            const held = island.alertLeft
            verify(held > 0 && held < 0.8)
            wait(1200)
            // Longer than it had left, and the line hasn't moved.
            verify(island.alert !== null)
            compare(island.alertLeft, held)
            // It goes on from there rather than starting over.
            mouseMove(stage, 1090, 510)
            tryCompare(island, "alertHeld", false)
            verify(island.alertLeft <= held + 0.01)
            const start = Date.now()
            tryVerify(() => island.alert === null, 2000)
            verify(Date.now() - start < 1000 * held + 400, "closed after " + (Date.now() - start) + " ms, with " + held + " of 1000 left")
        }

        function test_notification_line_waits_for_one_that_arrives_under_the_pointer() {
            const { island } = make(null)
            mouseMove(island, 20, 20)
            tryCompare(island, "hovered", true)
            island.showAlert({ kind: "notification", title: "t", body: "", icon: "", desktopEntry: "" }, 200)
            wait(400)
            verify(island.alert !== null)
            compare(island.alertLeft, 1)
            // A volume alert taking its place closes on time, even under the pointer.
            island.showAlert({ kind: "volume", value: 40, muted: false }, 200)
            tryVerify(() => island.alert === null, 1500)
        }

        function test_notification_line_follows_the_top_edge_data() {
            return [
                { tag: "notch", pill: false, ear: 8 },
                { tag: "notch with small curves", pill: false, ear: 2 },
                { tag: "notch without curves", pill: false, ear: 0 },
                { tag: "floating pill", pill: true, ear: 8 }
            ]
        }

        function test_notification_line_follows_the_top_edge(data) {
            const { island } = make(null)
            island.earSize = data.ear
            island.pill = data.pill
            island.palette.accent = "#ff0000"
            tryCompare(island, "pillAmount", data.pill ? 1 : 0, 2000)
            for (const buttons of [[], [{ key: "ok", label: "OK" }]]) {
                // Held at full, so its whole length is in the accent colour.
                mouseMove(island, 20, 10)
                tryCompare(island, "hovered", true)
                island.showAlert({ kind: "notification", title: "t", body: "b", icon: "", desktopEntry: "", buttons: buttons }, 5000)
                compare(island.alertLeft, 1)
                tryCompare(island, "height", island.size.h)
                tryCompare(island, "width", 400)
                tryCompare(findChild(island, "notificationLine").parent, "opacity", 1)
                const line = findChild(island, "notificationLine"), shape = findChild(island, "islandShape")
                tryCompare(shape, "r", island.size.r)
                const ear = data.pill ? 0 : data.ear
                compare(line.mapToItem(island, 0, 0), Qt.point(-ear, 0))
                compare(line.width, 400 + 2 * ear)
                compare(findChild(island, "notificationLineFill").width, line.width)
                verify(line.height <= findChild(island, "alertTitle").mapToItem(island, 0, 0).y)

                waitForRendering(island, 200)
                const image = grabImage(stage)
                const at = island.mapToItem(stage, 0, 0)
                const red = (x, y) => { const c = image.pixel(Math.round(at.x + x), Math.round(at.y + y)); return c.r > 0.8 && c.g < 0.3 }
                for (const flip of [false, true]) {
                    const isRed = (x, y) => red(flip ? 399 - x : x, y)
                    const end = data.tag + (flip ? ", right end" : ", left end")
                    verify(isRed(200, 0) && isRed(200, 2) && !isRed(200, 3), "3 px from the very top")
                    if (data.pill) {
                        // Reaches the corner's curve, and never outside it.
                        verify(isRed(shape.topR + 1, 0), end)
                        verify(isRed(shape.topR - 6, 2), end)
                        verify(!isRed(2, 0) && !isRed(2, 2), end + " stays inside")
                    } else {
                        verify(isRed(0, 0) && isRed(0, 2), end)
                        if (data.ear === 8) {
                            verify(isRed(-4, 0), end + " follows the curve out")
                            verify(!isRed(-6, 2), end + " stays inside the curve")
                        }
                        verify(!isRed(-data.ear - 1, 0), end + " stops at the edge")
                    }
                }
                island.alert = null
                mouseMove(stage, 1090, 510)
                tryCompare(island, "hovered", false)
            }
        }

        function test_notification_line_leaves_the_background_as_it_was() {
            const backdrop = createTemporaryObject(backdropComp, stage)
            for (const opacity of [0.5, 1]) {
                const { island } = make(null)
                island.palette.accent = "#ff0000"
                island.fillOpacity = opacity
                island.showAlert({ kind: "notification", title: "t", body: "b", icon: "", desktopEntry: "" }, 3000)
                tryCompare(island, "width", 400)
                tryCompare(island, "height", 64)
                tryVerify(() => island.alertLeft < 0.6, 3000)
                const image = grabImage(stage)
                const at = island.mapToItem(stage, 0, 0)
                const colour = (x, y) => String(image.pixel(Math.round(at.x + x), Math.round(at.y + y)))
                compare(colour(20, 0), "#ff0000")
                // Where the line has gone, the top rows look like the rest of the island.
                for (const x of [300, 350, 399])
                    for (const y of [0, 1, 2])
                        compare(colour(x, y), colour(200, 6), x + "," + y + " at opacity " + opacity)
                if (opacity < 1)
                    verify(colour(300, 0) !== "#000000", "see-through")
                island.alert = null
                island.visible = false
            }
            backdrop.visible = false
        }

        function test_notification_line_takes_no_room() {
            const { island } = make(null)
            for (const [buttons, height, title] of [[[], 64, 12], [[{ key: "ok", label: "OK" }], 100, 13]]) {
                island.showAlert({ kind: "notification", title: "t", body: "b", icon: "", desktopEntry: "", buttons: buttons }, 5000)
                tryCompare(island, "height", height)
                compare(island.y, 20)
                // Centred in the space it had before there was a line.
                const item = findChild(island, "alertTitle").parent.parent
                compare(item.y, 12)
                compare(item.height, height - 12 - (buttons.length ? 48 : 14))
            }
        }

        function test_job_alert_failed() {
            const { island } = make(null)
            island.showAlert({ kind: "job", ok: false, title: "Copy failed", body: "Photos 2026 · Not enough free space", folder: "" }, 4000)
            tryCompare(island, "height", 64)
            compare(island.width, 400)
            verify(findChild(island, "jobAlert").visible)
            const title = findChild(island, "jobAlertTitle")
            compare(title.text, "Copy failed")
            compare(title.color, Qt.color("#ff8a8a"))
            compare(findChild(island, "jobAlertBody").text, "Photos 2026 · Not enough free space")
        }

        function test_job_alert_click_opens_folder() {
            const { island } = make(null)
            let opened = ""
            island.linkRequested.connect(u => opened = u)
            island.showAlert({ kind: "job", ok: true, title: "Downloaded", body: "a.iso", folder: "file:///home/alnyz/Downloads" }, 4000)
            tryCompare(island, "height", 64)
            compare(findChild(island, "jobAlertTitle").color, Qt.color("#ffffff"))
            mouseClick(island, 40, 30)
            compare(opened, "file:///home/alnyz/Downloads")
            compare(island.mode, "idle")
            compare(island.open, false)
        }

        function test_device_alert() {
            const { island } = make(null)
            island.showAlert({ kind: "device", name: "Galaxy Buds2", icon: "audio-headset", connected: true, battery: 82 }, 5000)
            tryCompare(island, "height", 72)
            compare(findChild(island, "deviceName").text, "Galaxy Buds2")
            compare(findChild(island, "deviceBattery").text, "82%")
            compare(findChild(island, "deviceBattery").visible, true)
        }

        // With room to spare they fit in; on an island as wide as what's in it, they widen it.
        function test_privacy_dots_widen_pill() {
            const { island } = make(null)
            island.idleWidth = 60
            settle(island)
            const width = island.width
            island.micApps = ["Discord"]
            compare(findChild(island, "micDot").visible, true)
            compare(findChild(island, "cameraDot").visible, false)
            tryVerify(() => island.width > width)
        }

        function fakeHistory(save) {
            return { settings: { save: save }, groups: [], lastSeen: 0, markSeen() {}, remove() {}, clear() {} }
        }

        function test_notifications_tab_badge() {
            const { island } = make(null)
            island.history = fakeHistory(true)
            island.newNotifications = 4
            island.open = true
            const badge = findChild(island, "notificationsBadge")
            tryVerify(() => badge !== null && badge.visible)
            compare(findChild(badge, "notificationsBadgeText").text, "4")
        }

        function test_notifications_tab_hidden_when_not_saving() {
            const { island } = make(null)
            island.history = fakeHistory(false)
            island.open = true
            tryCompare(island, "mode", "open")
            verify(findChild(island, "tab-home") !== null)
            compare(findChild(island, "tab-notifications"), null)
        }

        function test_close_on_notifications_tab_marks_seen() {
            const { island } = make(null)
            let left = 0
            island.notificationsLeft.connect(() => left++)
            island.history = fakeHistory(true)
            island.requestedTab = "notifications"
            island.open = true
            tryCompare(findChild(island, "homePanel"), "tab", "notifications")
            island.open = false
            tryVerify(() => left === 1)
            wait(100)
            compare(left, 1)
        }

        function test_leaving_notifications_tab_marks_seen() {
            const { island } = make(null)
            let left = 0
            island.notificationsLeft.connect(() => left++)
            island.history = fakeHistory(true)
            island.requestedTab = "notifications"
            island.open = true
            tryCompare(findChild(island, "homePanel"), "tab", "notifications")
            // Once it's open: while it grows, the tabs past its edges can't be seen or clicked.
            tryCompare(findChild(island, "panelClip"), "clip", false)
            mouseClick(findChild(island, "tab-music"))
            compare(left, 1)
        }

        function test_notification_row_click_closes_panel() {
            const { island } = make(null)
            let opened = ""
            island.notificationClicked.connect((e, origin) => opened = e + "|" + origin)
            island.history = fakeHistory(true)
            island.requestedTab = "notifications"
            island.open = true
            const tab = findChild(island, "notificationsTab")
            tryVerify(() => tab.item !== null)
            // A saved browser notification keeps the site it came from.
            tab.item.openRequested("r1", "brave-browser", "web.whatsapp.com")
            compare(opened, "brave-browser|web.whatsapp.com")
            compare(island.open, false)
        }

        function test_shelf_drop_opens_shelf() {
            const { island } = make(null)
            island.addToShelf(["file:///tmp/a.pdf", "file:///tmp/b.png"])
            compare(island.shelf.length, 2)
            compare(island.open, true)
            tryCompare(findChild(island, "homePanel"), "tab", "shelf")
            compare(findChild(island, "shelfCount").text, "2")
        }

        function test_open_starts_on_home() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            tryCompare(island, "height", island.size.h)
            mouseClick(findChild(island, "tab-music"))
            compare(findChild(island, "homePanel").tab, "music")
            mouseMove(stage, 1090, 510)
            wait(700)
            compare(island.open, false)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "mode", "open")
            compare(findChild(island, "homePanel").tab, "home")
        }

        function test_long_title_elides() {
            const { island } = make({ track: "x".repeat(200) })
            mouseMove(island, 10, 10)
            tryCompare(island, "width", 390)
            compare(findChild(island, "title").truncated, true)
        }

        function test_peek_bar_moves_while_playing_without_position_updates() {
            const { island } = make()
            mouseMove(island, 10, 10)
            tryCompare(island, "width", 390)
            const fill = findChild(island, "peekSeekFill")
            const before = fill.width
            tryVerify(() => fill.width > before)
        }

        function test_peek_has_previous_and_next() {
            const { island } = make()
            mouseMove(island, 10, 10)
            tryCompare(island, "width", 390)
            mouseClick(findChild(island, "peekPrevious"))
            mouseClick(findChild(island, "peekNext"))
            compare(stage.calls.previous, 1)
            compare(stage.calls.next, 1)
        }

        function test_compact_title_scrolls_only_when_too_long() {
            const { island } = make({ track: "x".repeat(200) })
            tryCompare(findChild(island, "compactTitle"), "scrolls", true)
            const short = make({ track: "Hi" })
            tryCompare(findChild(short.island, "compactTitle"), "scrolls", false)
        }

        function test_pill_shows_the_lyric_line() {
            const { island } = make({ position: 40000000 })
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            tryCompare(island, "wantsLyrics", true)
            compare(island.showsLyricLine, true)
            // The clock starts at the player's own position, 40 s into the song.
            tryCompare(findChild(island, "compactTitleText"), "text", "Second line")
            // Without synced lyrics the title is back.
            lyrics.state = "plain"
            tryCompare(findChild(island, "compactTitleText"), "text", "Evaluasi")
        }

        function test_pill_lyrics_only_while_music_shows() {
            const { island } = make({})
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            tryCompare(island, "wantsLyrics", true)
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(island.wantsLyrics, false)
            tryCompare(findChild(island, "title"), "text", "Evaluasi")
        }

        function test_pill_lyrics_can_be_turned_off() {
            const { island } = make({})
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            island.pillLyrics = false
            compare(island.wantsLyrics, false)
            compare(findChild(island, "compactTitleText").text, "Evaluasi")
        }

        function test_long_lyric_widens_the_pill() {
            const { island } = make({ position: 40000000 })
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            // A line that doesn't fit the usual width, but does fit the screen.
            lyrics.lines = [{ ms: 0, text: "x".repeat(50) }]
            tryCompare(island, "wantsLyrics", true)
            tryVerify(() => island.width > island.compactWidth)
            const area = findChild(island, "compactTitle")
            compare(area.scrolls, false)
            // Centred between the cover and the bars.
            const text = findChild(island, "compactTitleText")
            tryVerify(() => Math.abs((text.mapToItem(island, 0, 0).x + text.width / 2)
                                     - (area.mapToItem(island, 0, 0).x + area.width / 2)) < 2)
        }

        function test_too_long_lyric_still_scrolls() {
            const { island } = make({})
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            lyrics.lines = [{ ms: 0, text: "y".repeat(400) }]
            tryCompare(island, "wantsLyrics", true)
            tryCompare(findChild(island, "compactTitle"), "scrolls", true)
            // It never grows past the screen it sits on.
            tryVerify(() => island.width <= stage.width - 20)
        }

        function test_too_long_lyric_with_dots_fits_the_screen() {
            const { island } = make({})
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            lyrics.lines = [{ ms: 0, text: "y".repeat(400) }]
            island.micApps = ["Discord"]
            island.cameraApps = ["Discord"]
            island.shelf = ["file:///tmp/a"]
            tryCompare(island, "wantsLyrics", true)
            tryVerify(() => island.width > island.compactWidth)
            wait(600)
            verify(island.width <= stage.width - 20, island.width + " > " + (stage.width - 20))
        }

        function test_leave_closes_after_delay() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "mode", "open")
            mouseMove(stage, 1090, 510)
            wait(700)
            compare(island.open, false)
        }

        function test_close_on_focus_lost_ignores_the_pointer() {
            const { island } = make()
            compare(island.takesKeyboard, false)
            island.closeOnFocusLost = true
            // Only while it's open does it want the keyboard.
            compare(island.wantsKeyboard, false)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "mode", "open")
            tryCompare(island, "wantsKeyboard", true)
            compare(island.takesKeyboard, true)
            mouseMove(stage, 1090, 510)
            wait(1200)
            compare(island.open, true)
            // Switching back while it's open goes by the pointer again.
            island.closeOnFocusLost = false
            tryCompare(island, "open", false, 1500)
            compare(island.wantsKeyboard, false)
        }

        function test_device_menu_keeps_the_panel_open() {
            const { island } = make()
            const device = (n, on) => ({ name: n, description: n, ports: [], activePortIndex: -1, default: on, volume: 0, muted: false, iconName: "" })
            island.sound = { outputs: [device("One", true), device("Two", false)], inputs: [], apps: [], micLevel: -1, monitorMic: false }
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "mode", "open")
            tryCompare(island, "height", island.size.h)
            findChild(island, "homePanel").tab = "mixer"
            tryVerify(() => findChild(island, "outputMenu") !== null)
            waitForRendering(island)
            const button = findChild(island, "outputMenu")
            mouseMove(button, 20, 10)
            mouseClick(button)
            tryVerify(() => findChild(island, "output-1") !== null)
            waitForRendering(island)
            const row = findChild(island, "output-1")
            mouseMove(row, 20, 10)
            mouseMove(row, 30, 12)
            wait(1000)
            compare(island.open, true)
            compare(findChild(island, "outputList").visible, true)
        }

        function test_open_paused_refreshes_position() {
            const { island } = make({ playbackStatus: L.Status.Paused })
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "mode", "open")
            compare(stage.calls.positionUpdates, 1)
        }
    }
}
