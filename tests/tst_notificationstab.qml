import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 860
    height: 360

    property var calls: []
    readonly property real now: new Date(2026, 9, 25, 15, 42).getTime()

    Component {
        id: comp
        NotificationsTab {
            width: 820
            height: 300
            now: () => stage.now
            onOpenRequested: (id, entry) => stage.calls.push("open " + id + " " + entry)
            onRemoveRequested: id => stage.calls.push("remove " + id)
            onRemoveGroupRequested: key => stage.calls.push("remove group " + key)
            onClearRequested: stage.calls.push("clear")
        }
    }

    TestCase {
        name: "NotificationsTab"
        when: windowShown

        function fixture(seen) {
            const row = (id, key, app, title, ago) => ({ id: id, key: key, app: app, desktopEntry: key, icon: "", title: title, body: "hi there", time: stage.now - ago, seen: seen })
            return [
                { key: "org.telegram.desktop", app: "Telegram", icon: "", rows: [row("t2", "org.telegram.desktop", "Telegram", "Rina", 3 * 60000), row("t1", "org.telegram.desktop", "Telegram", "Budi", 9 * 60000)] },
                { key: "discord", app: "Discord", icon: "", rows: [row("d1", "discord", "Discord", "Rizky", 5 * 60000)] }
            ]
        }

        function make(groups) {
            stage.calls = []
            return createTemporaryObject(comp, stage, { groups: groups !== undefined ? groups : fixture(false), lastSeen: 0 })
        }

        function rows(t) { return all(t, "notifRow") }

        function all(t, name) {
            const out = []
            const walk = item => {
                for (const c of item.children) {
                    if (c.objectName === name)
                        out.push(c)
                    walk(c)
                }
            }
            walk(t)
            return out
        }

        function test_header() {
            compare(findChild(make(), "notifHeader").text, "3 new")
            compare(findChild(make(fixture(true)), "notifHeader").text, "all seen")
        }

        function test_rows() {
            const t = make()
            const r = rows(t)
            compare(r.length, 3)
            compare(findChild(r[0], "notifTime").text, "3 min")
            compare(findChild(r[0], "notifDot").visible, true)
            compare(findChild(rows(make(fixture(true)))[0], "notifDot").visible, false)
        }

        function test_click_opens() {
            const t = make()
            mouseClick(rows(t)[0])
            compare(stage.calls, ["open t2 org.telegram.desktop"])
        }

        function test_remove() {
            const t = make()
            const r = rows(t)[0]
            mouseMove(r)
            const x = findChild(r, "notifRemove")
            tryCompare(x, "visible", true)
            mouseClick(x)
            compare(stage.calls, ["remove t2"])
        }

        function test_remove_group() {
            const t = make()
            // One per card, shown without pointing at it. The left column comes first.
            const buttons = all(t, "notifRemoveGroup")
            compare(buttons.length, 2)
            compare(buttons.every(b => b.visible), true)
            mouseClick(buttons[0])
            mouseClick(buttons[1])
            compare(stage.calls, ["remove group org.telegram.desktop", "remove group discord"])
        }

        Component {
            id: settingsComp
            QtObject {
                property var values: ({})
                property var calls: []
                signal changed()
                function load(entry, service) { calls = calls.concat("load " + entry + "|" + service); return values }
                function put(what, change) { calls = calls.concat(what); change(); values = Object.assign({}, values); changed() }
                function set(entry, service, option, on) { put("set " + entry + "|" + service + " " + option + " " + on, () => values[option] = on) }
                function setAction(service, event, action, on) {
                    put("action " + service + " " + event + " " + action + " " + on,
                        () => values.events = values.events.map(e => e.id === event ? Object.assign({}, e, { [action.toLowerCase()]: on }) : e))
                }
                function setSound(service, event, sound) {
                    put("sound " + service + " " + event + " " + sound,
                        () => values.events = values.events.map(e => e.id === event ? Object.assign({}, e, { soundName: sound || "bell", soundChanged: sound !== "" }) : e))
                }
                function sounds() { return ["bell", "message"] }
                function play(sound) { calls = calls.concat("play " + sound) }
                function taken() { const c = calls.filter(c => !c.startsWith("load")); calls = []; return c }
            }
        }
        function fakeSettings(extra) {
            return createTemporaryObject(settingsComp, stage, { values: Object.assign({ known: true, other: false, name: "Telegram Desktop", popups: true, dnd: false, history: true,
                badges: true, hasBadges: true, service: "telegram", events: [
                    { id: "msg", name: "New message", popup: true, sound: false, soundName: "bell", soundChanged: false },
                    { id: "call", name: "Incoming call", popup: true, sound: true, soundName: "file:///tmp/my%20ring.ogg", soundChanged: true }] }, extra || {}) })
        }

        function test_settings_menu_needs_the_host() {
            const t = make()
            compare(all(t, "notifGroupMenu").some(b => b.visible), false)
            t.settings = fakeSettings()
            const dots = all(t, "notifGroupMenu"), x = all(t, "notifRemoveGroup")
            compare(dots.length, 2)
            for (let i = 0; i < dots.length; ++i) {
                compare(dots[i].visible, true)
                // Right beside the X, and not on it.
                const gap = x[i].mapToItem(t, 0, 0).x - dots[i].mapToItem(t, dots[i].width, 0).x
                verify(gap >= 0 && gap < 6, gap)
            }
            mouseClick(dots[0])
            const menu = findChild(t, "notifSettingsMenu")
            compare(menu.opened, true)
            // Nothing else was clicked, and it goes when Plasma is the host again.
            compare(stage.calls, [])
            t.settings = null
            compare(menu.opened, false)
        }

        function test_app_settings() {
            const t = make()
            const s = fakeSettings()
            t.settings = s
            mouseClick(all(t, "notifGroupMenu")[0])
            const box = findChild(t, "noteMenu")
            tryCompare(box, "visible", true)
            compare(s.calls, ["load org.telegram.desktop|"])
            compare(findChild(box, "noteMenuTitle").text, "Telegram Desktop")
            compare(findChild(box, "noteMenuHint").visible, false)
            waitForRendering(t)
            verify(box.x >= 0 && box.y >= 0 && box.x + box.width <= t.width && box.y + box.height <= t.height)
            mouseClick(findChild(box, "noteDnd"))
            mouseClick(findChild(box, "noteHistory"))
            mouseClick(findChild(box, "noteBadges"))
            mouseClick(findChild(box, "notePopups"))
            compare(s.taken(), ["set org.telegram.desktop| dnd true", "set org.telegram.desktop| history false",
                                "set org.telegram.desktop| badges false", "set org.telegram.desktop| popups false"])
            compare(findChild(box, "notePopups").checked, false)
            compare(findChild(box, "noteHistory").checked, false)
            // Without popups there are none during do not disturb either.
            compare(findChild(box, "noteDnd").enabled, false)
            mouseClick(findChild(box, "noteDnd"))
            compare(s.taken(), [])
            // A new notification makes new cards; the menu stays, until its own group is gone.
            t.groups = fixture(true)
            compare(findChild(t, "notifSettingsMenu").opened, true)
            t.groups = fixture(true).slice(1)
            compare(findChild(t, "notifSettingsMenu").opened, false)
            // A click outside only closes it.
            mouseClick(all(t, "notifGroupMenu")[0])
            compare(findChild(t, "notifSettingsMenu").opened, true)
            mouseClick(t, box.x > 20 ? 5 : t.width - 5, t.height - 5)
            compare(findChild(t, "notifSettingsMenu").opened, false)
            compare(stage.calls, [])
        }

        function test_event_settings() {
            const t = make()
            const s = fakeSettings()
            t.settings = s
            const asked = []
            t.soundFileRequested.connect((service, event) => asked.push(service + " " + event))
            mouseClick(all(t, "notifGroupMenu")[0])
            const box = findChild(t, "noteMenu"), flick = findChild(box, "noteMenuFlick")
            const click = (event, name) => {
                const item = findChild(event, name)
                tryVerify(() => item.visible && item.height > 0)
                waitForRendering(t)
                const y = item.mapToItem(flick.contentItem, 0, 0).y
                flick.contentY = Math.max(0, Math.min(y - 40, flick.contentHeight - flick.height))
                waitForRendering(t)
                mouseClick(item)
            }
            s.taken()
            const first = findChild(box, "noteEvent0"), second = findChild(box, "noteEvent1")
            compare(findChild(first, "noteEventName").text, "New message")
            compare(findChild(first, "noteEventPopup").visible, false)
            click(first, "noteEventHead0")
            click(first, "noteEventPopup")
            click(first, "noteEventSound")
            compare(s.taken(), ["action telegram msg Popup false", "action telegram msg Sound true"])
            // Nothing is under the scroll bar.
            const bar = findChild(flick, "noteMenuBar"), edge = bar.mapToItem(t, 0, 0).x
            for (const name of ["noteEventPopup", "noteEventSound", "noteEventReset"]) {
                const item = findChild(first, name)
                verify(item.mapToItem(t, item.width, 0).x <= edge, name)
            }
            // The same rows, so that clicks and what's open aren't lost with each change.
            compare(findChild(box, "noteEvent0"), first)
            compare(findChild(first, "noteEventSound").checked, true)
            compare(findChild(first, "noteEventReset").enabled, false)
            click(first, "noteEventChoose")
            compare(findChild(first, "noteEventSounds").count, 3)
            click(first, "noteSound2")
            compare(s.taken(), ["sound telegram msg message"])
            compare(findChild(first, "noteEventSoundName").text, "message")
            compare(findChild(first, "noteEventSounds").count, 0)
            click(first, "noteEventPlay")
            click(first, "noteEventReset")
            compare(s.taken(), ["play message", "sound telegram msg "])

            // One at a time.
            click(second, "noteEventHead1")
            compare(findChild(first, "noteEventPopup").visible, false)
            compare(findChild(second, "noteEventSoundName").text, "my ring")
            click(second, "noteEventChoose")
            click(second, "noteSound0")
            compare(asked, ["telegram call"])
            // Turned off, its sound can be heard but not changed.
            click(second, "noteEventSound")
            compare(findChild(second, "noteEventChoose").enabled, false)
            compare(findChild(second, "noteEventPlay").enabled, true)
            compare(findChild(second, "noteEventReset").enabled, false)
        }

        // The same gear as on its popup, with the same menu, for every saved notification.
        function test_each_notification_has_its_gear_menu() {
            const row = (id, more) => Object.assign({ id: id, key: "org.kde.powerdevil", app: "Power", desktopEntry: "org.kde.powerdevil", icon: "", title: id, body: "text", time: stage.now, seen: true }, more)
            const saved = [row("a", { service: "powerdevil", event: "lowbattery", configurable: true, hostId: "4", session: "s" }),
                           row("b", { service: "", event: "", configurable: false }), row("c", {}), row("d", { desktopEntry: "" })]
            const t = make([{ key: "org.kde.powerdevil", app: "Power", icon: "", rows: saved }])
            // Room for its menu.
            t.height = stage.height
            const asked = [], toggled = []
            t.configureRequested.connect(r => asked.push(r))
            t.appRuleToggled.connect((r, option, on) => toggled.push("app " + r.id + " " + option + " " + on))
            t.titleRuleToggled.connect((r, option, on) => toggled.push("title " + r.id + " " + option + " " + on))
            const button = at => {
                const r = rows(t)[at]
                mouseMove(r, r.width / 2, 10)
                tryCompare(findChild(r, "notifRemove"), "visible", true)
                return findChild(r, "notifConfigure")
            }
            // Not while Plasma is the host: the island doesn't follow the rules then.
            compare(button(0).visible, false)
            t.settings = fakeSettings()
            const gear = button(0), x = findChild(rows(t)[0], "notifRemove")
            tryCompare(gear, "visible", true)
            compare(gear.iconName, "configure")
            compare([gear.width, gear.height], [20, 20])
            waitForRendering(t)
            const gap = x.mapToItem(t, 0, 0).x - gear.mapToItem(t, gear.width, 0).x
            verify(gap >= 0 && gap < 6, gap)
            compare(x.mapToItem(t, 0, 0).y, gear.mapToItem(t, 0, 0).y)
            // Its menu, a popup by it: not a click on the notification, and not the app's menu.
            const before = rows(t)[0].height
            mouseClick(gear)
            const menu = findChild(t, "rulesMenu")
            tryCompare(menu, "visible", true)
            compare(rows(t)[0].height, before)
            verify(menu.y + menu.height <= t.height)
            compare(stage.calls, [])
            compare(findChild(t, "notifSettingsMenu").opened, false)
            const toggle = name => findChild(findChild(menu, name), "ruleToggle")
            // Two quick clicks would be taken as a double click.
            wait(400)
            mouseClick(toggle("rulesTitle-popup"))
            wait(400)
            mouseClick(toggle("rulesApp-history"))
            compare(toggled, ["title a popup false", "app a history false"])
            // KDE's page, for what it has settings for.
            wait(400)
            mouseClick(findChild(menu, "rulesMore"))
            compare(asked.length, 1)
            compare([asked[0].desktopEntry, asked[0].service, asked[0].event, asked[0].hostId, asked[0].session], ["org.kde.powerdevil", "powerdevil", "lowbattery", "4", "s"])
            compare(menu.visible, false)
            // Every saved one has a gear, even what KDE can't tell apart.
            for (const at of [1, 2, 3])
                tryCompare(button(at), "visible", true)
            wait(400)
            mouseClick(button(1))
            tryCompare(menu, "visible", true)
            compare(findChild(menu, "rulesMore").visible, false)
            // Away with the pointer, the open one keeps its gear; a press elsewhere puts it away.
            mouseMove(t, 2, 2)
            tryCompare(findChild(rows(t)[2], "notifConfigure"), "visible", false)
            compare(findChild(rows(t)[1], "notifConfigure").visible, true)
            wait(400)
            mouseClick(t, 2, 2)
            compare(menu.visible, false)
            compare(stage.calls, [])
            // The app's own menu is still there.
            compare(all(t, "notifGroupMenu").length, 1)
        }

        function test_click_shows_a_long_one_whole_first() {
            const long = Array.from({ length: 40 }, (_, i) => "word" + i).join(" ")
            const row = (id, body) => ({ id: id, key: "discord", app: "Discord", desktopEntry: "discord", icon: "", title: id, body: body, time: stage.now, seen: false })
            const t = make([{ key: "discord", app: "Discord", icon: "", rows: [row("long", long), row("short", "hi")] }])
            const expanded = []
            t.rowExpanded.connect(id => expanded.push(id))
            const r = rows(t)[0], body = findChild(r, "notifBody")
            verify(body.truncated)
            const before = r.height
            // The first click shows all of it, and counts as reading it; the next one opens it.
            mouseClick(r, 40, 10)
            compare(expanded, ["long"])
            compare(stage.calls, [])
            tryVerify(() => !body.truncated)
            tryVerify(() => r.height > before + 20)
            wait(400)
            mouseClick(r, 40, 10)
            compare(stage.calls, ["open long discord"])
            // Its arrow puts it back to one line, and out again, without opening it.
            mouseMove(r, r.width / 2, 10)
            const arrow = findChild(r, "notifExpand")
            tryCompare(arrow, "visible", true)
            compare(arrow.iconName, "go-up")
            mouseClick(arrow)
            tryVerify(() => body.truncated)
            compare(arrow.iconName, "go-down")
            wait(400)
            mouseClick(arrow)
            tryVerify(() => !body.truncated)
            compare(stage.calls, ["open long discord"])
            compare(expanded, ["long", "long"])
            // One that all shows has no arrow, and opens at once.
            const shortRow = rows(t)[1]
            mouseMove(shortRow, shortRow.width / 2, 10)
            tryCompare(findChild(shortRow, "notifRemove"), "visible", true)
            compare(findChild(shortRow, "notifExpand").visible, false)
            wait(400)
            mouseClick(shortRow, 40, 10)
            compare(stage.calls[stage.calls.length - 1], "open short discord")
        }

        // Beside the list, so it doesn't cover the notifications.
        function test_scroll_bar_is_beside_the_list() {
            const t = make()
            const scroll = findChild(t, "notifScroll"), bar = findChild(t, "notifScrollBar")
            // In the middle of the room to its right.
            compare(bar.x, scroll.x + scroll.width + Math.floor((t.gutter - bar.width) / 2))
            compare(bar.y, scroll.y)
            compare(bar.height, scroll.height)
        }

        // As on its popup: line breaks, colons, bold and links; plain ones stay plain.
        function test_saved_text_keeps_its_formatting() {
            const row = (id, body, rich) => ({ id: id, key: "shell", app: "Shell", desktopEntry: "", icon: "", title: id, body: body, rich: rich, time: stage.now, seen: true })
            const long = 'line one<br/>key: <b>value</b><br/><a href="https://example.com">site</a><br/>' + "more words ".repeat(30).trim()
            const t = make([{ key: "shell", app: "Shell", icon: "", rows: [row("rich", long, true), row("plain", "a <b> c", undefined),
                                                                          row("short", "Sender<br/>message", true)] }])
            t.height = stage.height
            const links = []
            t.linkRequested.connect(url => links.push(url))
            const rich = findChild(rows(t)[0], "notifBody"), plain = findChild(rows(t)[1], "notifBody"), short = findChild(rows(t)[2], "notifBody")
            compare(rich.textFormat, Text.StyledText)
            compare(plain.textFormat, Text.PlainText)
            // One line until it's opened up, with more than the text before its first break; then each on its own.
            compare(short.text, "Sender message")
            verify(!short.truncated)
            verify(rich.truncated)
            verify(rich.text.startsWith("line one key: <b>value</b> <a"))
            mouseClick(rows(t)[0], 40, 10)
            tryVerify(() => !rich.truncated)
            compare(rich.text, long)
            verify(rich.lineCount >= 4)
            // Its link opens.
            rich.linkActivated("https://example.com")
            compare(links, ["https://example.com"])
        }

        function test_an_app_without_events_says_so() {
            const t = make()
            t.settings = fakeSettings({ name: "", events: [], service: "" })
            mouseClick(all(t, "notifGroupMenu")[0])
            const box = findChild(t, "noteMenu")
            compare(findChild(box, "noteMenuHint").text, "This app has no separate settings for each kind of notification.")
            compare(findChild(box, "noteMenuOptions").visible, true)
            compare(findChild(box, "noteMenuEvents").visible, false)
        }

        function test_settings_for_each_service() {
            const row = (id, service, app) => ({ id: id, key: "org.kde.kded6", app: app, desktopEntry: "org.kde.kded6", icon: "", title: id, body: "", time: stage.now, seen: true, service: service })
            const t = make([{ key: "org.kde.kded6", app: "Network", icon: "", rows: [row("a", "networkmanagement", "Network"), row("b", "bluedevil", "Bluetooth"), row("c", "networkmanagement", "Network")] }])
            const s = fakeSettings({ name: "", events: [], hasBadges: false })
            t.settings = s
            mouseClick(all(t, "notifGroupMenu")[0])
            const box = findChild(t, "noteMenu")
            compare(findChild(box, "noteMenuSource1").visible, true)
            compare(findChild(box, "noteMenuSource2"), null)
            compare(findChild(box, "noteMenuEvents").visible, false)
            compare(findChild(box, "noteBadges").visible, false)
            waitForRendering(t)
            mouseClick(findChild(box, "noteMenuSource1"))
            compare(findChild(box, "noteMenuTitle").text, "Bluetooth")
            mouseClick(findChild(box, "notePopups"))
            compare(s.taken(), ["set org.kde.kded6|bluedevil popups false"])
        }

        function test_settings_that_are_shared_or_missing() {
            const t = make()
            t.settings = fakeSettings({ other: true, name: "", hasBadges: false, events: [] })
            mouseClick(all(t, "notifGroupMenu")[0])
            const box = findChild(t, "noteMenu")
            compare(findChild(box, "noteMenuTitle").text, "Other applications")
            verify(findChild(box, "noteMenuHint").text.startsWith("Shared by every app"))
            compare(findChild(box, "noteMenuOptions").visible, true)
            findChild(t, "notifSettingsMenu").close()
            t.settings = fakeSettings({ known: false, name: "", events: [] })
            mouseClick(all(t, "notifGroupMenu")[0])
            compare(findChild(box, "noteMenuTitle").text, "Telegram")
            verify(findChild(box, "noteMenuHint").text.startsWith("KDE has no settings"))
            compare(findChild(box, "noteMenuOptions").visible, false)
        }

        function test_clear() {
            const t = make()
            mouseClick(findChild(t, "notifClear"))
            compare(stage.calls, ["clear"])
        }

        function test_empty() {
            const t = make([])
            const empty = findChild(t, "notifEmpty")
            compare(empty.visible, true)
            compare(findChild(t, "notifEmptyTitle").text, "No notifications")
            compare(rows(t).length, 0)
        }
    }
}
