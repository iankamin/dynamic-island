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

        function test_each_notification_has_its_own_settings() {
            const row = (id, event, service) => ({ id: id, key: "org.kde.powerdevil", app: "Power", desktopEntry: "org.kde.powerdevil", icon: "", title: id, body: "text", time: stage.now, seen: true,
                                                   service: service === undefined ? "telegram" : service, event: event })
            const group = rows => ({ key: "org.kde.powerdevil", app: "Power", icon: "", rows: rows })
            const all4 = [row("a", "call"), row("b", "msg"), row("c", ""), row("d", "call", "plasma_workspace")]
            const t = make([group(all4)])
            const open = at => {
                const r = rows(t)[at]
                mouseMove(r, r.width / 2, 10)
                const dots = findChild(r, "notifRowMenu")
                tryCompare(dots, "visible", true)
                waitForRendering(t)
                mouseClick(dots)
            }
            // As with the app's, only while the island is the host.
            mouseMove(rows(t)[0], 60, 10)
            tryCompare(findChild(rows(t)[0], "notifRemove"), "visible", true)
            compare(findChild(rows(t)[0], "notifRowMenu").visible, false)
            const s = fakeSettings({ name: "Power Management" })
            t.settings = s
            const dots = findChild(rows(t)[0], "notifRowMenu"), x = findChild(rows(t)[0], "notifRemove")
            tryCompare(dots, "visible", true)
            const gap = x.mapToItem(t, 0, 0).x - dots.mapToItem(t, dots.width, 0).x
            verify(gap >= 0 && gap < 6, gap)
            compare(x.mapToItem(t, 0, 0).y, dots.mapToItem(t, 0, 0).y)

            const menu = findChild(t, "notifSettingsMenu"), box = findChild(t, "noteMenu"), entry = findChild(box, "noteMenuEntry")
            const shows = name => findChild(box, name).visible
            open(0)
            compare(menu.opened, true)
            // Not a click on the notification.
            compare(stage.calls, [])
            compare(findChild(box, "noteMenuTitle").text, "Incoming call")
            verify(findChild(box, "noteMenuHint").text.endsWith("from Power Management."))
            compare([shows("noteMenuEntry"), shows("noteMenuApp"), shows("noteMenuOptions"), shows("noteMenuEvents")], [true, true, false, false])
            compare(findChild(box, "noteEvent0"), null)
            waitForRendering(t)
            s.taken()
            mouseClick(findChild(entry, "noteEventPopup"))
            compare(s.taken(), ["action telegram call Popup false"])
            compare(findChild(entry, "noteEventPopup").checked, false)
            mouseClick(findChild(entry, "noteEventChoose"))
            waitForRendering(t)
            const list = findChild(entry, "noteEventSounds")
            tryCompare(list, "count", 3)
            mouseClick(findChild(list, "noteSound1"))
            compare(s.taken(), ["sound telegram call bell"])
            compare(findChild(entry, "noteEventSoundName").text, "bell")
            // Its button stays while the menu's open, wherever the pointer is. It stays with new cards
            // too, until the notification is gone.
            mouseMove(t, 2, 2)
            compare(findChild(rows(t)[0], "notifRowMenu").visible, true)
            t.groups = [group(all4.slice())]
            compare(menu.opened, true)
            t.groups = [group(all4.slice(1))]
            compare(menu.opened, false)
            t.groups = [group(all4)]

            // And from there, to everything for the app.
            open(1)
            compare(findChild(box, "noteMenuTitle").text, "New message")
            waitForRendering(t)
            mouseClick(findChild(box, "noteMenuApp"))
            compare(menu.opened, true)
            compare(findChild(box, "noteMenuTitle").text, "Power Management")
            compare([shows("noteMenuEntry"), shows("noteMenuApp"), shows("noteMenuOptions"), shows("noteMenuEvents")], [false, false, true, true])
            compare(shows("noteMenuHint"), false)
            menu.close()

            // One whose kind isn't known has the app's. So has one from somewhere else, such as Plasma's
            // shared events, even if the app has an event by that name: it's not the same one.
            for (const at of [2, 3]) {
                open(at)
                compare(findChild(box, "noteMenuTitle").text, "Power Management", at)
                verify(findChild(box, "noteMenuHint").text.startsWith("KDE doesn't know which kind"), at)
                compare([shows("noteMenuEntry"), shows("noteMenuOptions"), shows("noteMenuEvents")], [false, true, true], at)
                menu.close()
            }
            // The app's own menu is still for all of it.
            mouseClick(all(t, "notifGroupMenu")[0])
            compare(shows("noteMenuEntry"), false)
            compare(shows("noteMenuOptions"), true)
        }

        function test_an_app_without_events_says_so() {
            const t = make()
            t.settings = fakeSettings({ name: "", events: [], service: "" })
            const box = findChild(t, "noteMenu"), menu = findChild(t, "notifSettingsMenu")
            mouseClick(all(t, "notifGroupMenu")[0])
            compare(findChild(box, "noteMenuHint").text, "This app has no separate settings for each kind of notification.")
            menu.close()
            const r = rows(t)[0]
            mouseMove(r, 60, 10)
            tryCompare(findChild(r, "notifRowMenu"), "visible", true)
            waitForRendering(t)
            mouseClick(findChild(r, "notifRowMenu"))
            compare(findChild(box, "noteMenuTitle").text, "Telegram")
            verify(findChild(box, "noteMenuHint").text.startsWith("KDE has no settings for just this kind"))
            compare(findChild(box, "noteMenuOptions").visible, true)
            compare(findChild(box, "noteMenuApp").visible, false)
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
