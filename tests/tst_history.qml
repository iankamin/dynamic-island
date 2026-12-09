import QtQuick
import QtTest
import "../qml"

TestCase {
    id: tc
    name: "History"

    property real t: 0
    readonly property var telegram: ({ app: "Telegram", desktopEntry: "org.telegram.desktop", icon: "telegram", title: "Rina", body: "hi", replaces: 0 })

    Component {
        id: historyComp
        NotificationHistory { now: () => tc.t }
    }

    SignalSpy { id: editedSpy; signalName: "itemsEdited" }

    function make() {
        const h = createTemporaryObject(historyComp, tc)
        editedSpy.clear()
        editedSpy.target = h
        return h
    }

    function init() { t = 1000 }

    function test_add_saves_and_counts() {
        const h = make()
        h.add(telegram)
        compare(h.items.length, 1)
        compare(h.newCount, 1)
        compare(editedSpy.count, 1)
    }

    function test_blocked_app_not_saved_but_remembered() {
        const h = make()
        h.settings = Object.assign({}, h.settings, { off: ["org.telegram.desktop"] })
        h.add(telegram)
        compare(h.items.length, 0)
        compare(h.apps.length, 1)
        compare(editedSpy.count, 0)
    }

    function test_leave_clears_new() {
        const h = make()
        h.add(telegram)
        t = 2000
        h.leave()
        compare(h.newCount, 0)
        compare(h.lastSeen, 2000)
        t = 3000
        h.add(telegram)
        compare(h.newCount, 1)
    }

    function test_mark_seen_keeps_row() {
        const h = make()
        h.add(telegram)
        h.markSeen(h.items[0].id)
        compare(h.items.length, 1)
        compare(h.newCount, 0)
    }

    // Read from its popup: only the one with that id, from that run.
    function test_mark_seen_by_its_popup() {
        const h = make()
        h.add(Object.assign({}, telegram, { hostId: "7", session: "s1" }))
        t = 1100
        h.add(Object.assign({}, telegram, { title: "Budi", hostId: "7", session: "s0" }))
        t = 1200
        h.add(Object.assign({}, telegram, { title: "Ani", hostId: "8", session: "s1" }))
        compare(h.newCount, 3)
        editedSpy.clear()
        h.markSeenHosted("7", "s1")
        compare(h.newCount, 2)
        compare(h.items.filter(r => r.seen).map(r => r.title), ["Rina"])
        compare(editedSpy.count, 1)
        // Again, or one that isn't there, changes nothing.
        h.markSeenHosted("7", "s1")
        h.markSeenHosted("9", "s1")
        compare(editedSpy.count, 1)
    }

    function test_remove_and_clear() {
        const h = make()
        h.add(telegram)
        t = 2000
        h.add(telegram)
        h.remove(h.items[0].id)
        compare(h.items.length, 1)
        compare(h.items[0].time, 1000)
        compare(editedSpy.count, 3)
        h.clear()
        compare(h.items.length, 0)
        compare(editedSpy.count, 4)
    }

    function test_remove_group() {
        const h = make()
        // Same name, but not the same app.
        const script = Object.assign({}, telegram, { desktopEntry: "" })
        h.add(telegram)
        h.add(script)
        h.add(telegram)
        compare(h.groups.length, 2)
        editedSpy.clear()
        h.removeGroup("org.telegram.desktop")
        compare(h.items.map(r => r.key), ["app:Telegram"])
        compare(h.newCount, 1)
        // Saved once, not once per notification.
        compare(editedSpy.count, 1)
        h.removeGroup("app:Telegram")
        compare(h.items.length, 0)
    }

    function test_save_off_hides_count() {
        const h = make()
        h.add(telegram)
        h.settings = Object.assign({}, h.settings, { save: false })
        compare(h.newCount, 0)
        compare(h.items.length, 1)
    }

    function test_prune_drops_expired() {
        const h = make()
        h.add(telegram)
        t = 1000 + 8 * 86400000
        h.prune()
        compare(h.items.length, 0)
        compare(editedSpy.count, 2)
    }
}
