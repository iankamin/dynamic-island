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
        // Tall enough that the whole Alerts page fits without scrolling.
        SettingsWindow { page: 2; visible: true; height: 1400 }
    }

    function make() {
        const prefs = createTemporaryObject(prefsComp, tc)
        prefs.history.known = JSON.stringify([{ key: "org.telegram.desktop", name: "Telegram", icon: "", kind: "apps" }])
        prefs.history.off = []
        prefs.history.apps = true
        prefs.history.save = true
        prefs.host.enabled = false
        const win = createTemporaryObject(winComp, tc, { prefs: prefs })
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
        win.page = 3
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
        win.page = 2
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
        win.page = 8
        waitForRendering(win.contentItem)
        compare(find("startAtLogin").checked, true)
        compare(find("startAtLogin").enabled, false)
        prefs.host.enabled = false
        compare(find("startAtLogin").checked, false)
    }

    function test_close_and_clipboard_choices() {
        const { prefs, win } = make()
        win.page = 1
        waitForRendering(win.contentItem)
        const find = name => findChild(win.contentItem, name)
        compare(prefs.behaviour.closeOnFocusLost, false)
        verify(find("closeOnLeave").checked)
        mouseClick(find("closeOnFocusLost"))
        compare(prefs.behaviour.closeOnFocusLost, true)
        verify(!find("closeOnLeave").checked)
        mouseClick(find("closeOnLeave"))
        compare(prefs.behaviour.closeOnFocusLost, false)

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
        win.page = 1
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

    function test_quit_button() {
        const { prefs, win } = make()
        win.page = 8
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

    function test_hide_and_scroll_choices() {
        const { prefs, win } = make()
        win.page = 1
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
        mouseClick(find("dodgeWindows"))
        compare(prefs.behaviour.dodgeWindows, false)

        compare(prefs.behaviour.idleScroll, true)
        mouseClick(find("idleScroll"))
        compare(prefs.behaviour.idleScroll, false)
        mouseClick(find("idleScroll"))
        compare(prefs.behaviour.idleScroll, true)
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
        win.page = 1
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
        compare(win.page, 8)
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
        win.page = 0
        const box = findChild(win.contentItem, "coverTint")
        verify(box.checked)
        mouseClick(box)
        compare(prefs.style.coverTint, false)
    }

    function test_theme_settings() {
        const { prefs, win } = make()
        win.page = 0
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
        win.page = 0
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

    function test_holiday_settings() {
        const { prefs, win } = make()
        win.page = 4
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
