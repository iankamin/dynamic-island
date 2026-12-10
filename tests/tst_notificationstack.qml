import QtQuick
import QtTest
import "../qml"
import "../qml/logic.js" as L

Item {
    id: stage
    width: 1366
    height: 500

    property var calls: []

    Component {
        id: appSettingsComp
        QtObject {
            property var values: ({ other: false, name: "Telegram Desktop", popups: true, dnd: false, history: true, badges: true, hasBadges: true })
            signal changed()
            function load(entry, service) { return values }
        }
    }
    Component {
        id: comp
        NotificationStack {
            width: 1366
            height: 460
            usualTime: 60000
            palette.accent: "#ff0000"
            onClicked: id => stage.calls.push("click " + id)
            onActionClicked: (id, key) => stage.calls.push("action " + id + " " + key)
            onReplied: (id, text) => stage.calls.push("reply " + id + " " + text)
            onClosed: id => stage.calls.push("close " + id)
            onSwiped: (id, read) => stage.calls.push("swipe " + id + " " + (read ? "read" : "unread"))
            onConfigured: id => stage.calls.push("configure " + id)
            onExpanded: id => stage.calls.push("expanded " + id)
            onAppRuleToggled: (note, option, on) => stage.calls.push("app " + note.id + " " + option + " " + on)
            onTitleRuleToggled: (note, option, on) => stage.calls.push("title " + note.id + " " + option + " " + on)
            onTimedOut: id => stage.calls.push("timeout " + id)
            onLinkRequested: url => stage.calls.push("link " + url)
        }
    }

    TestCase {
        name: "NotificationStack"
        when: windowShown

        function init() {
            stage.calls = []
            mouseMove(stage, 5, 495)
        }
        function note(id, extra) {
            return Object.assign({ id: id, title: "Title " + id, body: "Body " + id, app: "App", icon: "", desktopEntry: "org.example." + id, urgency: 1, timeout: -1,
                                   buttons: [], hasDefault: false, hasReply: false, files: [], front: true }, extra)
        }
        function make(props) { return createTemporaryObject(comp, stage, props || {}) }
        function card(stack, id) { return findChild(stack, "card-" + id) }
        function middle(c) { return c.x + c.width / 2 }
        function settle(stack) {
            tryVerify(() => stack.order.every(id => card(stack, id) && card(stack, id).grow === 1
                            && Math.abs(middle(card(stack, id)) - card(stack, id).target) < 0.01 && card(stack, id).width === stack.cardWidth), 3000)
        }
        // Side by side in order, without touching, and as far from one edge of the screen as from the other.
        function checkRow(stack, ids) {
            compare(stack.order, ids)
            settle(stack)
            const cards = ids.map(id => card(stack, id))
            for (let i = 1; i < cards.length; ++i) {
                const space = cards[i].x - (cards[i - 1].x + cards[i - 1].width)
                fuzzyCompare(space, stack.gap, 0.01, "space before " + ids[i])
                verify(space >= 2 * stack.ear, "their curves don't overlap")
            }
            const left = cards[0].x - stack.ear, last = cards[cards.length - 1]
            const right = stack.width - (last.x + last.width + stack.ear)
            fuzzyCompare(left, right, 0.01, "centred")
            verify(left >= 0, "on the screen: " + left)
        }

        function test_new_ones_go_on_the_right_and_all_stay_centered() {
            const s = make()
            s.add(note("1"))
            checkRow(s, ["1"])
            fuzzyCompare(middle(card(s, "1")), 683, 0.01)
            const before = card(s, "1").x
            s.add(note("2"))
            checkRow(s, ["1", "2"])
            verify(card(s, "1").x < before, "the first moved over")
            verify(card(s, "2").x > card(s, "1").x)
            s.add(note("3"))
            checkRow(s, ["1", "2", "3"])
            compare(s.cardWidth, 400)
            // Three and their curves fit on a 1366 px screen.
            verify(card(s, "3").x + 400 + s.ear <= 1366)
        }

        function test_they_slide_rather_than_jump() {
            const s = make()
            s.add(note("1"))
            settle(s)
            const start = card(s, "1").x
            s.add(note("2"))
            const end = card(s, "1").target - 200
            tryVerify(() => card(s, "1").x < start - 5 && card(s, "1").x > end + 5, 1000, "seen on the way")
            // The new one grows where it belongs instead of sliding in.
            fuzzyCompare(middle(card(s, "2")), card(s, "2").target, 0.01)
            checkRow(s, ["1", "2"])
        }

        function test_any_can_leave_and_the_rest_close_up() {
            for (const gone of ["1", "2", "3"]) {
                const s = make()
                for (const id of ["1", "2", "3"]) s.add(note(id))
                settle(s)
                s.remove(gone)
                checkRow(s, ["1", "2", "3"].filter(id => id !== gone))
                tryVerify(() => card(s, gone) === null, 2000, "it folds away")
                verify(!s.notes[gone])
            }
        }

        function test_several_can_leave_at_once() {
            const s = make()
            for (const id of ["1", "2", "3", "4", "5", "6"]) s.add(note(id))
            settle(s)
            for (const id of ["1", "2", "3"]) s.remove(id)
            checkRow(s, ["4", "5", "6"])
            tryVerify(() => ["1", "2", "3"].every(id => card(s, id) === null && !s.notes[id]), 2000)
            compare(s.waiting, [])
            s.clear()
            compare(s.count, 0)
            tryVerify(() => Object.keys(s.notes).length === 0 && s.shapes().length === 0, 2000)
            compare(s.lowest, 0)
        }

        function test_others_wait_for_room() {
            const s = make()
            for (const id of ["1", "2", "3", "4", "5"]) s.add(note(id))
            compare(s.waiting, ["4", "5"])
            checkRow(s, ["1", "2", "3"])
            compare(card(s, "4"), null)
            const chip = findChild(s, "moreChip")
            tryCompare(chip, "opacity", 1)
            compare(findChild(s, "moreText").text, "+2")
            // The next one goes on the right too.
            s.remove("2")
            compare(findChild(s, "moreText").text, "+1")
            checkRow(s, ["1", "3", "4"])
            // One that's waiting can be taken back or changed without being shown.
            s.update(note("5", { title: "Changed" }))
            compare(s.waiting, ["5"])
            s.remove("5")
            compare(s.waiting, [])
            tryCompare(chip, "visible", false)
            s.remove("1")
            checkRow(s, ["3", "4"])
        }

        function test_only_shown_ones_run_out() {
            const s = make({ usualTime: 700 })
            for (const id of ["1", "2", "3"]) s.add(note(id, { timeout: 60000 }))
            s.add(note("4"))
            wait(1000)
            compare(stage.calls, [])
            s.remove("1")
            tryVerify(() => stage.calls.includes("timeout 4"), 3000)
            compare(stage.calls, ["timeout 4"])
        }

        function test_times() {
            const s = make({ usualTime: 600 })
            s.add(note("usual"))
            s.add(note("stays", { timeout: 0, urgency: 2 }))
            s.add(note("own", { timeout: 1500 }))
            settle(s)
            compare(findChild(card(s, "usual"), "cardLine").visible, true)
            compare(findChild(card(s, "stays"), "cardLine").visible, false)
            tryVerify(() => stage.calls.length === 1, 2000)
            compare(stage.calls[0], "timeout usual")
            s.remove("usual")
            tryVerify(() => stage.calls.length === 2, 3000)
            compare(stage.calls[1], "timeout own")
            wait(500)
            compare(stage.calls.length, 2)
        }

        function test_pointing_at_one_only_holds_that_one() {
            const s = make({ usualTime: 1200 })
            s.add(note("1"))
            s.add(note("2"))
            settle(s)
            mouseMove(card(s, "1"), 200, 30)
            tryCompare(card(s, "1"), "hovered", true)
            tryVerify(() => stage.calls.includes("timeout 2"), 3000)
            wait(600)
            compare(stage.calls, ["timeout 2"])
            const held = card(s, "1").timeLeft
            verify(held > 0)
            mouseMove(stage, 5, 495)
            tryVerify(() => stage.calls.includes("timeout 1"), 3000)
        }

        function test_an_update_stays_in_place_with_its_time_renewed() {
            const s = make({ usualTime: 3000 })
            s.add(note("1"))
            s.add(note("2"))
            settle(s)
            tryVerify(() => card(s, "1").timeLeft < 0.8, 3000)
            const x = card(s, "1").x, one = card(s, "1")
            s.add(note("1", { title: "New words" }))
            compare(card(s, "1"), one)
            compare(findChild(one, "cardTitle").text, "New words")
            verify(one.timeLeft > 0.9, "renewed: " + one.timeLeft)
            checkRow(s, ["1", "2"])
            fuzzyCompare(card(s, "1").x, x, 0.01)
            // One that isn't there isn't brought back.
            s.update(note("9"))
            compare(s.order, ["1", "2"])
        }

        function test_the_same_id_again_while_it_folds_away() {
            const s = make()
            s.add(note("1"))
            settle(s)
            s.remove("1")
            wait(60)
            s.add(note("1", { title: "Back" }))
            checkRow(s, ["1"])
            wait(500)
            compare(s.order, ["1"])
            compare(findChild(card(s, "1"), "cardTitle").text, "Back")
        }

        function test_the_first_grows_out_of_the_island() {
            const s = make({ home: Qt.size(290, 29) })
            s.add(note("1"))
            compare(card(s, "1").from, Qt.size(290, 29))
            settle(s)
            s.add(note("2"))
            compare(card(s, "2").from.height, 0)
            tryVerify(() => s.lowest >= card(s, "1").fullHeight)
        }

        function test_away_waits_and_comes_back() {
            const s = make({ usualTime: 500 })
            s.add(note("1"))
            settle(s)
            s.away = true
            s.add(note("2"))
            compare(s.count, 0)
            compare(s.shapes(), [])
            tryCompare(s, "visible", false)
            wait(900)
            compare(stage.calls, [])
            s.away = false
            compare(s.count, 2)
            tryCompare(s, "opacity", 1)
            checkRow(s, ["1", "2"])
            tryVerify(() => stage.calls.length === 2, 3000)
        }

        function test_shapes_cover_the_cards() {
            const s = make()
            s.add(note("1"))
            s.add(note("2"))
            settle(s)
            const shapes = s.shapes()
            compare(shapes.length, 2)
            for (const [i, id] of [[0, "1"], [1, "2"]]) {
                const c = card(s, id)
                compare(shapes[i].rect, Qt.rect(c.x, c.y, c.width, c.height))
                compare(shapes[i].radius, 22)
            }
        }

        function test_small_screens() {
            for (const [width, fits] of [[1920, 3], [1366, 3], [1280, 3], [1024, 3], [800, 2], [500, 1], [360, 1]]) {
                const s = make({ width: width })
                compare(s.limit, fits, "on " + width)
                for (const id of ["1", "2", "3"]) s.add(note(id))
                compare(s.order.length, fits)
                compare(s.waiting.length, 3 - fits)
                checkRow(s, ["1", "2", "3"].slice(0, fits))
                verify(s.cardWidth <= 400 && s.cardWidth >= Math.min(260, s.room), "width " + s.cardWidth + " on " + width)
                s.visible = false
            }
        }

        function test_buttons_and_clicks() {
            const s = make()
            s.add(note("1", { hasDefault: true, configurable: true, buttons: [{ key: "a", label: "Mark as read" }, { key: "b", label: "Archive" }] }))
            settle(s)
            const c = card(s, "1")
            mouseClick(findChild(c, "actionButton1"))
            compare(stage.calls, ["action 1 b"])
            mouseClick(c, 200, 20)
            compare(stage.calls[1], "click 1")
            mouseMove(c, 210, 22)
            tryCompare(c, "hovered", true)
            // The gear opens its menu; KDE's page is a link in it.
            mouseClick(findChild(c, "cardConfigure"))
            verify(c.rulesOpen)
            compare(stage.calls.length, 2)
            const more = findChild(findChild(s, "rulesMenu"), "rulesMore")
            tryCompare(more, "visible", true)
            // Two quick clicks would be taken as a double click.
            wait(400)
            mouseClick(more)
            compare(stage.calls[2], "configure 1")
            compare(c.rulesOpen, false)
            mouseMove(c, 210, 22)
            tryCompare(c, "hovered", true)
            mouseClick(findChild(c, "cardClose"))
            compare(stage.calls[3], "close 1")
            mouseClick(c, 200, 20, Qt.MiddleButton)
            compare(stage.calls[4], "close 1")
        }

        // Scrolling or swiping on one puts it away: up as read, down as unread. Once, however much.
        function test_swipe_puts_one_away() {
            const s = make({ usualTime: 0 })
            s.add(note("1"))
            s.add(note("2"))
            settle(s)
            stage.calls = []
            const one = card(s, "1"), two = card(s, "2")
            mouseWheel(one, one.width / 2, one.height / 2, 0, 120)
            compare(stage.calls, ["swipe 1 read"])
            mouseWheel(one, one.width / 2, one.height / 2, 0, 120)
            compare(stage.calls, ["swipe 1 read"])
            // A touchpad's small steps add up to one.
            mouseWheel(two, two.width / 2, two.height / 2, 0, -40)
            mouseWheel(two, two.width / 2, two.height / 2, 0, -40)
            compare(stage.calls, ["swipe 1 read"])
            mouseWheel(two, two.width / 2, two.height / 2, 0, -40)
            compare(stage.calls, ["swipe 1 read", "swipe 2 unread"])
        }

        function test_every_popup_has_a_gear_with_its_menu() {
            const s = make({ usualTime: 800 })
            s.appSettings = createTemporaryObject(appSettingsComp, stage)
            s.add(note("1", { configurable: false, kept: true }))
            settle(s)
            const c = card(s, "1"), gear = findChild(c, "cardConfigure"), menu = findChild(s, "rulesMenu")
            // Always there, not only while pointed at, and for what KDE can't tell apart too.
            compare(c.hovered, false)
            verify(gear.visible)
            compare(String(gear.iconColor), String(c.palette.placeholderText))
            compare(menu.visible, false)
            // Its menu: a popup under the card, by its gear, with the app's switches and the title's.
            const before = c.height
            mouseClick(gear)
            verify(c.rulesOpen)
            tryCompare(menu, "visible", true)
            compare(c.height, before)
            verify(menu.y >= c.y + c.height, menu.y + " vs " + (c.y + c.height))
            verify(Math.abs(menu.x + menu.width - gear.mapToItem(s, gear.width, 0).x) <= 1)
            compare(findChild(menu, "rulesApp").children[0].children[1].text, "Telegram Desktop")
            compare(findChild(menu, "rulesTitle").children[0].children[1].text, "Title 1")
            compare(findChild(menu, "rulesMore").visible, false)
            // It takes clicks: it's in the window's input region.
            verify(s.shapes().some(r => Math.abs(r.rect.y - (s.y + menu.y)) < 1 && Math.abs(r.rect.height - menu.height) < 1))
            // The card waits while it's open, and it stays while it's pointed at.
            mouseMove(menu, 20, 20)
            wait(1300)
            verify(menu.visible)
            verify(!stage.calls.some(x => x.startsWith("timeout")), stage.calls)
            // The switches, in the accent colour when on.
            const toggle = name => findChild(findChild(menu, name), "ruleToggle")
            compare(toggle("rulesApp-popup").checked, true)
            compare(String(toggle("rulesApp-popup").color), "#ff0000")
            // The app's history is off: so is the title's, which follows it.
            s.appSettings.values = Object.assign({}, s.appSettings.values, { history: false })
            s.appSettings.changed()
            compare(toggle("rulesApp-history").checked, false)
            compare(toggle("rulesTitle-history").checked, false)
            compare(toggle("rulesTitle-popup").checked, true)
            // A title switch of its own.
            s.noteRules = L.setNoteRule({}, s.notes["1"], "popup", false)
            compare(toggle("rulesTitle-popup").checked, false)
            compare(toggle("rulesApp-popup").checked, true)
            // Flips go out with the notification. Two quick clicks would be taken as a double click.
            mouseClick(toggle("rulesApp-dnd"))
            wait(400)
            mouseClick(toggle("rulesTitle-history"))
            wait(400)
            mouseClick(toggle("rulesTitle-badge"))
            compare(stage.calls.filter(x => !x.startsWith("timeout")), ["app 1 dnd true", "title 1 history true", "title 1 badge false"])
            // A click between the switches isn't a click on the notification.
            mouseClick(menu, menu.width / 2, 6)
            verify(!stage.calls.includes("click 1"))
            verify(menu.visible)
            // Once the pointer has left it and its card, it goes, and the card's time goes on.
            mouseMove(stage, 5, 495)
            tryCompare(menu, "visible", false, 2000)
            compare(c.rulesOpen, false)
            tryVerify(() => stage.calls.includes("timeout 1"), 3000)
        }

        function test_gear_menu_goes_with_its_notification() {
            const s = make()
            s.add(note("1"))
            settle(s)
            const menu = findChild(s, "rulesMenu")
            mouseClick(findChild(card(s, "1"), "cardConfigure"))
            tryCompare(menu, "visible", true)
            // Its gear again puts it away.
            wait(400)
            mouseClick(findChild(card(s, "1"), "cardConfigure"))
            tryCompare(menu, "visible", false)
            wait(400)
            mouseClick(findChild(card(s, "1"), "cardConfigure"))
            tryCompare(menu, "visible", true)
            s.remove("1")
            compare(menu.visible, false)
        }

        function test_click_shows_a_long_one_whole_first() {
            const s = make({ usualTime: 800 })
            const long = Array.from({ length: 160 }, (_, i) => "word" + i).join(" ")
            s.add(note("1", { body: long }))
            s.add(note("2", { body: "Short" }))
            settle(s)
            const c = card(s, "1"), body = findChild(c, "cardBody")
            mouseMove(c, 200, 20)
            tryCompare(c, "hovered", true)
            verify(body.truncated)
            const shortHeight = c.height
            // The first click shows all of it, and counts as reading it; it stays up to be read.
            mouseClick(c, 200, 20)
            compare(stage.calls, ["expanded 1"])
            verify(c.expanded)
            tryVerify(() => !body.truncated)
            tryVerify(() => c.height > shortHeight)
            mouseMove(stage, 5, 495)
            wait(1300)
            verify(!stage.calls.includes("timeout 1"), stage.calls)
            // The next one opens it.
            mouseMove(c, 200, 20)
            wait(400)
            mouseClick(c, 200, 20)
            compare(stage.calls[stage.calls.length - 1], "click 1")
            // One that all shows opens at once.
            const other = card(s, "2")
            mouseMove(other, 200, 20)
            wait(400)
            mouseClick(other, 200, 20)
            compare(stage.calls[stage.calls.length - 1], "click 2")
            compare(stage.calls.filter(x => x.startsWith("expanded")), ["expanded 1"])
        }

        function test_gear_flashes_when_it_wont_be_kept() {
            const s = make()
            s.add(note("1", { kept: false }))
            s.add(note("2", { kept: true }))
            settle(s)
            const flash = id => findChild(findChild(card(s, id), "cardConfigure"), "cardConfigureFlash")
            // A few pulses, then it stays orange.
            tryVerify(() => flash("1").opacity > 0.2, 1000)
            compare(flash("2").opacity, 0)
            tryCompare(flash("1"), "opacity", 0, 3000)
            wait(700)
            compare(flash("1").opacity, 0)
            compare(String(findChild(card(s, "1"), "cardConfigure").iconColor), "#ff9f0a")
            compare(String(findChild(card(s, "2"), "cardConfigure").iconColor) === "#ff9f0a", false)
        }

        function test_reply() {
            const s = make({ usualTime: 800 })
            s.add(note("1", { hasReply: true, replyLabel: "Answer", replyHint: "Say something", buttons: [{ key: "a", label: "Mark" }] }))
            s.add(note("2", { timeout: 60000 }))
            compare(s.wantsKeyboard, true)
            settle(s)
            const c = card(s, "1")
            mouseClick(findChild(c, "replyButton"))
            tryCompare(s, "replying", true)
            const input = findChild(c, "replyInput")
            tryCompare(input, "activeFocus", true)
            // It waits for as long as it's being answered.
            mouseMove(stage, 5, 495)
            wait(1200)
            compare(stage.calls, [])
            // Nothing to send yet.
            keyClick(Qt.Key_Return)
            compare(stage.calls, [])
            for (const k of "on my way") keyClick(k)
            keyClick(Qt.Key_Return)
            compare(stage.calls, ["reply 1 on my way"])
            tryCompare(s, "replying", false)
            // Escape gives up.
            mouseClick(findChild(c, "replyButton"))
            tryCompare(input, "activeFocus", true)
            keyClick(Qt.Key_X)
            keyClick(Qt.Key_Escape)
            tryCompare(s, "replying", false)
            compare(stage.calls.length, 1)
            s.remove("1")
            tryCompare(s, "wantsKeyboard", false)
        }

        function test_long_text_opens_up_while_pointed_at() {
            const s = make()
            s.add(note("1", { body: "Many words in a row. ".repeat(20) }))
            s.add(note("2"))
            settle(s)
            const c = card(s, "1"), body = findChild(c, "cardBody")
            compare(body.lineCount, 2)
            tryVerify(() => c.height === c.fullHeight)
            const low = c.height, x = c.x
            mouseMove(c, 200, 30)
            tryVerify(() => c.height > low + 20 && c.height === c.fullHeight, 2000)
            verify(body.lineCount > 2)
            compare(c.x, x)
            tryVerify(() => s.lowest >= c.fullHeight)
            mouseMove(stage, 5, 495)
            tryCompare(c, "height", low)
        }

        function test_links_and_formatting() {
            const s = make()
            s.add(note("1", { body: L.noteBody('<?xml version="1.0"?><html><a href="https://example.org/x">link words here</a></html>\n') }))
            settle(s)
            const body = findChild(card(s, "1"), "cardBody")
            compare(body.textFormat, Text.StyledText)
            verify(body.text.startsWith("<a href"))
            mouseClick(body, 20, body.height / 2)
            compare(stage.calls, ["link https://example.org/x"])
        }

        function test_files() {
            const s = make()
            s.add(note("1", { files: ["file:///tmp/My%20notes.txt", "file:///tmp/b.txt"] }))
            settle(s)
            const c = card(s, "1"), files = findChild(c, "cardFiles")
            compare(files.visible, true)
            compare(findChild(files, "fileName").text, "My notes.txt and 1 more")
            mouseClick(files, 60, files.height / 2)
            compare(stage.calls, ["link file:///tmp/My%20notes.txt"])
            mouseClick(findChild(files, "fileFolder"))
            compare(stage.calls[1], "link file:///tmp/")
            // A picture that can't be read falls back to its name.
            s.add(note("2", { files: ["file:///nonexistent/picture.png"] }))
            settle(s)
            const missing = findChild(card(s, "2"), "cardFiles")
            tryCompare(missing, "height", 36)
            // Others have no room set aside for files.
            s.add(note("3"))
            settle(s)
            verify(card(s, "3").fullHeight < c.fullHeight)
        }

        function test_floating_look() {
            const s = make({ pill: true })
            s.add(note("1"))
            settle(s)
            compare(s.ear, 0)
            compare(s.topRadius, 22)
            compare(card(s, "1").y, 6)
            s.add(note("2"))
            checkRow(s, ["1", "2"])
        }

        function test_in_front_of_full_screen() {
            const s = make()
            s.add(note("1", { front: false }))
            compare(s.front, false)
            s.add(note("2", { front: true }))
            compare(s.front, true)
            s.remove("2")
            compare(s.front, false)
        }

        function test_layout_rules() {
            compare(L.cardMiddle(0, 1, 400, 24), 0)
            compare([0, 1].map(i => L.cardMiddle(i, 2, 400, 24)), [-212, 212])
            compare([0, 1, 2].map(i => L.cardMiddle(i, 3, 400, 24)), [-424, 0, 424])
            compare(L.noteTime({ timeout: -1 }, 5000), 5000)
            compare(L.noteTime({ timeout: -1, files: ["a"] }, 5000), 10000)
            compare(L.noteTime({ timeout: 0, files: ["a"] }, 5000), 0)
            compare(L.noteTime({ timeout: 300 }, 5000), 300)
            compare(L.fileNameOf("file:///tmp/a%20b.txt"), "a b.txt")
            compare(L.fileNameOf("file:///tmp/100%.txt"), "100%.txt")
            compare(L.folderOf("file:///tmp/x/a.txt"), "file:///tmp/x/")
            compare(["a.PNG", "a.txt", "a.jpeg?x", ""].map(L.isPicture), [true, false, true, false])
            compare([L.iconSource("/a/b.png"), L.iconSource("mail"), L.iconSource(undefined)], ["file:///a/b.png", "mail", ""])
        }
    }
}
