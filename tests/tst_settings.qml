import QtQuick
import QtCore
import QtTest
import "../qml"
import "../qml/logic.js" as L

TestCase {
    id: tc
    name: "Settings"
    when: windowShown

    property string file: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/island-settings-test-" + Date.now() + ".conf"

    Component {
        id: prefsComp
        Prefs { location: tc.file }
    }
    Component {
        id: winComp
        // Tall enough that the whole Alerts page, where it starts, fits without scrolling.
        SettingsWindow { visible: true; height: 1400 }
    }

    function make() {
        const prefs = createTemporaryObject(prefsComp, tc)
        prefs.history.known = JSON.stringify([{ key: "org.telegram.desktop", name: "Telegram", icon: "", kind: "apps" }])
        prefs.history.off = []
        prefs.history.apps = true
        prefs.history.save = true
        prefs.host.enabled = false
        const win = createTemporaryObject(winComp, tc, { prefs: prefs })
        win.showPage("Alerts")
        waitForRendering(win.contentItem)
        return { prefs, win }
    }

    function test_app_switch_edits_off_list() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyApp-org.telegram.desktop")
        verify(box.checked)
        mouseClick(box)
        compare(L.toList(prefs.history.off), ["org.telegram.desktop"])
        verify(!box.checked)
        mouseClick(box)
        compare(L.toList(prefs.history.off), [])
    }

    function test_kind_off_disables_its_apps() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyApp-org.telegram.desktop")
        verify(box.enabled)
        mouseClick(findChild(win.contentItem, "historyKind-apps"))
        compare(prefs.history.apps, false)
        verify(!box.enabled)
        prefs.history.apps = true
        mouseClick(findChild(win.contentItem, "historySave"))
        compare(prefs.history.save, false)
        verify(!box.enabled)
        verify(!findChild(win.contentItem, "historyKind-apps").enabled)
    }

    Component {
        id: updaterComp
        QtObject {
            property bool supported: true
            property string state: ""
            property var changes: []
            property string blocked: ""
            property string version: "abc1234"
            property var calls: []
            function check() { calls = calls.concat("check") }
            property string terminal: "none"
            function update(chosen) { calls = calls.concat("update"); terminal = chosen }
        }
    }

    function test_island_update_button() {
        const { prefs, win } = make()
        const button = findChild(win.contentItem, "islandUpdate")
        const status = findChild(win.contentItem, "islandUpdateStatus")
        compare(button.enabled, false)
        const updater = createTemporaryObject(updaterComp, tc)
        win.updater = updater
        compare(button.enabled, true)
        compare(button.text, "Check for updates")
        compare(status.text, "Installed version: abc1234")
        button.clicked()
        compare(updater.calls, ["check"])
        updater.state = "checking"
        compare(button.enabled, false)
        updater.changes = ["A new thing"]
        updater.state = "available"
        compare(button.enabled, true)
        compare(button.text, "Update now")
        verify(status.text.includes("A new thing"))
        prefs.behaviour.terminal = "foot"
        button.clicked()
        compare(updater.calls, ["check", "update"])
        compare(updater.terminal, "foot")
        prefs.behaviour.terminal = ""
        // While something stops the update, the button checks again instead.
        updater.blocked = "changes"
        compare(button.text, "Check for updates")
        button.clicked()
        compare(updater.calls, ["check", "update", "check"])
        updater.supported = false
        compare(button.enabled, false)
    }

    function test_line_height_setting() {
        const { prefs, win } = make()
        win.showPage("Appearance")
        waitForRendering(win.contentItem)
        const find = name => findChild(win.contentItem, name)
        const system = find("lineHeightSystem"), slider = find("lineHeightSlider"), note = find("lineHeightNote")
        compare(prefs.idle.lineHeight, 0)
        verify(system.checked)
        verify(/^Match the system \(\d+ px\)$/.test(system.text), system.text)
        compare(slider.enabled, false)
        // Turning it off starts from the size it already has.
        const before = slider.value
        mouseClick(system)
        compare(prefs.idle.lineHeight, before)
        compare(slider.enabled, true)
        slider.moved(15)
        compare(prefs.idle.lineHeight, 15)
        compare(slider.value, 15)
        prefs.shape.height = 29
        verify(note.text.startsWith("Icons, buttons and the battery ring are 15 px, with 7 px above and below."), note.text)
        // The island got lower than the line: it shows what's really used.
        slider.moved(25)
        prefs.shape.height = 24
        compare(slider.to, 20)
        compare(slider.value, 20)
        mouseClick(system)
        compare(prefs.idle.lineHeight, 0)
        compare(slider.enabled, false)
        prefs.reset()
    }

    Component {
        id: hostServiceComp
        QtObject {
            property var calls: []
            property bool works: true
            property string terminal: "none"
            function openSwitch(toIsland, chosen) { terminal = chosen; calls = calls.concat(toIsland ? "to the island" : "to Plasma"); return works }
            function openKdeSettings() { calls = calls.concat("settings") }
        }
    }

    function test_what_stays_centred() {
        const { prefs, win } = make()
        const find = name => findChild(win.contentItem, name)
        compare(prefs.idle.centered, "island")
        compare(find("centering-island").checked, true)
        const hints = [find("centeringHint").text]
        for (const key of ["middle", "both"]) {
            const button = find("centering-" + key)
            button.toggle()
            button.toggled()
            compare(prefs.idle.centered, key)
            compare(button.checked, true)
            hints.push(find("centeringHint").text)
        }
        compare(new Set(hints).size, 3)
        prefs.idle.centered = "island"
    }

    function test_activity_pills() {
        const { prefs, win } = make()
        win.showPage("Idle island")
        const find = name => findChild(win.contentItem, name)
        const box = find("activityPillsSwitch")
        prefs.behaviour.activityPills = true
        compare(box.checked, true)
        // What's only for taking turns.
        compare(find("cycleSlider").enabled, false)
        compare(find("pillLyricsSwitch").enabled, false)
        box.toggle()
        box.toggled()
        compare(prefs.behaviour.activityPills, false)
        compare(find("cycleSlider").enabled, true)
        compare(find("pillLyricsSwitch").enabled, true)
        prefs.behaviour.activityPills = true
    }

    // Drags a row of an ArrangeList by its handle until the pointer is at y in the list.
    function dragRow(list, key, y) {
        const handle = findChild(list, list.names + "Handle-" + key)
        const from = handle.mapToItem(list, handle.width / 2, handle.height / 2)
        mousePress(list, from.x, from.y)
        for (let i = 1; i <= 6; ++i)
            mouseMove(list, from.x, from.y + (y - from.y) * i / 6)
        mouseRelease(list, from.x, y)
        // The rows are made again for the new order; the old ones go on the next turn of the event loop.
        wait(20)
    }
    function middleOf(list, name) {
        const it = findChild(list, name)
        return it.mapToItem(list, 0, it.height / 2).y
    }

    function test_glances_in_three_sections_and_overrides() {
        const { prefs, win } = make()
        win.showPage("Idle island")
        const find = name => findChild(win.contentItem, name)
        prefs.idle.mode = "glances"
        prefs.behaviour.activityPills = true
        prefs.idle.layout = ""
        const list = find("glancesArrange")
        tryCompare(list, "visible", true)
        // Left, center, then right, each in the usual order.
        const order = ["Group-left", "Row-activity", "Row-desktops", "Group-center", "Row-time", "Row-weather", "Row-updates",
                       "Group-right", "Row-music", "Row-timer", "Row-jobs", "Row-notifications", "Row-battery"].map(n => findChild(list, list.names + n))
        for (let i = 1; i < order.length; ++i)
            verify(order[i].mapToItem(null, 0, 0).y > order[i - 1].mapToItem(null, 0, 0).y, order[i].objectName)
        compare(findChild(list, list.names + "Group-center").children[0].children[0].text, "Center Glance")
        // Ticking a box turns that glance on or off.
        const box = key => findChild(list, list.names + "Box-" + key)
        compare(box("music").checked, true)
        mouseClick(box("music"))
        compare(prefs.idle.musicPill, false)
        mouseClick(box("music"))
        compare(prefs.idle.musicPill, true)
        mouseClick(box("updates"))
        compare(prefs.idle.updates, true)
        mouseClick(box("updates"))
        compare(prefs.idle.updates, false)
        // Moving the battery to the left, before the Activity, and the time to the right.
        dragRow(list, "battery", middleOf(list, list.names + "Row-activity") - 3)
        compare(L.glanceLayout(prefs.idle.layout).left, ["battery", "activity", "desktops"])
        compare(L.glanceLayout(prefs.idle.layout).right, ["music", "timer", "jobs", "notifications"])
        dragRow(list, "time", list.height - 3)
        compare(L.glanceLayout(prefs.idle.layout).center, ["weather", "updates"])
        compare(L.glanceLayout(prefs.idle.layout).right, ["music", "timer", "jobs", "notifications", "time"])
        // New notifications can go anywhere too, and be turned off.
        dragRow(list, "notifications", middleOf(list, list.names + "Row-weather") - 3)
        compare(L.glanceLayout(prefs.idle.layout).center, ["notifications", "weather", "updates"])
        mouseClick(box("notifications"))
        compare(prefs.idle.notifications, false)
        mouseClick(box("notifications"))
        compare(prefs.idle.notifications, true)
        // The pills only while they're pills; beside an animation, only the pills.
        prefs.behaviour.activityPills = false
        compare(box("music").enabled, false)
        compare(box("time").enabled, true)
        verify(find("glancesHint").text.includes("below"))
        prefs.behaviour.activityPills = true
        prefs.idle.mode = "animation"
        compare(box("time").enabled, false)
        compare(box("music").enabled, true)
        compare(find("override-events").visible, false)
        prefs.idle.mode = "glances"
        // The overrides, in the order they win.
        const keys = ["activityChange", "desktopChange", "events", "batteryLow", "deviceLow", "volumes", "batteryCharging", "batteryPlugged", "todo"]
        const boxes = keys.map(key => find("override-" + key))
        compare(boxes.map(b => b.checked), [true, false, true, false, true, true, false, false, true])
        // Volumes aren't one of the glances any more.
        compare(findChild(list, list.names + "Row-volumes"), null)
        for (let i = 1; i < boxes.length; ++i)
            verify(boxes[i].mapToItem(null, 0, 0).y > boxes[i - 1].mapToItem(null, 0, 0).y, keys[i])
        verify(boxes[0].mapToItem(null, 0, 0).y > list.mapToItem(null, 0, list.height).y)
        mouseClick(boxes[3])
        compare(prefs.idle.batteryLow, true)
        mouseClick(boxes[3])
        compare(prefs.idle.batteryLow, false)
        // Switching virtual desktop can show the same moment.
        mouseClick(boxes[1])
        compare(prefs.idle.desktopChange, true)
        mouseClick(boxes[1])
        compare(prefs.idle.desktopChange, false)
        prefs.idle.layout = ""
    }

    function test_glance_preview_lasts_while_the_window_is_open() {
        const { prefs, win } = make()
        win.showPage("Idle island")
        const box = findChild(win.contentItem, "glancePreview")
        tryCompare(box, "visible", true)
        compare(box.checked, false)
        mouseClick(box)
        compare(win.glancePreview, true)
        verify(findChild(win.contentItem, "glancesHint").text.includes("preview"))
        win.close()
        compare(win.glancePreview, false)
        win.show()
        compare(box.checked, false)
    }

    function test_width_when_empty_goes_up_to_the_panels() {
        const { prefs, win } = make()
        win.showPage("Appearance")
        const row = findChild(win.contentItem, "idleWidthSlider")
        compare([row.from, row.to], [100, 860])
        const slider = row.children.find(c => c.stepSize !== undefined)
        tryCompare(slider, "visible", true)
        // All the way right.
        mouseDrag(slider, 5, slider.height / 2, slider.width + 50, 0)
        compare(prefs.shape.idleWidth, 860)
        prefs.shape.idleWidth = 180
    }

    function test_panel_pages_and_quick_buttons() {
        const { prefs, win } = make()
        win.showPage("Panel")
        const find = name => findChild(win.contentItem, name)
        prefs.panel.pages = ""
        prefs.panel.pagesOff = ["updates"]
        prefs.quickButtons.order = ""
        prefs.quickButtons.hidden = []
        const pages = find("pagesArrange")
        tryCompare(pages, "visible", true)
        const box = (list, key) => findChild(list, list.names + "Box-" + key)
        // Every page, on unless switched off.
        compare(box(pages, "home").checked, true)
        compare(box(pages, "updates").checked, false)
        mouseClick(box(pages, "timer"))
        compare(L.toList(prefs.panel.pagesOff).sort(), ["timer", "updates"])
        mouseClick(box(pages, "timer"))
        compare(L.toList(prefs.panel.pagesOff), ["updates"])
        // From the menu to the bar, after Home.
        dragRow(pages, "notes", middleOf(pages, pages.names + "Row-music") - 3)
        compare(L.pageLayout(prefs.panel.pages).bar.slice(0, 3), ["home", "notes", "music"])
        compare(L.pageLayout(prefs.panel.pages).menu.includes("notes"), false)
        // And Home to the end of the menu.
        dragRow(pages, "home", pages.height - 3)
        compare(L.pageLayout(prefs.panel.pages).menu[L.pageLayout(prefs.panel.pages).menu.length - 1], "home")
        // Quick buttons: lock first, and one hidden.
        const buttons = find("buttonsArrange")
        dragRow(buttons, "lock", middleOf(buttons, buttons.names + "Row-battery") - 3)
        compare(L.quickOrder(prefs.quickButtons.order).slice(0, 2), ["lock", "battery"])
        mouseClick(box(buttons, "wifi"))
        compare(L.toList(prefs.quickButtons.hidden), ["wifi"])
        prefs.panel.pages = ""
        prefs.quickButtons.order = ""
        prefs.quickButtons.hidden = []
    }

    function test_notification_host() {
        const { prefs, win } = make()
        const find = name => findChild(win.contentItem, name)
        const status = find("hostStatus"), button = find("hostSwitch")
        compare(button.enabled, false)
        const service = createTemporaryObject(hostServiceComp, tc)
        win.hostService = service
        compare(button.enabled, true)
        compare(button.text, "Let the island host them…")
        verify(status.text.startsWith("Plasma hosts them"))
        const overlapping = ["show-notifications", "fullScreen-allNotifications", "urgentApps", "historyKind-apps"]
        for (const name of overlapping)
            compare(find(name).visible, true, name)
        button.clicked()
        compare(service.calls, ["to the island"])
        compare(service.terminal, prefs.behaviour.terminal)
        // It only opens the terminal: nothing changes here until that's done.
        compare(prefs.host.enabled, false)
        find("hostKdeSettings").clicked()
        compare(service.calls[1], "settings")

        prefs.host.enabled = true
        win.hostState = "active"
        compare(status.text, "The island hosts them.")
        compare(button.text, "Let Plasma host them…")
        // What KDE's settings decide now.
        for (const name of overlapping)
            compare(find(name).visible, false, name)
        // The rest is still the island's.
        for (const name of ["show-levels", "show-jobs", "fullScreen-levels", "historySave", "historyDays"])
            compare(find(name).visible, true, name)
        const calm = String(status.color)
        win.hostState = "lost"
        verify(String(status.color) !== calm)
        button.clicked()
        compare(service.calls[2], "to Plasma")
        win.showPage("General")
        waitForRendering(win.contentItem)
        compare(find("startAtLogin").checked, true)
        compare(find("startAtLogin").enabled, false)
        prefs.host.enabled = false
        compare(find("startAtLogin").checked, false)
    }

    function test_close_and_clipboard_choices() {
        const { prefs, win } = make()
        win.showPage("Panel")
        waitForRendering(win.contentItem)
        const find = name => findChild(win.contentItem, name)
        compare(prefs.behaviour.closeOnFocusLost, false)
        verify(find("closeOnLeave").checked)
        mouseClick(find("closeOnFocusLost"))
        compare(prefs.behaviour.closeOnFocusLost, true)
        verify(!find("closeOnLeave").checked)
        mouseClick(find("closeOnLeave"))
        compare(prefs.behaviour.closeOnFocusLost, false)

        win.showPage("Clipboard and links")
        waitForRendering(win.contentItem)
        compare(prefs.behaviour.plasmaClipboard, true)
        compare(find("clipboardMissing").visible, false)
        win.plasmaClipboard = { available: false }
        compare(find("clipboardMissing").visible, true)
        mouseClick(find("clipboardOwn"))
        compare(prefs.behaviour.plasmaClipboard, false)
        compare(find("clipboardMissing").visible, false)
        mouseClick(find("clipboardPlasma"))
        compare(prefs.behaviour.plasmaClipboard, true)
    }

    Component {
        id: terminalsComp
        QtObject { property var installed: [{ key: "alacritty", label: "Alacritty" }, { key: "foot", label: "foot" }] }
    }

    function test_terminal_choice() {
        const { prefs, win } = make()
        prefs.behaviour.terminal = ""
        win.showPage("General")
        waitForRendering(win.contentItem)
        const picker = findChild(win.contentItem, "terminalPicker"), note = findChild(win.contentItem, "terminalNote")
        compare(picker.displayText, "Automatic (none found)")
        verify(note.text.startsWith("No terminal was found."))
        const terminals = createTemporaryObject(terminalsComp, tc)
        win.terminals = terminals
        compare(picker.displayText, "Automatic (Alacritty)")

        // With the keyboard, as someone would.
        picker.forceActiveFocus()
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Down)
        compare(prefs.behaviour.terminal, "foot")
        compare(picker.displayText, "foot")

        // It's removed: the choice is kept and shown, and comes back with it.
        const all = terminals.installed
        terminals.installed = all.slice(0, 1)
        compare(prefs.behaviour.terminal, "foot")
        compare(picker.displayText, "foot (not found)")
        verify(note.text.includes("Alacritty is used"))
        terminals.installed = all
        compare(picker.displayText, "foot")
        // Another one instead: the missing one leaves the list.
        terminals.installed = all.slice(0, 1)
        keyClick(Qt.Key_Up)
        compare(prefs.behaviour.terminal, "alacritty")
        compare(picker.displayText, "Alacritty")
        compare(picker.count, 2)
        prefs.reset()
        compare(prefs.behaviour.terminal, "")
        compare(picker.displayText, "Automatic (Alacritty)")
    }

    function test_link_to_the_repository() {
        const { win } = make()
        win.showPage("General")
        const link = findChild(win.contentItem, "repoLink")
        compare(String(link.url), "https://github.com/iankamin/dynamic-island")
        compare(link.text, "github.com/iankamin/dynamic-island")
        tryCompare(link, "visible", true)
    }

    function test_quit_button() {
        const { prefs, win } = make()
        win.showPage("General")
        waitForRendering(win.contentItem)
        const button = findChild(win.contentItem, "quitIsland"), note = findChild(win.contentItem, "quitNote")
        let quits = 0
        win.quitRequested.connect(() => ++quits)
        compare(button.enabled, true)
        verify(note.text.includes("app menu"))
        mouseClick(button)
        compare(quits, 1)
        // As a service it would start again.
        prefs.host.enabled = true
        compare(button.enabled, false)
        verify(note.text.includes("Let Plasma host them first"))
        mouseClick(button)
        compare(quits, 1)
        prefs.host.enabled = false
    }

    // Scrolls the open page so item is in the window, as a person would before clicking it.
    function scrollTo(win, item) {
        const flick = findChild(win.contentItem, "settingsPages").children[win.page].contentItem
        flick.contentY = Math.max(0, Math.min(item.mapToItem(flick.contentItem, 0, 0).y - 40, flick.contentHeight - flick.height))
        waitForRendering(win.contentItem)
    }

    function test_hide_and_scroll_choices() {
        const { prefs, win } = make()
        win.showPage("General")
        waitForRendering(win.contentItem)
        const find = name => findChild(win.contentItem, name)
        compare(prefs.behaviour.dodgeWindows, false)
        compare(find("revealDelay").enabled, false)
        mouseClick(find("dodgeWindows"))
        compare(prefs.behaviour.dodgeWindows, true)
        compare(find("revealDelay").enabled, true)
        // 0 to 3000 ms, in steps of 100.
        const row = find("revealDelay")
        compare([row.from, row.to, row.step, row.value], [0, 3000, 100, 300])
        const slider = row.children[0]
        mouseClick(slider, slider.width - 2, slider.height / 2)
        compare(prefs.behaviour.revealDelay, 3000)
        mouseClick(slider, 2, slider.height / 2)
        compare(prefs.behaviour.revealDelay, 0)
        mouseClick(slider, slider.width * 0.43, slider.height / 2)
        compare(prefs.behaviour.revealDelay % 100, 0)
        verify(prefs.behaviour.revealDelay > 0 && prefs.behaviour.revealDelay < 3000)
        prefs.behaviour.revealDelay = 300
        // The ultra-compact layout is part of hiding behind windows.
        compare(find("miniWhenHidden").enabled, true)
        // How near the pointer comes before it goes up, and how far before it comes back.
        compare(find("miniApproach").enabled, false)
        compare(find("miniRetreat").enabled, false)
        prefs.behaviour.miniWhenHidden = true
        compare(find("miniApproach").enabled, true)
        const approach = find("miniApproach"), retreat = find("miniRetreat")
        // The same range for both; the values can differ.
        compare([approach.from, approach.to, approach.step, approach.value], [0, 300, 5, 20])
        compare([retreat.from, retreat.to, retreat.step, retreat.value], [0, 300, 5, 60])
        const near = approach.children[0]
        mouseClick(near, near.width - 2, near.height / 2)
        compare(prefs.behaviour.miniApproach, 300)
        const far = retreat.children[0]
        mouseClick(far, far.width - 2, far.height / 2)
        compare(prefs.behaviour.miniRetreat, 300)
        // Return Proximity is never less than Approach Proximity: dragged below, it stops there,
        // and it goes up when Approach Proximity passes it.
        mouseClick(far, 2, far.height / 2)
        compare(prefs.behaviour.miniRetreat, 300)
        compare(far.value, 300)
        mouseClick(near, 2, near.height / 2)
        compare(prefs.behaviour.miniApproach, 0)
        compare(prefs.behaviour.miniRetreat, 300)
        mouseClick(far, 2, far.height / 2)
        compare(prefs.behaviour.miniRetreat, 0)
        mouseClick(near, near.width / 2, near.height / 2)
        verify(prefs.behaviour.miniApproach > 0)
        compare(prefs.behaviour.miniRetreat, prefs.behaviour.miniApproach)
        compare(retreat.value, prefs.behaviour.miniApproach)
        // The link button: on, Return Proximity takes Approach Proximity's value, and either
        // slider moves both; off, they're apart again.
        prefs.behaviour.miniApproach = 20
        prefs.behaviour.miniRetreat = 60
        const link = find("miniLinked")
        compare(link.checked, false)
        mouseClick(link)
        compare(prefs.behaviour.miniLinked, true)
        compare(link.checked, true)
        compare(prefs.behaviour.miniRetreat, 20)
        mouseClick(near, near.width - 2, near.height / 2)
        compare([prefs.behaviour.miniApproach, prefs.behaviour.miniRetreat], [300, 300])
        mouseClick(far, 2, far.height / 2)
        compare([prefs.behaviour.miniApproach, prefs.behaviour.miniRetreat], [0, 0])
        mouseClick(link)
        compare(prefs.behaviour.miniLinked, false)
        mouseClick(far, far.width - 2, far.height / 2)
        compare([prefs.behaviour.miniApproach, prefs.behaviour.miniRetreat], [0, 300])
        prefs.behaviour.miniApproach = 20
        prefs.behaviour.miniRetreat = 60
        prefs.behaviour.miniWhenHidden = false
        mouseClick(find("miniWhenHidden"))
        compare(prefs.behaviour.miniWhenHidden, true)
        // What it shows: the time, or an animation.
        compare(find("miniShows").enabled, true)
        compare(find("miniShows").currentValue, "time")
        find("miniShows").currentIndex = 4
        find("miniShows").activated(4)
        compare(prefs.behaviour.miniShows, "builtin:cat")
        prefs.behaviour.miniShows = "time"
        mouseClick(find("miniWhenHidden"))
        compare(prefs.behaviour.miniWhenHidden, false)
        compare(find("miniShows").enabled, false)
        mouseClick(find("dodgeWindows"))
        compare(prefs.behaviour.dodgeWindows, false)
        compare(find("miniWhenHidden").enabled, false)
        // The edge over full-screen apps has the same wait.
        compare(prefs.behaviour.fullScreenEdge, false)
        mouseClick(find("fullScreenEdge"))
        compare(prefs.behaviour.fullScreenEdge, true)
        compare(find("revealDelay").enabled, true)
        mouseClick(find("fullScreenEdge"))
        compare(prefs.behaviour.fullScreenEdge, false)
        compare(find("revealDelay").enabled, false)

        win.showPage("Idle island")
        waitForRendering(win.contentItem)
        scrollTo(win, find("idleScroll"))
        compare(prefs.behaviour.idleScroll, true)
        mouseClick(find("idleScroll"))
        compare(prefs.behaviour.idleScroll, false)
        mouseClick(find("idleScroll"))
        compare(prefs.behaviour.idleScroll, true)
        // Troubleshooting: off until chosen.
        win.showPage("General")
        waitForRendering(win.contentItem)
        scrollTo(win, find("debugLog"))
        compare(prefs.behaviour.debugLog, false)
        mouseClick(find("debugLog"))
        compare(prefs.behaviour.debugLog, true)
        mouseClick(find("debugLog"))
        compare(prefs.behaviour.debugLog, false)
        win.showPage("Idle island")
        waitForRendering(win.contentItem)
        // Scrolling an override away: off until chosen.
        scrollTo(win, find("hideOverride"))
        compare(prefs.behaviour.hideOverride, false)
        mouseClick(find("hideOverride"))
        compare(prefs.behaviour.hideOverride, true)
        mouseClick(find("hideOverride"))
        compare(prefs.behaviour.hideOverride, false)
    }

    function test_urgent_app_switch() {
        const { prefs, win } = make()
        prefs.fullScreen.urgent = []
        prefs.fullScreen.allNotifications = false
        const box = findChild(win.contentItem, "urgentApp-org.telegram.desktop")
        verify(!box.checked)
        mouseClick(box)
        compare(L.toList(prefs.fullScreen.urgent), ["org.telegram.desktop"])
        prefs.fullScreen.allNotifications = true
        verify(!box.enabled)
    }

    function test_lyric_source_switch() {
        const { prefs, win } = make()
        prefs.behaviour.lyricSourcesOff = []
        win.showPage("Music")
        waitForRendering(win.contentItem)
        const box = findChild(win.contentItem, "lyricSource_qq")
        verify(box.checked)
        mouseClick(box)
        compare(L.toList(prefs.behaviour.lyricSourcesOff), ["qq"])
        prefs.behaviour.lyrics = false
        verify(!box.enabled)
        prefs.behaviour.lyrics = true
        prefs.behaviour.lyricSourcesOff = []
    }

    function test_keep_for_days() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyDays")
        compare(box.currentValue, 7)
        prefs.history.days = 30
        compare(box.currentText, "30 days")
    }

    function test_search_finds_and_reveals_a_setting() {
        const { win } = make()
        const field = findChild(win.contentItem, "settingsSearch")
        mouseClick(field)
        keyClick(Qt.Key_L); keyClick(Qt.Key_O); keyClick(Qt.Key_G); keyClick(Qt.Key_I); keyClick(Qt.Key_N)
        compare(win.query, "login")
        const hit = win.results.find(r => r.label === "Start at login")
        verify(hit !== undefined)
        compare(hit.pageTitle, "General")
        const row = findChild(win.contentItem, "searchResult" + win.results.indexOf(hit))
        verify(row)
        // Until the next frame it has no size, and a click would miss it.
        waitForRendering(win.contentItem)
        mouseClick(row)
        compare(win.pages[win.page].label, "General")
        compare(win.query, "")
    }

    function test_search_matches_words_in_any_order_and_page_names() {
        const { win } = make()
        win.query = "brightness volume"
        verify(win.results.some(r => r.pageTitle === "Alerts" && r.label.indexOf("Volume and brightness") === 0))
        // A page's name counts as part of each of its settings.
        win.query = "weather fahrenheit"
        verify(win.results.length > 0)
        verify(win.results.every(r => r.pageTitle === "Weather"))
    }

    function test_search_nothing_matches() {
        const { win } = make()
        win.query = "zzqx"
        compare(win.results.length, 0)
        verify(findChild(win.contentItem, "searchEmpty").visible)
        // One letter isn't a search yet.
        win.query = "a"
        compare(win.results.length, 0)
        verify(!findChild(win.contentItem, "searchEmpty").visible)
    }

    function test_search_enter_opens_first_result() {
        const { win } = make()
        const field = findChild(win.contentItem, "settingsSearch")
        mouseClick(field)
        win.query = "tour"
        verify(win.results.length > 0)
        const first = win.results[0]
        keyClick(Qt.Key_Return)
        compare(win.page, first.page)
    }

    function test_cover_tint_switch() {
        const { prefs, win } = make()
        win.showPage("Music")
        const box = findChild(win.contentItem, "coverTint")
        verify(box.checked)
        mouseClick(box)
        compare(prefs.style.coverTint, false)
    }

    function test_theme_settings() {
        const { prefs, win } = make()
        win.showPage("Appearance")
        const picker = findChild(win.contentItem, "themePicker")
        compare(picker.currentValue, "dark")
        prefs.style.theme = "light"
        compare(picker.currentValue, "light")
        // The tests share one settings file; start from the defaults.
        prefs.style.translucent = false
        prefs.style.opacity = -1
        const box = findChild(win.contentItem, "translucent")
        verify(!box.checked)
        // Blur only matters once the island lets something show through.
        verify(!box.enabled)
        prefs.style.opacity = 70
        verify(box.enabled)
        mouseClick(box)
        compare(prefs.style.translucent, true)
    }

    function test_island_colour_and_opacity() {
        const { prefs, win } = make()
        win.showPage("Appearance")
        prefs.style.color = ""
        verify(findChild(win.contentItem, "islandColor0").current)
        mouseClick(findChild(win.contentItem, "islandColor3"))
        compare(prefs.style.color, "#0b1f33")
        verify(findChild(win.contentItem, "islandColor3").current)
        mouseClick(findChild(win.contentItem, "islandColor0"))
        compare(prefs.style.color, "")
        // Opacity: unset shows 100%, or the old see-through 78%.
        prefs.style.opacity = -1
        prefs.style.translucent = false
        compare(findChild(win.contentItem, "islandOpacity").value, 100)
        prefs.style.translucent = true
        compare(findChild(win.contentItem, "islandOpacity").value, 78)
        // Without KWin's blur settings passed in, the strength row stays hidden.
        compare(findChild(win.contentItem, "blurStrength").visible, false)
    }

    function test_the_list_names_each_page_in_order() {
        const { win } = make()
        const stack = findChild(win.contentItem, "settingsPages")
        compare(stack.children.length, win.pages.length)
        for (let i = 0; i < win.pages.length; ++i)
            compare(stack.children[i].title, win.pages[i].label)
        win.showPage("Music")
        compare(stack.currentIndex, 3)
    }

    // The visible items under item that reach past right (in page coordinates).
    function overflowing(item, page, right, out) {
        if (!item.visible || item.width <= 0)
            return out
        const x = item.mapToItem(page, 0, 0).x
        if (x + item.width > right + 1)
            out.push((item.objectName || item.text || String(item)) + " to " + Math.round(x + item.width))
        else
            for (let c = 0; c < item.children.length; ++c)
                overflowing(item.children[c], page, right, out)
        return out
    }

    function test_every_page_fits_the_narrowest_window_and_lines_up_on_the_left() {
        const { win } = make()
        const stack = findChild(win.contentItem, "settingsPages")
        const leftOf = name => findChild(win.contentItem, name).mapToItem(null, 0, 0).x
        win.showPage("Appearance")
        waitForRendering(win.contentItem)
        const wide = [leftOf("themePicker"), leftOf("translucent")]
        // Settings in different sections start at the same place.
        compare(wide[0], wide[1])
        win.width = win.minimumWidth
        for (const p of win.pages) {
            win.showPage(p.label)
            waitForRendering(win.contentItem)
            const page = stack.children[win.page]
            const column = page.contentItem.contentItem.children[0]
            compare(overflowing(column, page, page.availableWidth, []), [], p.label)
        }
        // Narrower, nothing moves over.
        win.showPage("Appearance")
        waitForRendering(win.contentItem)
        compare([leftOf("themePicker"), leftOf("translucent")], wide)
    }

    function test_search_says_which_section() {
        const { win } = make()
        win.query = "opacity"
        const hit = win.results.find(r => r.label === "Opacity")
        verify(hit !== undefined)
        compare(hit.where, "Appearance › Transparency")
        // The section's name counts too.
        win.query = "hiding window"
        verify(win.results.some(r => r.label === "Hide the island when a window is behind it"))
    }

    function test_note_rules_page() {
        const { prefs, win } = make()
        prefs.host.noteRules = ""
        win.showPage("Notification rules")
        waitForRendering(win.contentItem)
        const find = name => findChild(win.contentItem, name)
        compare(find("noteRulesNone").visible, true)
        compare(find("noteRulesNotHosted").visible, true)
        prefs.host.noteRules = JSON.stringify(L.setNoteRule({}, { desktopEntry: "discord", app: "Discord", appIcon: "discord", title: "Rizky" }, "popup", false))
        waitForRendering(win.contentItem)
        compare(find("noteRulesNone").visible, false)
        verify(find("noteRuleApp-discord"))
        const popup = find("noteRule-Rizky-popup"), history = find("noteRule-Rizky-history")
        compare(popup.checked, false)
        compare(history.checked, true)
        const toggled = [], removed = []
        win.noteRuleToggled.connect((n, option, on) => toggled.push([n.desktopEntry, n.app, n.title, option, on].join(" ")))
        win.noteRuleRemoved.connect((key, title) => removed.push(key + " " + title))
        mouseClick(history)
        compare(toggled, ["discord Discord Rizky history false"])
        // Every switch back on, it's still listed: only its X takes it away.
        prefs.host.noteRules = JSON.stringify(L.setNoteRule(L.parseNoteRules(prefs.host.noteRules), { desktopEntry: "discord", app: "Discord", title: "Rizky" }, "popup", true))
        waitForRendering(win.contentItem)
        verify(find("noteRule-Rizky-popup") !== null)
        compare(find("noteRule-Rizky-popup").checked, true)
        verify(find("noteRuleApp-discord") !== null)
        mouseClick(find("noteRuleRemove"))
        compare(removed, ["discord Rizky"])
        // A table by app: the app above its titles, each with the rules' switches on one line.
        const head = find("noteRulesHead"), app = find("noteRuleApp-discord")
        const y = item => item.mapToItem(null, 0, item.height / 2).y
        // Made again with each change.
        const historyNow = find("noteRule-Rizky-history"), popupNow = find("noteRule-Rizky-popup")
        verify(y(app) < y(historyNow) - 5, y(app) + " vs " + y(historyNow))
        verify(Math.abs(y(popupNow) - y(historyNow)) <= 2)
        verify(head.visible)
        verify(y(head) < y(app))
        // A second title from the same app goes under the same app; and it all fits the narrowest window.
        prefs.host.noteRules = JSON.stringify(L.setNoteRule(L.parseNoteRules(prefs.host.noteRules),
                                                            { desktopEntry: "discord", app: "Discord", title: "A very long title that goes on and on" }, "dnd", false))
        waitForRendering(win.contentItem)
        compare(findChild(win.contentItem, "noteRuleApp-discord") !== null, true)
        const titles = ["A very long title that goes on and on", "Rizky"].map(t => find("noteRule-" + t + "-dnd"))
        verify(titles.every(t => t !== null))
        verify(y(titles[1]) > y(titles[0]))
        win.width = win.minimumWidth
        waitForRendering(win.contentItem)
        const page = findChild(win.contentItem, "settingsPages").children[win.page]
        compare(overflowing(page.contentItem.contentItem.children[0], page, page.availableWidth, []), [])
        prefs.host.noteRules = ""
    }

    function test_holiday_settings() {
        const { prefs, win } = make()
        win.showPage("Calendar")
        const picker = findChild(win.contentItem, "holidayCountry")
        prefs.calendar.holidays = "auto"
        compare(picker.currentValue, "auto")
        prefs.calendar.holidays = "indian"
        compare(picker.currentText, "India")
        prefs.calendar.holidays = ""
        compare(picker.currentText, "None")
        compare(findChild(win.contentItem, "observances").enabled, false)
        prefs.calendar.holidays = "usa"
        compare(findChild(win.contentItem, "observances").enabled, true)
        prefs.calendar.holidays = "auto"
    }
}
