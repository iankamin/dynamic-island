import QtQuick
import QtTest
import "../qml/logic.js" as L

TestCase {
    name: "logic"

    function test_links() {
        compare(L.parseLinks("not json"), [])
        compare(L.parseLinks('[{"name":"A","url":"https://a.com"},{"name":"no url"}]').length, 1)
        compare(L.linkUrl("example.com", "file:///home/a"), "https://example.com")
        compare(L.linkUrl("http://x.com/p", "file:///home/a"), "http://x.com/p")
        compare(L.linkUrl("~/Documents", "file:///home/a"), "file:///home/a/Documents")
        compare(L.linkUrl("/srv/data", "file:///home/a"), "file:///srv/data")
        compare(L.linkName("https://www.youtube.com/watch?v=1"), "youtube.com")
        compare(L.linkName("file:///home/a/My%20Reports/"), "My Reports")
    }

    function test_colors() {
        compare(L.pushColor(["#111111", "#222222"], "#222222"), ["#222222", "#111111"])
        compare(L.pushColor(["#1", "#2", "#3"], "#4", 3), ["#4", "#1", "#2"])
        const f = L.colorFormats("#ff375f")
        compare(f.hex, "#FF375F")
        compare(f.rgb, "rgb(255, 55, 95)")
        compare(f.hsl, "hsl(348, 100%, 61%)")
        compare(L.colorFormats("#808080").hsl, "hsl(0, 0%, 50%)")
    }

    function test_next_loop() {
        compare(L.nextLoop(L.Loop.None), L.Loop.Playlist)
        compare(L.nextLoop(L.Loop.Playlist), L.Loop.Track)
        compare(L.nextLoop(L.Loop.Track), L.Loop.None)
    }

    function test_pick_empty() { compare(L.pickPlayer([], 0), -1) }

    function test_pick_ignores_stopped_and_untitled() {
        compare(L.pickPlayer([
            { status: L.Status.Stopped, title: "dead", playingSinceMs: 9, pausedSinceMs: 0 },
            { status: L.Status.Playing, title: "", playingSinceMs: 8, pausedSinceMs: 0 },
            { status: L.Status.Playing, title: "Evaluasi", playingSinceMs: 1, pausedSinceMs: 0 }], 10), 2)
    }

    function test_pick_most_recent_playing() {
        compare(L.pickPlayer([
            { status: L.Status.Playing, title: "a", playingSinceMs: 100, pausedSinceMs: 0 },
            { status: L.Status.Playing, title: "b", playingSinceMs: 200, pausedSinceMs: 0 }], 300), 1)
    }

    function test_pick_playing_beats_paused() {
        compare(L.pickPlayer([
            { status: L.Status.Paused, title: "a", playingSinceMs: 0, pausedSinceMs: 500 },
            { status: L.Status.Playing, title: "b", playingSinceMs: 100, pausedSinceMs: 0 }], 600), 1)
    }

    function test_pick_paused_within_timeout() {
        compare(L.pickPlayer([{ status: L.Status.Paused, title: "a", playingSinceMs: 0, pausedSinceMs: 1000 }], 1000 + 299999), 0)
    }

    function test_pick_paused_past_timeout() {
        compare(L.pickPlayer([{ status: L.Status.Paused, title: "a", playingSinceMs: 0, pausedSinceMs: 1000 }], 1000 + 300000), -1)
    }

    function test_island_state() {
        compare(L.islandState(false, true, true), "open")
        compare(L.islandState(false, true, false), "idle")
        compare(L.islandState(true, false, false), "compact")
        compare(L.islandState(true, true, false), "peek")
        compare(L.islandState(true, true, true), "open")
        compare(L.islandState(true, true, false, true), "alert")
        compare(L.islandState(false, false, true, true), "open")
        compare(L.islandState(true, true, false, true, true), "menu")
        compare(L.islandState(true, true, true, false, true), "open")
        compare(L.islandState(true, true, false, true, true, true), "tour")
    }

    function test_alert_size() {
        compare(L.alertSize("volume", 32, 12), { w: 300, h: 32, r: 12 })
        compare(L.alertSize("notification", 32, 12), { w: 400, h: 64, r: 22 })
        compare(L.alertSize("notification", 32, 12, { buttons: [{ key: "a", label: "A" }] }), { w: 400, h: 100, r: 24 })
        compare(L.alertSize("notification", 32, 12, { buttons: [] }), { w: 400, h: 64, r: 22 })
        compare(L.alertSize("job", 32, 12), { w: 400, h: 64, r: 22 })
        compare(L.alertSize("device", 32, 12), { w: 330, h: 72, r: 24 })
    }

    function test_glance_event_carries_link() {
        const now = new Date(2026, 9, 23, 16, 30)
        const g = L.idleGlance({ now: now, show: { events: true }, battery: -1,
            event: { title: "Sync", start: new Date(2026, 9, 23, 16, 33), end: new Date(2026, 9, 23, 17, 0), allDay: false, link: "https://meet.google.com/x" } })
        compare(g.link, "https://meet.google.com/x")
    }

    function test_recording_apps() {
        const streams = [
            { client: { name: "Discord" }, properties: {}, virtualStream: false },
            { client: { name: "dynamic-island" }, properties: {}, virtualStream: false },
            { client: null, properties: { "application.name": "OBS" }, virtualStream: false },
            { client: { name: "plasmashell" }, properties: {}, virtualStream: false },
            { client: { name: "Discord" }, properties: {}, virtualStream: false },
            { client: { name: "Peak" }, properties: {}, virtualStream: true }
        ]
        compare(L.recordingApps(streams), ["Discord", "OBS"])
    }

    function test_privacy_text() {
        compare(L.privacyText(["Discord"], []), "Microphone: Discord")
        compare(L.privacyText(["Discord", "OBS"], ["brave"]), "Microphone: Discord, OBS · Camera: brave")
        compare(L.privacyText([], []), "")
    }

    function test_format_time() {
        compare(L.formatTime(92000000), "1:32")
        compare(L.formatTime(241000000), "4:01")
        compare(L.formatTime(3725000000), "1:02:05")
        compare(L.formatTime(-5), "0:00")
        compare(L.formatTime(NaN), "0:00")
    }

    function test_month_grid_oct_2026() {
        const g = L.monthGrid(2026, 9)
        compare(g.length, 35)
        compare([g[0].y, g[0].m, g[0].d, g[0].inMonth], [2026, 8, 27, false])
        compare([g[4].m, g[4].d, g[4].inMonth], [9, 1, true])
    }

    function test_month_grid_feb_2026() {
        const g = L.monthGrid(2026, 1)
        compare([g[0].m, g[0].d, g[0].inMonth], [1, 1, true])
        compare(g.length, 28)
        compare([g[27].m, g[27].d], [1, 28])
    }

    function test_month_grid_6_rows() {
        const g = L.monthGrid(2026, 7)
        compare([g[0].m, g[0].d], [6, 26])
        compare([g[41].m, g[41].d, g[41].inMonth], [8, 5, false])
    }

    function test_event_label() {
        const now = new Date(2026, 9, 23, 14, 0)
        const ev = (a, b, allDay) => ({ start: a, end: b, allDay: allDay })
        const d = (day, h, m) => new Date(2026, 9, day, h || 0, m || 0)
        compare(L.eventWhen(ev(d(23, 15), d(23, 15, 45), false)), "15:00")
        compare(L.eventDetail(ev(d(23, 15), d(23, 15, 45), false), now), "Today · 45 min")
        compare(L.eventDetail(ev(d(23, 17, 30), d(23, 19), false), now), "Today · 1 h 30 min")
        compare(L.eventDetail(ev(d(24, 9), d(24, 10), false), now), "Tomorrow · 1 h")
        compare(L.eventWhen(ev(d(23), d(24), true)), "All day")
        compare(L.eventDetail(ev(d(23), d(24), true), now), "Today")
        compare(L.eventDetail(ev(d(24), d(25), true), now), "Tomorrow")
        // Days further off are named, not called tomorrow.
        compare(L.eventDetail(ev(d(27, 9), d(27, 10), false), now), L.dayName(d(27), now) + " · 1 h")
        compare(L.dayName(d(22), now), "Yesterday")
        compare(L.eventDetail(ev(d(27, 9), d(27, 10, 30), false), now, true), "1 h 30 min")
        compare(L.eventDetail(ev(d(27), d(28), true), now, true), "All day")
        compare(L.dayName(new Date(2026, 9, 30), now), "Fri 30 Oct")
    }

    function test_countdown_text_rounds_up() {
        compare(L.countdownText(300000), "5:00")
        compare(L.countdownText(298990), "4:59")
        compare(L.countdownText(500), "0:01")
        compare(L.countdownText(0), "0:00")
    }

    function test_wheel_steps() {
        let r = L.wheelSteps(0, 30)
        compare(r.steps, 0)
        r = L.wheelSteps(r.accum, 100)
        compare(r.steps, 1)
        compare(r.accum, 10)
        r = L.wheelSteps(0, -240)
        compare(r.steps, -2)
        r = L.wheelSteps(0, 0)
        compare(r.steps, 0)
    }

    function test_activities() {
        compare(L.activities(false, false), [])
        compare(L.activities(true, false), ["music"])
        compare(L.activities(false, true), ["timer"])
        compare(L.activities(true, true), ["music", "timer"])
        compare(L.activities(true, true, true), ["music", "timer", "jobs"])
        compare(L.activities(false, false, true), ["jobs"])
    }

    function test_pick_paused_custom_timeout() {
        const e = [{ status: L.Status.Paused, title: "a", playingSinceMs: 0, pausedSinceMs: 1000 }]
        compare(L.pickPlayer(e, 1000 + 59999, 60000), 0)
        compare(L.pickPlayer(e, 1000 + 60000, 60000), -1)
    }

    function test_calendar_label_hides_secret() {
        compare(L.calendarLabel("https://calendar.google.com/calendar/ical/someone%40gmail.com/private-abc123/basic.ics"), "someone@gmail.com")
        compare(L.calendarLabel("https://example.com/cal.ics"), "example.com")
        compare(L.calendarLabel("not a link"), "Calendar")
    }

    function test_to_list() {
        compare(L.toList(undefined), [])
        compare(L.toList(""), [])
        compare(L.toList("a"), ["a"])
        compare(L.toList(["a", "b"]), ["a", "b"])
    }

    function test_idle_glance_order() {
        const now = new Date(2026, 9, 23, 16, 35)
        const all = { events: true, battery: true, batteryLow: true, deviceLow: true, time: true, weather: true }
        const soon = { title: "Gym", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false }
        const base = { now: now, show: all, event: null, battery: 80, charging: false, temperature: 32 }
        const g = (over) => L.idleGlance(Object.assign({}, base, over))

        compare(g({ event: soon }).kind, "event")
        compare(g({ event: soon }).detail, "in 25 min")
        compare(g({ event: Object.assign({}, soon, { start: new Date(2026, 9, 23, 16, 30) }) }).detail, "now")
        // Too far away, all-day, or switched off: fall through.
        compare(g({ event: Object.assign({}, soon, { start: new Date(2026, 9, 23, 17, 6) }) }).kind, "clock")
        compare(g({ event: Object.assign({}, soon, { allDay: true }) }).kind, "clock")
        compare(g({ event: soon, show: Object.assign({}, all, { events: false }) }).kind, "clock")

        compare(g({ battery: 12 }).kind, "batteryLow")
        compare(g({ battery: 15 }).kind, "batteryLow")
        compare(g({ battery: 16 }).kind, "clock")
        compare(g({ battery: 12, charging: true }).kind, "clock")
        compare(g({ event: soon, battery: 12 }).kind, "event")
        // Without its own override, a low battery only marks the ring.
        const ringOnly = Object.assign({}, all, { batteryLow: false })
        compare(g({ battery: 12, show: ringOnly }).kind, "clock")
        compare(g({ battery: 12, show: ringOnly }).lowBattery, true)
        compare(g({ battery: 12, charging: true, show: ringOnly }).lowBattery, false)
        compare(g({ battery: 40, show: ringOnly }).lowBattery, false)
        compare(g({ battery: 12, show: Object.assign({}, ringOnly, { battery: false }) }).lowBattery, false)

        // A Bluetooth device running low comes after the laptop's battery, before tasks.
        const buds = [{ name: "Noise Earbuds", battery: 12, icon: "audio-headset" }]
        compare(g({ devices: buds }).kind, "deviceLow")
        compare(g({ devices: buds }).title, "Noise Earbuds")
        compare(g({ devices: buds }).detail, "12%")
        compare(g({ devices: buds, battery: 12 }).kind, "batteryLow")
        compare(g({ devices: buds, todo: { id: "t", text: "x" } }).kind, "deviceLow")
        compare(g({ devices: [{ name: "Mouse", battery: 40 }] }).kind, "clock")
        compare(g({ devices: buds, show: Object.assign({}, all, { deviceLow: false }) }).kind, "clock")

        // The next task comes after events and low battery, before the clock.
        const task = { id: "t1", text: "Send invoice", done: false }
        compare(g({ todo: task }).kind, "todo")
        compare(g({ todo: task }).title, "Send invoice")
        compare(g({ todo: task }).id, "t1")
        compare(g({ todo: task, event: soon }).kind, "event")
        compare(g({ todo: task, battery: 12 }).kind, "batteryLow")
        compare(g({ todo: task, show: Object.assign({}, all, { todo: false }) }).kind, "clock")
        compare(g({ todo: null }).kind, "clock")

        const clock = g({})
        compare(clock.time, "16:35")
        compare(clock.showTime, true)
        compare(clock.showWeather, true)
        compare(clock.showBattery, true)
        compare(g({ temperature: NaN }).showWeather, false)
        compare(g({ battery: -1 }).showBattery, false)
        compare(clock.updates, 0)
        compare(g({ updates: 7 }).updates, 0)
        compare(g({ updates: 7, show: Object.assign({}, all, { updates: true }) }).updates, 7)
        compare(g({ updates: -1, show: Object.assign({}, all, { updates: true }) }).updates, 0)
        compare(g({ aurUpdates: 2 }).aurUpdates, 0)
        compare(g({ aurUpdates: 2, show: Object.assign({}, all, { updates: true }) }).aurUpdates, 2)
        const pkgbuild = sums => "# sha256sums=('SKIP')\npkgname=foo\nsource=(a b)\nsha256sums=(" + sums + ")\nSKIP_TESTS=1\n"
        compare(L.pkgbuildChecksums(pkgbuild("'12ab' '34cd'")), "ok")
        for (const sums of ["'12ab' 'SKIP'", "'12ab'\n  SKIP", "\"SKIP\""])
            compare(L.pkgbuildChecksums(pkgbuild(sums)), "skips", sums)
        const srcinfo = lines => "pkgbase = foo\n" + lines.map(l => "\t" + l).join("\n") + "\n\npkgname = foo\n"
        compare(L.srcinfoChecksums(srcinfo(["source = https://example.org/a.tar.gz", "sha256sums = 12ab"])), "ok")
        compare(L.srcinfoChecksums(srcinfo(["source = git+https://example.org/a.git", "sha256sums = SKIP"])), "skips")
        // A signature's own checksum doesn't matter, and one kind of checksum is enough.
        compare(L.srcinfoChecksums(srcinfo(["source = a.tar.gz", "source = a.tar.gz.sig", "sha256sums = 12ab", "sha256sums = SKIP"])), "ok")
        compare(L.srcinfoChecksums(srcinfo(["source = a", "md5sums = SKIP", "b2sums = 12ab"])), "ok")
        compare(L.srcinfoChecksums(srcinfo(["source = a", "sha256sums = 12ab", "source_x86_64 = b", "sha256sums_x86_64 = SKIP"])), "skips")
        // Whatever isn't a build file is never "ok".
        for (const text of [null, "", "<!DOCTYPE html><title>Sign in</title>"])
            compare([L.pkgbuildChecksums(text), L.srcinfoChecksums(text)], ["failed", "failed"])
        compare(["skips", "checking", "failed", "ok", ""].map(L.checksumText), ["SKIPS CHECKSUM", "Checking…", "CHECKSUM UNKNOWN", "", ""])
        compare([-1, 0, 1, 5].map(L.updatesText), ["not checked yet", "up to date", "1 update", "5 updates"])
        compare(g({ show: { events: true, battery: true, time: false, weather: false } }).kind, "clock")
        compare(g({ show: { events: true, battery: false, time: false, weather: false } }).kind, "none")    }

    function test_idle_glance_charging_and_plugged_in() {
        const show = { time: true, battery: true, batteryLow: true, batteryCharging: true, batteryPlugged: true }
        const g = (over) => L.idleGlance(Object.assign({ now: new Date(2026, 9, 23, 16, 35), show: show, battery: 62, charging: true,
                                                         batteryState: "Charging", batteryMinutes: 80, temperature: NaN }, over))
        compare(g({}).kind, "batteryCharging")
        compare(g({}).title, "62%")
        compare(g({}).detail, "1 h 20 min until full")
        compare(g({}).icon, "battery-060-charging")
        compare(g({ batteryMinutes: -1 }).detail, "charging")
        // Held at a charge limit, or full: plugged in, but not charging.
        compare(g({ batteryState: "Not charging" }).kind, "batteryPlugged")
        compare(g({ batteryState: "Not charging" }).detail, "not charging")
        compare(g({ battery: 100, batteryState: "Full" }).kind, "batteryPlugged")
        compare(g({ battery: 100, batteryState: "Full" }).detail, "full")
        compare(g({ batteryState: "Unknown" }).detail, "plugged in")
        // With only plugged in chosen, it covers charging too.
        const plugged = Object.assign({}, show, { batteryCharging: false })
        compare(g({ show: plugged }).kind, "batteryPlugged")
        compare(g({ show: plugged }).detail, "charging")
        compare(g({ show: Object.assign({}, plugged, { batteryPlugged: false }) }).kind, "clock")
        // On battery, or without one, neither.
        compare(g({ charging: false, batteryState: "Discharging" }).kind, "clock")
        compare(g({ battery: -1 }).kind, "clock")
        // After low battery and events, before tasks.
        const task = { id: "t1", text: "Send invoice", done: false }
        compare(g({ show: Object.assign({}, show, { todo: true }), todo: task }).kind, "batteryCharging")
        const soon = { title: "Gym", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false }
        compare(g({ show: Object.assign({}, show, { events: true }), event: soon }).kind, "event")
        compare(L.batteryTime(45), "45 min")
        compare(L.batteryTime(120), "2 h")
        compare(L.batteryTime(-1), "")
    }

    function test_idle_glance_after_switching_activity() {
        const desk = (n, current) => ({ id: "d" + n, number: n, name: "Desktop " + n, current: current })
        const show = { activityChange: true, events: true, batteryLow: true, time: true }
        const soon = { title: "Gym", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false }
        const g = (over) => L.idleGlance(Object.assign({ now: new Date(2026, 9, 23, 16, 35), show: show, battery: 10, charging: false, temperature: NaN,
                                                         activity: { id: "1", name: "Gaming", icon: "" }, activityChanged: true,
                                                         desktops: [desk(1, true), desk(2, false)], event: soon }, over))
        // It comes first: it's what was just done.
        compare(g({}).kind, "activity")
        compare(g({}).title, "Gaming")
        compare(g({}).showDesktops, true)
        compare(g({ desktops: [desk(1, true)] }).showDesktops, false)
        compare(g({ activityChanged: false }).kind, "event")
        // A preview has no overrides.
        compare(g({ preview: true }).kind, "clock")
        compare(g({ activity: {} }).kind, "event")
        compare(g({ show: Object.assign({}, show, { activityChange: false }) }).kind, "event")
    }

    function test_idle_glance_after_switching_desktop() {
        const desk = (n, current) => ({ id: "d" + n, number: n, name: "Desktop " + n, current: current })
        const show = { activityChange: true, events: true, time: true }
        const soon = { title: "Gym", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false }
        const g = (over) => L.idleGlance(Object.assign({ now: new Date(2026, 9, 23, 16, 35), show: show, battery: 80, charging: false, temperature: NaN,
                                                         activity: { id: "1", name: "Gaming", icon: "" }, desktopChanged: true,
                                                         desktops: [desk(1, false), desk(2, true)], event: soon }, over))
        // Off unless chosen.
        compare(g({}).kind, "event")
        const on = Object.assign({}, show, { desktopChange: true })
        // Without the pager among the glances: the desktops alone, and the pills give way, as to any override.
        compare(g({ show: on }).kind, "desktopSwitch")
        verify(L.isOverride(g({ show: on })))
        // With it: the glances themselves, any other override giving way for the moment.
        const withPager = Object.assign({}, on, { desktops: true })
        compare(g({ show: withPager }).kind, "clock")
        compare(g({ show: withPager }).showDesktops, true)
        compare(g({ show: withPager, desktopChanged: false }).kind, "event")
        // An Activity switch comes first; it doesn't need that one to be on, though.
        compare(g({ show: on, activityChanged: true }).kind, "activity")
        compare(g({ show: Object.assign({}, on, { activityChange: false }) }).kind, "desktopSwitch")
        // One desktop has nothing to show; a preview has no overrides.
        compare(g({ show: on, desktops: [desk(1, true)] }).kind, "event")
        compare(g({ show: on, preview: true }).kind, "clock")
    }

    function test_note_rules() {
        const discord = { desktopEntry: "discord", app: "Discord", appIcon: "discord", title: "Rizky" }
        const shell = { desktopEntry: "", app: "notify-send", title: "Done" }
        compare(L.noteRuleKey(discord), "discord")
        compare(L.noteRuleKey(shell), "@other:notify-send")
        compare(L.noteRuleKey({ service: "powerdevil", app: "Power" }), "service:powerdevil")
        compare(L.parseNoteRules("{bad"), {})
        compare(L.parseNoteRules("[]"), {})
        // Each on until turned off.
        compare(L.noteRule({}, discord), { history: true, popup: true, dnd: true, badge: true })
        let rules = L.setNoteRule({}, discord, "popup", false)
        rules = L.setNoteRule(rules, discord, "badge", false)
        compare(L.noteRule(rules, discord), { history: true, popup: false, dnd: true, badge: false })
        compare(L.noteRule(rules, Object.assign({}, discord, { title: "Other" })).popup, true)
        compare(rules.discord.name, "Discord")
        compare(rules.discord.desktopEntry, "discord")
        // Back on, it stays, with every switch on too, until it's removed.
        rules = L.setNoteRule(rules, discord, "popup", true)
        compare(rules.discord.titles.Rizky, { badge: false })
        const allOn = L.setNoteRule(rules, discord, "badge", true)
        compare(allOn.discord.titles.Rizky, {})
        compare(L.noteRule(allOn, discord), { history: true, popup: true, dnd: true, badge: true })
        compare(L.noteRuleApps(allOn).map(a => a.titles.map(t => t.title)), [["Rizky"]])
        compare(L.removeNoteRule(allOn, "discord", "Rizky"), {})
        rules = L.setNoteRule(L.setNoteRule(rules, shell, "history", false), Object.assign({}, discord, { title: "Art" }), "dnd", false)
        compare(L.noteRuleApps(rules).map(a => a.name + ": " + a.titles.map(t => t.title).join(", ")), ["Discord: Art, Rizky", "notify-send: Done"])
        compare(L.noteRuleApps(rules)[1].titles[0].history, false)
        compare(L.removeNoteRule(rules, "@other:notify-send", "Done")["@other:notify-send"], undefined)
        compare(L.removeNoteRule(rules, "discord", "Rizky").discord.titles, { Art: { dnd: false } })
        // What the app allows: an app without badges counts them on.
        compare(L.noteAppAllows({ popups: false }, "popup"), false)
        compare(L.noteAppAllows({ badges: false, hasBadges: false }, "badge"), true)
        compare(L.noteAppAllows({ badges: false, hasBadges: true }, "badge"), false)
        compare(L.noteAppAllows({}, "history"), true)
    }

    function test_history_keeps_the_popups_formatting() {
        const n = { app: "Shell", desktopEntry: "", title: "Build", body: "line one<br/>key: <b>value</b>", icon: "", rich: true }
        const items = L.historyAdd([], n, 1000, 7)
        compare(items[0].body, "line one<br/>key: <b>value</b>")
        compare(items[0].rich, true)
        compare(L.historyAdd([], Object.assign({}, n, { rich: undefined }), 1000, 7)[0].rich, undefined)
        // An overheard update of it is plain text, which mustn't be read as markup.
        const update = L.historyAdd(items, { app: "Shell", desktopEntry: "", title: "Build", body: "a <b> c", icon: "", replaces: 3 }, 2000, 7)
        compare(update.length, 1)
        compare(update[0].body, "a <b> c")
        compare(update[0].rich, undefined)
    }

    function test_one_line() {
        compare(L.oneLine("Sender<br/>message"), "Sender message")
        compare(L.oneLine("a <br>\n<BR />b<br/><br/>c<br/>"), "a b c")
        compare(L.oneLine("key: <b>value</b>"), "key: <b>value</b>")
        compare(L.oneLine(undefined), "")
    }

    function test_new_count_leaves_out_what_shows_no_badge() {
        const n = (title, badge) => ({ app: "Discord", desktopEntry: "discord", title: title, body: "", icon: "", badge: badge })
        let items = L.historyAdd([], n("a"), 1000, 7)
        items = L.historyAdd(items, n("b", false), 2000, 7)
        compare(items[0].badge, false)
        compare(items[1].badge, undefined)
        compare(L.newCount(items, 0), 1)
    }

    function test_glance_layout() {
        compare(L.glanceLayout(""), L.GLANCE_LAYOUT)
        compare(L.GLANCE_SECTIONS.map(s => s.title), ["Left Glance", "Center Glance", "Right Glance"])
        // Every glance is in one section, with its switch in Prefs.idle.
        const all = [].concat(L.GLANCE_LAYOUT.left, L.GLANCE_LAYOUT.center, L.GLANCE_LAYOUT.right)
        compare(all.slice().sort(), L.GLANCES.map(g => g.key).sort())
        const moved = L.glanceLayout(JSON.stringify({ left: ["music", "time"], center: ["battery"], right: [] }))
        // Ones left out of what was saved go back to their usual section.
        compare(moved.left, ["music", "time", "activity", "desktops"])
        compare(moved.center, ["battery", "weather", "updates"])
        compare(moved.right, ["timer", "jobs", "notifications"])
        // Without the glances, pills in the middle go to the right end, before what's there.
        const placed = L.placedGlances({ left: ["activity"], center: ["time", "timer"], right: ["music"] }, false)
        compare(placed, { left: ["activity"], center: ["time"], right: ["timer", "music"] })
        compare(L.placedGlances(moved, true), moved)
    }

    function test_shown_glances() {
        const layout = { left: ["activity", "music"], center: ["time", "weather", "updates", "timer"], right: ["jobs", "battery", "desktops"] }
        const clock = { kind: "clock", showActivity: true, showTime: true, showWeather: false, showBattery: true, showDesktops: true, updates: 0, aurUpdates: 2 }
        compare(L.shownGlances(layout, clock, ["timer"], true),
                { left: ["activity"], center: ["time", "updates", "timer"], right: ["battery", "desktops"] })
        // An override leaves nothing, the pills included; without the glances there are no overrides.
        compare(L.shownGlances(layout, { kind: "event" }, ["music", "jobs"], true), { left: [], center: [], right: [] })
        compare(L.shownGlances(layout, { kind: "activity" }, ["music"], true).left, [])
        compare(L.shownGlances(layout, { kind: "none" }, ["music"], true).left, ["music"])
        compare(L.shownGlances(L.placedGlances(layout, false), { kind: "event" }, ["timer"], false), { left: [], center: [], right: ["timer"] })
        compare([L.isOverride({ kind: "todo" }), L.isOverride({ kind: "clock" }), L.isOverride({ kind: "none" })], [true, false, false])
        // A preview shows every one that's on, whatever's going on.
        compare(L.previewGlances(layout, ["activity", "music", "updates", "desktops"]), { left: ["activity", "music"], center: ["updates"], right: ["desktops"] })
        // Lines between glances, but not beside the shapes of the pills and the ring.
        compare(L.glanceDivider("time", "weather"), true)
        compare(L.glanceDivider(undefined, "weather"), false)
        compare(L.glanceDivider("time", "music"), false)
        compare(L.glanceDivider("battery", "time"), false)
        compare(L.glanceDivider("time", "notifications"), false)
        // New notifications are there whatever the glance.
        compare(L.shownGlances(layout, { kind: "todo" }, ["notifications"], true).right, [])
        compare(L.shownGlances({ left: ["notifications"], center: [], right: [] }, { kind: "todo" }, ["notifications"], true).left, ["notifications"])
    }

    function test_panel_pages() {
        const layout = L.pageLayout("")
        compare(layout, L.PAGE_LAYOUT)
        compare(L.PAGES.map(p => p.key).sort(), [].concat(layout.bar, layout.menu).sort())
        // The menu's two last used ones are in the bar too, in the menu's order.
        let tabs = L.panelTabs(layout, ["updates"], ["shelf", "clipboard", "notes"], [])
        compare(tabs.bar, ["home", "music", "timer", "mixer", "notifications", "todo"])
        compare(tabs.recent, ["clipboard", "shelf"])
        compare(tabs.menu, ["clipboard", "notes", "shelf", "links", "color"])
        // Before any are used, the first ones; off ones and absent ones aren't anywhere.
        tabs = L.panelTabs(layout, ["updates", "clipboard"], [], ["notifications"])
        compare(tabs.recent, ["notes", "shelf"])
        compare(tabs.bar.includes("notifications"), false)
        // A page used last that has moved to the bar doesn't count.
        tabs = L.panelTabs({ bar: ["home", "shelf"], menu: ["notes", "links"] }, [], ["shelf", "links"], [])
        compare(tabs.recent, ["notes", "links"])
        compare(L.panelTabs({ bar: ["home"], menu: [] }, [], [], []).recent, [])
        compare(L.usedPage(["a", "b", "c"], "c"), ["c", "a", "b"])
        compare(L.usedPage([], "a"), ["a"])
        compare(L.recentPages("", "shelf"), ["shelf"])
        compare(L.recentPages('["notes","links"]', "shelf"), ["notes", "links"])
        compare(L.recentPages("{bad", ""), [])
        compare(L.quickOrder(""), L.QUICK_BUTTONS.map(b => b.key))
        compare(L.quickOrder('{"buttons":["lock","wifi"]}').slice(0, 3), ["lock", "wifi", "battery"])
    }

    function test_idle_glance_activity_and_desktops() {
        const desk = (n, current) => ({ id: "d" + n, number: n, name: "Desktop " + n, current: current })
        const three = [desk(1, false), desk(2, true), desk(3, false)]
        const only = { activity: true, desktops: true }
        const g = (over) => L.idleGlance(Object.assign({ now: new Date(2026, 9, 23, 16, 35), show: only, battery: -1, temperature: NaN,
                                                         activity: { id: "1", name: "Gaming", icon: "" }, desktops: three }, over))
        compare(g({}).kind, "clock")
        compare(g({}).showActivity, true)
        compare(g({}).showDesktops, true)
        // Either one is enough on its own; switched off or with nothing to show, they're left out.
        compare(g({ activity: {} }).showActivity, false)
        compare(g({ activity: {} }).kind, "clock")
        compare(g({ desktops: [] }).kind, "clock")
        compare(g({ desktops: [desk(1, true)] }).showDesktops, false)
        compare(g({ activity: {}, desktops: [desk(1, true)] }).kind, "none")
        compare(g({ show: {} }).kind, "none")
        // More pressing things still come first.
        compare(g({ show: Object.assign({ todo: true }, only), todo: { id: "t", text: "x" } }).kind, "todo")
    }

    function test_pager_desktops() {
        const list = (count, current) => Array.from({ length: count }, (x, i) => ({ id: "d" + i, number: i + 1, current: i + 1 === current }))
        const numbers = (count, current) => L.pagerDesktops(list(count, current)).map(d => d.number)
        compare(numbers(0, 0), [])
        compare(numbers(3, 2), [1, 2, 3])
        compare(numbers(9, 9), [1, 2, 3, 4, 5, 6, 7, 8, 9])
        // With more than fit, the ones around the current one.
        compare(numbers(20, 1), [1, 2, 3, 4, 5, 6, 7, 8, 9])
        compare(numbers(20, 10), [6, 7, 8, 9, 10, 11, 12, 13, 14])
        compare(numbers(20, 20), [12, 13, 14, 15, 16, 17, 18, 19, 20])
        compare(L.pagerWidth([]), 0)
        compare(L.pagerWidth(list(3, 1)), 68)
    }

    function test_outputs_in_use() {
        const outs = [{ index: 1, name: "A" }, { index: 2, name: "B" }, { index: 3, name: "C" }]
        const app = (output, corked) => ({ deviceIndex: output, corked: !!corked })
        const names = (apps, playing) => L.outputsInUse(outs, apps, playing).map(o => o.name)
        compare(names([]), [])
        compare(names([app(2), app(2), app(1)]), ["A", "B"])
        // A paused app still has its output, but nothing plays there.
        compare(names([app(1), app(3, true)]), ["A", "C"])
        compare(names([app(1), app(3, true)], true), ["A"])
        compare(names([app(99)]), [])

        compare(L.ownOutput(app(1), outs, outs[0]), null)
        compare(L.ownOutput(app(2), outs, outs[0]).name, "B")
        compare(L.ownOutput(app(99), outs, outs[0]), null)
        compare(L.ownOutput(app(2), outs, null), null)
    }

    function test_used_outputs_and_volume_rows() {
        const outs = [1, 2, 3, 4, 5, 6].map(i => ({ index: i }))
        const used = (apps, def) => L.usedOutputs(outs, apps.map(i => ({ deviceIndex: i })), def).map(o => o.index)
        // The default one comes first, in use or not, and only once.
        compare(used([], outs[2]), [3])
        compare(used([3, 3], outs[2]), [3])
        compare(used([1, 3, 5], outs[2]), [3, 1, 5])
        compare(used([2], null), [2])
        const rows = (list, changed) => L.volumeRows(list, changed).map(o => o.index)
        compare(rows(outs.slice(0, 2), outs[1]), [1, 2])
        compare(rows(outs, outs[1]), [1, 2, 3, 4])
        // The one that changed is always shown.
        compare(rows(outs, outs[5]), [1, 2, 3, 6])
        compare(rows([], outs[0]), [1])

        compare(L.alertSize("volume", 32, 12, { outputs: [] }).h, 32)
        compare(L.alertSize("volume", 32, 12, { outputs: [{}] }).h, 32)
        compare(L.alertSize("volume", 32, 12, { outputs: [{}, {}] }).h, 64)
        compare(L.alertSize("volume", 32, 12, { outputs: [{}, {}, {}, {}] }).h, 116)
        compare(L.deviceName({ description: "Game", ports: [], activePortIndex: -1 }), "Game")
        compare(L.deviceName({ description: "Built-in Speaker", ports: [{ description: "Speaker" }], activePortIndex: 0 }), "Speaker")
    }

    function test_idle_glance_volumes() {
        const g = (volumes, show, battery, charging, todo) => L.idleGlance({ now: new Date(2026, 9, 23, 16, 35), show: show || { volumes: true }, battery: battery || -1,
                                                                             charging: !!charging, batteryState: charging ? "Charging" : "Discharging", temperature: NaN,
                                                                             volumes: volumes, todo: todo || null })
        compare(g([]).kind, "none")
        compare(g([{}]).kind, "none")
        // Several at once take the row's place, after low battery and before charging.
        compare(g([{}, {}]).kind, "volumes")
        compare(g([{}, {}, {}]).count, 3)
        compare(g([{}, {}], { time: true }).kind, "clock")
        compare(g([{}, {}], { volumes: true, batteryLow: true }, 10).kind, "batteryLow")
        compare(g([{}, {}], { volumes: true, batteryCharging: true, todo: true }, 50, true, { id: "t", text: "Send invoice" }).kind, "volumes")
    }

    function test_window_behind() {
        const pill = Qt.rect(360, 0, 180, 32)
        const behind = (...w) => L.windowBehind(w.map(r => Qt.rect(r[0], r[1], r[2], r[3])), pill)
        compare(behind(), false)
        compare(L.windowBehind(undefined, pill), false)
        compare(behind([-100, 0, 3440, 1400]), true)
        compare(behind([530, 20, 300, 300]), true)
        // Below it, beside it, or only touching it.
        compare(behind([0, 32, 900, 400]), false)
        compare(behind([540, 0, 300, 300]), false)
        compare(behind([0, 0, 360, 300]), false)
        compare(behind([0, 40, 900, 400], [400, 10, 10, 10]), true)
    }

    function test_sound_devices() {
        const named = names => names.map(n => ({ name: n, virtualDevice: n.startsWith("virtual") }))
        const kept = names => L.soundDevices(named(names)).map(d => d.name)
        compare(kept(["alsa_output.hdmi", "virtual_sink", "easyeffects_sink"]), ["alsa_output.hdmi", "virtual_sink", "easyeffects_sink"])
        compare(kept(["alsa_input.mic", "alsa_output.hdmi.monitor", "virtual_mic"]), ["alsa_input.mic", "virtual_mic"])
        compare(kept(["auto_null", "auto_null.monitor"]), [])
    }

    function test_device_label() {
        compare(L.deviceLabel("Ryzen HD Audio Controller Speaker", "Speaker"), "Speaker")
        compare(L.deviceLabel("Galaxy Buds2", "Headset"), "Galaxy Buds2")
        compare(L.deviceLabel("USB Mic", ""), "USB Mic")
    }

    function test_ago() {
        const now = new Date(2026, 9, 23, 16, 52).getTime()
        compare(L.ago(now - 20000, now), "now")
        compare(L.ago(now - 9 * 60000, now), "9 min")
        compare(L.ago(now - 2 * 3600000, now), "2 h")
        compare(L.ago(new Date(2026, 9, 22, 23, 0).getTime(), now), "Yesterday")
        compare(L.ago(new Date(2026, 9, 20, 9, 0).getTime(), now), "20 Oct")
    }

    function test_note_when() {
        const now = new Date(2026, 9, 23, 16, 52).getTime()
        compare(L.noteWhen(new Date(2026, 9, 23, 9, 5).getTime(), now), "Today 09:05")
        compare(L.noteWhen(new Date(2026, 9, 22, 9, 5).getTime(), now), "Yesterday")
        compare(L.noteWhen(new Date(2026, 9, 20, 9, 5).getTime(), now), "20 Oct")
    }

    function test_clip_meta() {
        const now = 10000000
        compare(L.clipMeta({ kind: "text", text: "hello", time: now }, now), "Text · 5 characters · just now")
        compare(L.clipMeta({ kind: "link", text: "https://x.y", time: now - 9 * 60000 }, now), "Link · 9 min ago")
        compare(L.clipMeta({ kind: "image", width: 1920, height: 1080, time: now - 3600000 }, now), "Image · 1920 × 1080 · 1 h ago")
    }

    function test_clip_rows() {
        const items = [
            { id: "1", kind: "text", text: "Hello there", pinned: false },
            { id: "2", kind: "link", text: "https://a.b", pinned: true },
            { id: "3", kind: "image", pinned: false }
        ]
        compare(L.clipRows(items, "", "all").map(r => r.header || r.id), ["Pinned", "2", "Recent", "1", "3"])
        compare(L.clipRows(items, "", "image").map(r => r.header || r.id), ["Recent", "3"])
        compare(L.clipRows(items, "HELLO", "all").map(r => r.header || r.id), ["Recent", "1"])
        compare(L.clipRows([], "", "all").length, 0)
    }

    function test_job_merge() {
        const a = L.jobMerge({}, { title: "Downloading", percent: 140 }, 1000)
        compare(a.startMs, 1000)
        compare(a.percent, 100)
        const b = L.jobMerge(a, { speed: 5 }, 3000)
        compare(b.title, "Downloading")
        compare(b.startMs, 1000)
        compare(b.speed, 5)
        compare(a.speed, undefined)
    }

    function test_job_name() {
        compare(L.jobName({ descriptionValue2: "/home/alnyz/Downloads/ubuntu-26.04.1-desktop-amd64.iso" }), "ubuntu-26.04.1-desktop-amd64.iso")
        compare(L.jobName({ descriptionValue1: "https://x.org/a/b.zip?t=1" }), "b.zip")
        compare(L.jobName({ title: "Copying" }), "Copying")
        compare(L.jobName({}), "File")
        compare(L.jobName({ title: "Extracting Files", descriptionValue1: "/home/alnyz/test-extract-3gb.zip", descriptionValue2: "/home/alnyz" }), "test-extract-3gb.zip")
        compare(L.jobName({ descriptionValue2: "/home/alnyz/Downloads/50% off.pdf" }), "50% off.pdf")
        compare(L.jobName({ descriptionValue2: "/home/alnyz/Music/Track #1.flac" }), "Track #1.flac")
        compare(L.jobName({ descriptionValue1: "https://x.org/a%20b.zip#top" }), "a b.zip")
        compare(L.jobName({ descriptionValue1: "https://x.org/100%.zip" }), "100%.zip")
    }

    function test_job_verb() {
        compare(L.jobVerb({ title: "Copying", destUrl: "file:///run/media/alnyz/Backup" }), "Copying to Backup")
        compare(L.jobVerb({ title: "Extracting Files" }), "Extracting Files")
        // Documents being printed.
        const printing = L.printJobProps({ id: 12, title: "Report/Q3.pdf", printer: "HL-L2350DW", state: "processing", sheets: 1, pages: 4 })
        compare(printing.title, "Printing")
        compare(printing.percent, 25)
        compare(L.jobName(printing), "Report/Q3.pdf")
        compare(L.jobVerb(printing), "Printing on HL-L2350DW · page 2 of 4")
        compare(L.jobVerb(L.printJobProps({ id: 12, title: "a", printer: "P", state: "processing", sheets: -1, pages: -1 })), "Printing on P")
        // Without a page count: no percentage, the page it's on instead, and left out of the jobs' percentage.
        const unknown = L.printJobProps({ id: 12, title: "a", printer: "P", state: "processing", sheets: 3, pages: -1 })
        compare(L.jobVerb(unknown), "Printing on P")
        compare(unknown.indeterminate, true)
        compare(L.jobProgress(unknown), "Page 4")
        compare(L.jobProgress(Object.assign({}, unknown, { printState: "pending" })), "")
        compare(L.jobProgress(printing), "25%")
        const going = Object.assign({}, unknown, { startMs: 0 })
        const download = { startMs: 0, title: "Downloading", percent: 50 }
        compare(L.jobsSummary({ p: going, d: download }, 10000).percent, 50)
        compare(L.jobsProgress(L.jobsSummary({ p: going, d: download }, 10000)), "2 · 50%")
        compare(L.jobsSummary({ p: going }, 10000).percent, -1)
        compare(L.jobsProgress(L.jobsSummary({ p: going }, 10000)), "Page 4")
        compare(L.jobsProgress(L.jobsSummary({ p: going, q: Object.assign({}, going) }, 10000)), "2")
        compare(L.jobsProgress(L.jobsSummary({ d: download }, 10000)), "50%")
        compare(L.jobVerb(L.printJobProps({ id: 12, title: "a", printer: "P", state: "held", sheets: -1, pages: -1 })), "Paused on P")
        compare(L.jobVerb(L.printJobProps({ id: 12, title: "a", printer: "P", state: "pending", sheets: -1, pages: -1 })), "Waiting for P")
        compare(L.jobId(L.PRINT_KEY + 12), "print-12")
        compare(L.jobId(":1.5 /jobs/job_12"), "12")
        compare(L.printControls([{ id: 12, state: "held" }, { id: 13, state: "stopped" }]),
                { "print-12": { canPause: true, paused: true, canCancel: true }, "print-13": { canPause: false, paused: false, canCancel: true } })
        // As an override: the one going on (name and progress), or how many; above the next task.
        const show = { jobsOverride: true, todo: true, time: true }
        const one = L.jobsSummary({ d: { startMs: 0, title: "Downloading", descriptionValue2: "/tmp/big.iso", percent: 40 } }, 10000)
        const g = L.idleGlance({ now: new Date(), show: show, jobs: one, todo: { id: "t", text: "Tea" } })
        compare(g.kind, "jobs")
        compare(g.title, "big.iso")
        compare(g.detail, "40%")
        compare(g.icon, "download-symbolic")
        compare(g.percent, 40)
        const doc = L.jobsSummary({ p: Object.assign(L.printJobProps({ id: 4, title: "Q3.pdf", printer: "P", state: "processing", sheets: 1, pages: -1 }), { startMs: 0 }) }, 10000)
        const pg = L.idleGlance({ now: new Date(), show: show, jobs: doc })
        compare([pg.title, pg.detail, pg.icon, pg.percent], ["Q3.pdf", "Page 2", "printer-symbolic", -1])
        const waiting = L.jobsSummary({ p: Object.assign(L.printJobProps({ id: 4, title: "Q3.pdf", printer: "P", state: "pending", sheets: -1, pages: -1 }), { startMs: 0 }) }, 10000)
        compare(L.idleGlance({ now: new Date(), show: show, jobs: waiting }).detail, "Waiting")
        const two = L.jobsSummary({ a: { startMs: 0, title: "Copying", percent: 20 }, b: { startMs: 0, title: "Copying", percent: 60 } }, 10000)
        compare([L.idleGlance({ now: new Date(), show: show, jobs: two }).title, L.idleGlance({ now: new Date(), show: show, jobs: two }).detail], ["2 jobs", "40%"])
        // Off: the task, as before.
        compare(L.idleGlance({ now: new Date(), show: { todo: true, time: true }, jobs: one, todo: { id: "t", text: "Tea" } }).kind, "todo")
        compare(L.jobDoneTitle({ title: "Printing" }), "Printed")
        compare(L.jobFailTitle({ title: "Printing" }), "Print failed")
    }

    function test_job_time_left() {
        compare(L.jobTimeLeft({ totalBytes: 100e6, processedBytes: 64e6, speed: 1e6 }), "36 s")
        compare(L.jobTimeLeft({ totalBytes: 100e6, processedBytes: 64e6, speed: 0 }), "")
        compare(L.jobTimeLeft({ processedBytes: 64e6, speed: 1e6 }), "")
        compare(L.jobTimeLeft({ totalBytes: 6.5e9, processedBytes: 0, speed: 11e6 }), "10 min")
        compare(L.jobTimeLeft({ totalBytes: 4e9, processedBytes: 0, speed: 1e6 }), "1 h 7 min")
    }

    function test_jobs_summary() {
        const a = { startMs: 0, totalBytes: 6.5e9, processedBytes: 2.7e9, percent: 42 }
        const b = { startMs: 0, totalBytes: 14.2e9, processedBytes: 9.1e9, percent: 64 }
        const young = { startMs: 9000, percent: 10 }
        const one = L.jobsSummary({ x: a, y: young }, 10000)
        compare(one.count, 1)
        compare(one.shown[0], a)
        compare(L.jobsSummary({ x: a, y: b }, 10000).percent, 57)
        compare(L.jobsSummary({ x: a, y: { startMs: 0, percent: 50 } }, 10000).percent, 46)
        const none = L.jobsSummary({}, 10000)
        compare(none.count, 0)
        compare(none.percent, 0)
        compare(none.shown, [])
    }

    function test_job_titles() {
        compare(L.jobDoneTitle({ title: "Downloading" }), "Downloaded")
        compare(L.jobDoneTitle({ title: "Copying" }), "Copied")
        compare(L.jobDoneTitle({ title: "Moving" }), "Moved")
        compare(L.jobDoneTitle({ title: "Extracting Files" }), "Extracted")
        compare(L.jobDoneTitle({ title: "Deleting" }), "Deleting")
        compare(L.jobFailTitle({ title: "Downloading" }), "Download failed")
        compare(L.jobFailTitle({ title: "Copying" }), "Copy failed")
        compare(L.jobFailTitle({ title: "Moving" }), "Move failed")
        compare(L.jobFailTitle({ title: "Extracting Files" }), "Extraction failed")
        compare(L.jobFailTitle({ title: "Deleting" }), "Deleting failed")
    }

    function test_format_size() {
        compare(L.formatSize(2.7e9), "2.7 GB")
        compare(L.formatSize(14.2e9), "14.2 GB")
        compare(L.formatSize(40.4e6), "40 MB")
        compare(L.formatSize(300e3), "300 KB")
        compare(L.formatSize(0), "0 KB")
    }

    readonly property var notif: o => Object.assign({ app: "Telegram", desktopEntry: "org.telegram.desktop", icon: "telegram", title: "Rina", body: "hi", replaces: 0 }, o)
    readonly property var allOn: ({ save: true, system: true, apps: true, others: true, off: [] })

    function test_notif_kind() {
        compare(L.notifKind(notif()), "apps")
        compare(L.notifKind(notif({ desktopEntry: "org.kde.kdeconnect.daemon" })), "system")
        compare(L.notifKind(notif({ desktopEntry: "" })), "others")
    }

    function test_notif_key() {
        compare(L.notifKey(notif()), "org.telegram.desktop")
        compare(L.notifKey(notif({ desktopEntry: "", app: "foo" })), "app:foo")
        verify(L.notifKey(notif({ desktopEntry: "", app: "foo" })) !== L.notifKey(notif({ desktopEntry: "", app: "bar" })))
    }

    function test_history_allowed() {
        verify(L.historyAllowed(notif(), allOn))
        verify(!L.historyAllowed(notif(), Object.assign({}, allOn, { save: false })))
        verify(!L.historyAllowed(notif(), Object.assign({}, allOn, { apps: false })))
        verify(!L.historyAllowed(notif(), Object.assign({}, allOn, { off: ["org.telegram.desktop"] })))
        verify(!L.historyAllowed(notif({ desktopEntry: "" }), Object.assign({}, allOn, { others: false })))
    }

    function test_history_add() {
        const one = L.historyAdd([], notif(), 1000, 7)
        compare(one.length, 1)
        compare(one[0].origin, "")
        compare(L.historyAdd([], notif({ origin: "web.whatsapp.com" }), 1000, 7)[0].origin, "web.whatsapp.com")
        compare(one[0].key, "org.telegram.desktop")
        compare(one[0].time, 1000)
        compare(one[0].seen, false)
        const two = L.historyAdd(one, notif({ title: "Budi" }), 2000, 7)
        compare(two.length, 2)
        compare(two[0].title, "Budi")
    }

    function test_history_ids_unique_at_cap() {
        let items = []
        for (let i = 0; i < L.HISTORY_MAX; i++)
            items.push({ id: "old-" + i, key: "k", time: 1000, seen: false })
        items = L.historyAdd(items, notif({ title: "a" }), 2000, 7)
        items = L.historyAdd(items, notif({ title: "b" }), 2000, 7)
        verify(items[0].id !== items[1].id)
    }

    function test_history_add_replace() {
        let items = L.historyAdd([], notif({ body: "a" }), 1000, 7)
        items = L.historyAdd(items, notif({ body: "b" }), 2000, 7)
        items = L.historyAdd(items, notif({ replaces: 5, body: "edited" }), 3000, 7)
        compare(items.length, 2)
        compare(items[0].body, "edited")
        compare(items[0].time, 3000)
        compare(items[1].body, "a")
        const fresh = L.historyAdd([], notif({ replaces: 5 }), 1000, 7)
        compare(fresh.length, 1)
    }

    function test_history_prune() {
        const day = 86400000
        const now = 100 * day
        const rows = [{ id: "a", time: now - 6 * day }, { id: "b", time: now - 8 * day }]
        compare(L.historyPrune(rows, now, 7).map(r => r.id), ["a"])
        const many = []
        for (let i = 0; i < 205; i++)
            many.push({ id: "r" + i, time: now - i })
        const kept = L.historyPrune(many, now, 7)
        compare(kept.length, 200)
        compare(kept[0].id, "r0")
    }

    function test_new_count() {
        const rows = [{ time: 4000, seen: false }, { time: 3000, seen: true }, { time: 1000, seen: false }]
        compare(L.newCount(rows, 2000), 1)
        verify(L.isNewItem(rows[0], 2000))
        verify(!L.isNewItem(rows[1], 2000))
    }

    function test_history_groups() {
        let items = L.historyAdd([], notif(), 1000, 7)
        items = L.historyAdd(items, notif({ app: "Discord", desktopEntry: "discord" }), 2000, 7)
        items = L.historyAdd(items, notif(), 3000, 7)
        const groups = L.historyGroups(items)
        compare(groups.map(g => g.app), ["Telegram", "Discord"])
        compare(groups[0].rows.map(r => r.time), [3000, 1000])
        compare(groups[0].icon, "telegram")
    }

    function test_time_ago() {
        const now = new Date(2026, 9, 25, 15, 42).getTime()
        compare(L.ago(now - 30000, now), "now")
        compare(L.ago(now - 3 * 60000, now), "3 min")
        compare(L.ago(now - 2 * 3600000, now), "2 h")
        compare(L.ago(new Date(2026, 9, 24, 23, 0).getTime(), now), "Yesterday")
        compare(L.ago(new Date(2026, 9, 23, 9, 0).getTime(), now), "23 Oct")
    }

    function test_parse_known_apps() {
        compare(L.parseKnownApps("not json"), [])
        compare(L.parseKnownApps('[{"key":"discord","name":"Discord"},{"name":"no key"}]').length, 1)
    }

    function test_remember_app() {
        const apps = L.rememberApp([], notif())
        compare(apps, [{ key: "org.telegram.desktop", name: "Telegram", icon: "telegram", kind: "apps" }])
        compare(L.rememberApp(apps, notif()).length, 1)
        verify(L.rememberApp(apps, notif({ desktopEntry: "" })) === apps)
    }

    function test_full_screen_allowed() {
        const f = { levels: true, jobs: true, privacy: false, devices: true, power: false, allNotifications: false, urgent: ["org.telegram.desktop", "app:Steam"] }
        verify(L.fullScreenAllowed({ kind: "volume" }, f))
        verify(L.fullScreenAllowed({ kind: "brightness" }, f))
        verify(L.fullScreenAllowed({ kind: "capslock" }, f))
        verify(L.fullScreenAllowed({ kind: "numlock" }, f))
        verify(!L.fullScreenAllowed({ kind: "privacy" }, f))
        verify(!L.fullScreenAllowed({ kind: "power" }, f))
        verify(L.fullScreenAllowed({ kind: "color" }, f))
        verify(L.fullScreenAllowed({ kind: "notification", desktopEntry: "org.telegram.desktop", app: "Telegram", urgency: 1 }, f))
        verify(L.fullScreenAllowed({ kind: "notification", desktopEntry: "", app: "Steam", urgency: 1 }, f))
        verify(!L.fullScreenAllowed({ kind: "notification", desktopEntry: "discord", app: "Discord", urgency: 1 }, f))
        verify(L.fullScreenAllowed({ kind: "notification", desktopEntry: "discord", app: "Discord", urgency: 2 }, f))
        verify(L.fullScreenAllowed({ kind: "notification", desktopEntry: "discord", app: "Discord" }, Object.assign({}, f, { allNotifications: true })))
    }

    function test_new_apps() {
        compare(L.newApps([], ["Zoom"]), ["Zoom"])
        compare(L.newApps(["Zoom"], ["Zoom", "OBS"]), ["OBS"])
        compare(L.newApps(["Zoom", "OBS"], ["Zoom"]), [])
        compare(L.newApps(["Zoom"], ["Zoom"]), [])
    }

    function test_privacy_alert_size() {
        compare(L.alertSize("privacy", 32, 12), { w: 330, h: 32, r: 12 })
    }

    // WCAG contrast ratio, for checking the theme stays readable.
    function contrast(a, b) {
        const lum = c => {
            const ch = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
            const q = Qt.color(c)
            return 0.2126 * ch(q.r) + 0.7152 * ch(q.g) + 0.0722 * ch(q.b)
        }
        const x = lum(a), y = lum(b)
        return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)
    }

    function test_theme_colors() {
        const roles = ["window", "windowText", "text", "placeholderText", "mid", "base", "alternateBase", "button", "dark", "brightText"]
        for (const light of [false, true]) {
            const t = L.themeColors(light)
            for (const r of roles)
                verify(t[r] !== undefined, r)
            // Body text and secondary text stay readable on the background and on panels.
            for (const bg of [t.window, t.base, t.alternateBase]) {
                verify(contrast(t.windowText, bg) >= 7, "windowText on " + bg)
                verify(contrast(t.text, bg) >= 7, "text on " + bg)
                verify(contrast(t.placeholderText, bg) >= 3.5, "placeholderText on " + bg + " (light " + light + ")")
                verify(contrast(t.brightText, bg) >= 4.5, "brightText on " + bg)
            }
        }
        // The dark theme keeps the island's original look.
        compare(L.themeColors(false).window, "#000000")
        compare(L.themeColors(false).brightText, "#e8e2d0")
    }

    function test_island_opacity() {
        compare(L.islandOpacity(-1, false), 100)
        compare(L.islandOpacity(-1, true), 78)
        compare(L.islandOpacity(55, true), 55)
        compare(L.islandOpacity(55, false), 55)
        compare(L.islandOpacity(5, false), 20)
        compare(L.islandOpacity(300, false), 100)
    }

    function test_custom_colours_stay_readable() {
        // A spread of hues and lightnesses, including awkward mid-tones.
        const samples = ["#000000", "#ffffff", "#808080", "#767676", "#ff0000", "#00ff00", "#0000ff", "#ffff00", "#ff375f",
                         "#0b1f33", "#1e1033", "#fff4dc", "#30d158", "#5e5ce6", "#ff9f0a", "#3a3a3c", "#c7c7cc", "#008080"]
        for (const c of samples) {
            const t = L.themeColors(false, c)
            verify(L.contrastRatio(t.windowText, t.window) >= 4.5, "windowText on " + c)
            verify(L.contrastRatio(t.windowText, t.base) >= 4.5, "windowText on base of " + c)
            verify(L.contrastRatio(t.text, t.window) >= 3.5, "text on " + c)
            verify(L.contrastRatio(t.placeholderText, t.window) >= 2.5, "placeholderText on " + c)
            compare(Qt.color(t.window), Qt.color(c))
        }
        compare(L.wantsDarkText("#fff4dc"), true)
        compare(L.wantsDarkText("#0b1f33"), false)
    }

    function test_bar_height() {
        for (let i = 0; i < 4; ++i) {
            compare(L.barHeight(0, i, 0), 3)
            verify(L.barHeight(1, i, 0) <= 14)
            verify(L.barHeight(1, i, 0) > 8)
            // Out-of-range levels are clamped.
            compare(L.barHeight(-1, i, 0), 3)
            compare(L.barHeight(5, i, 1), L.barHeight(1, i, 1))
        }
        // Louder is taller; bars differ from each other.
        verify(L.barHeight(0.8, 1, 0) > L.barHeight(0.2, 1, 0))
        verify(L.barHeight(0.8, 0, 0) !== L.barHeight(0.8, 3, 0))
        // The sway moves a bar over time.
        verify(L.barHeight(0.8, 2, 0) !== L.barHeight(0.8, 2, 1.5))
    }

    function test_parse_lrc() {
        const lines = L.parseLrc("[ar:CG5]\n[00:12.50]Second\n[00:03.2]First\n\n[01:00.00][02:00.00]Chorus\nno time here\n[00:20.123]")
        compare(lines.length, 5)
        compare(lines[0], { ms: 3200, text: "First" })
        compare(lines[1], { ms: 12500, text: "Second" })
        compare(lines[2], { ms: 20123, text: "" })
        compare(lines[3], { ms: 60000, text: "Chorus" })
        compare(lines[4], { ms: 120000, text: "Chorus" })
        compare(L.parseLrc("").length, 0)
        compare(L.parseLrc(null).length, 0)
    }

    function test_lyric_line() {
        const lines = [{ ms: 1000 }, { ms: 5000 }, { ms: 9000 }]
        compare(L.lyricLine(lines, 0), -1)
        compare(L.lyricLine(lines, 1000), 0)
        compare(L.lyricLine(lines, 4999), 0)
        compare(L.lyricLine(lines, 5000), 1)
        compare(L.lyricLine(lines, 99999), 2)
        compare(L.lyricLine([], 5000), -1)
    }

    function test_lyric_text_at() {
        const lines = [{ ms: 1000, text: "One" }, { ms: 5000, text: "" }, { ms: 9000, text: "Three" }]
        // Nothing sung yet.
        compare(L.lyricTextAt(lines, 0), "")
        compare(L.lyricTextAt(lines, 1000), "One")
        // A line without words keeps the one before it.
        compare(L.lyricTextAt(lines, 6000), "One")
        compare(L.lyricTextAt(lines, 9000), "Three")
        compare(L.lyricTextAt([], 5000), "")
        compare(L.lyricTextAt(null, 5000), "")
    }

    function test_parse_ttml() {
        const ttml = '<tt><head/><body><div>'
            + '<p begin="1:02.500"><span begin="1:02.500" end="1:03.000">Good</span><span begin="1:03.000" end="1:03.400">bye</span> <span begin="1:03.400" end="1:04">you &amp; me</span>'
            + '<span ttm:role="x-bg"><span begin="1:04" end="1:05">(ooh)</span></span></p>'
            + '<p begin="70.0">Just a line</p></div></body></tt>'
        const lines = L.parseTtml(ttml)
        compare(lines.length, 2)
        compare(lines[0].ms, 62500)
        compare(lines[0].text, "Goodbye you & me")
        compare(lines[0].words.length, 3)
        compare(lines[0].words[1].end, 63400)
        compare(lines[1].text, "Just a line")
        verify(!lines[1].words)
        compare(L.parseTtml(""), [])
    }

    function test_parse_qrc() {
        const raw = '<Lyric_1 LyricContent="[ti:X]\n[0,2740]Song(0,100) (100,100)-(200,100) (300,100)Artist(400,100)\n'
            + '[2740,500]Lyrics(2740,66) (2806,66)by(2872,66)：(2938,66)Someone(3004,66)\n'
            + '[5000,2000]Hello (5000,500)there(5600,700)"/>'
        const lines = L.parseQrc(raw)
        compare(lines.length, 1)
        compare(lines[0].ms, 5000)
        compare(lines[0].text, "Hello there")
        compare(lines[0].words[1].ms, 5600)
        // Lines timed only by line still come through.
        compare(L.parseQrc("[00:01.00]Plain")[0].text, "Plain")
    }

    function test_parse_qrc_keeps_brackets_and_later_colons() {
        const lines = L.parseQrc("[5000,2000]Hello (5000,500)(yeah)(5600,700)\n[8000,500]she said：(8000,200)go(8200,300)")
        compare(lines.length, 2)
        compare(lines[0].text, "Hello (yeah)")
        compare(lines[1].text, "she said：go")
    }

    function test_pick_lrc_red() {
        const hits = [
            { isrc: "USAT21705440", title: "Finesse (Remix) [feat. Cardi B]", artist: "Bruno Mars", duration: 217.3 },
            { isrc: "USAT21602960", title: "Finesse", artist: "Bruno Mars", duration: 191.0 },
            { isrc: "bad", title: "Finesse", artist: "Bruno Mars", duration: 191.0 }
        ]
        compare(L.pickLrcRed(hits, "Bruno Mars", "Finesse", 191000000), "USAT21602960")
        compare(L.pickLrcRed(hits, "Someone Else", "Finesse", 191000000), "")
        compare(L.pickLrcRed([], "Bruno Mars", "Finesse", 191000000), "")
    }

    function test_lyric_motion() {
        const lines = [{ ms: 1000, text: "a" }, { ms: 5000, text: "b" }]
        compare(L.lyricFocus(lines, 0), -1)
        // Half-way through its step, 10 ms after the line starts.
        compare(L.lyricFocus(lines, 1010), -0.5)
        compare(L.lyricFocus(lines, 3000), 0)
        compare(L.lyricFocus(lines, 9000), 1)
        const w = { ms: 1000, end: 2000 }
        compare(L.wordSweep(500, w), 0)
        compare(L.wordSweep(1500, w), 0.5)
        compare(L.wordRise(500, w), 0)
        compare(L.wordRise(1600, w), 1)
        compare(L.wordRise(2600, w), 0)
        compare(L.focusScale(0), 1.1)
        compare(L.focusScale(-2), 1)
        compare(L.litAlpha(0), 1)
        verify(L.unlitAlpha(3) < L.unlitAlpha(1))
        compare(L.chainDelayMs(5, 2, 3), 285)
        compare(L.chainDelayMs(20, 2, 3), 570)
        verify(L.lyricChains(2, 3))
        verify(!L.lyricChains(-1, 0))
        verify(!L.lyricChains(2, 10))
    }

    function test_lyrics_urls() {
        compare(L.lyricsGetUrl("Maroon 5", "Girls Like You", "Red Pill Blues", 235400000),
                "https://lrclib.net/api/get?artist_name=Maroon%205&track_name=Girls%20Like%20You&album_name=Red%20Pill%20Blues&duration=235")
        compare(L.lyricsGetUrl("CG5", "Dancin'", "", 0), "https://lrclib.net/api/get?artist_name=CG5&track_name=Dancin'")
        compare(L.lyricsSearchUrl("CG5", "Dancin (Official Video)"), "https://lrclib.net/api/search?artist_name=CG5&track_name=Dancin")
    }

    function test_pick_lyrics() {
        const synced = { artistName: "CG5", trackName: "Dancin’", duration: 198, syncedLyrics: "[00:01.00]x", plainLyrics: "x" }
        const plain = { artistName: "CG5", trackName: "Dancin'", duration: 196, syncedLyrics: null, plainLyrics: "x" }
        const far = { artistName: "CG5", trackName: "Dancin", duration: 260, syncedLyrics: "[00:01.00]x" }
        const other = { artistName: "Somebody", trackName: "Dancin", duration: 198, syncedLyrics: "[00:01.00]x" }
        const empty = { artistName: "CG5", trackName: "Dancin", duration: 198 }
        compare(L.pickLyrics([plain, synced], "CG5", "Dancin'", 197000000), synced)
        compare(L.pickLyrics([plain, far], "CG5", "Dancin'", 197000000), plain)
        compare(L.pickLyrics([far, other, empty], "CG5", "Dancin'", 197000000), null)
        // Unknown length: duration isn't checked.
        compare(L.pickLyrics([far], "CG5", "Dancin'", 0), far)
        compare(L.pickLyrics(undefined, "CG5", "Dancin'", 0), null)
    }

    function test_distinct_players() {
        const multiplexer = { objectName: "brave.instance1", identity: "Brave", tag: "mux" }
        const brave = { objectName: "brave.instance1", identity: "Brave", tag: "real" }
        const ctld = { objectName: "playerctld", identity: "Brave" }
        const spotify = { objectName: "spotify", identity: "Spotify" }
        const list = L.distinctPlayers([multiplexer, brave, ctld, spotify])
        compare(list.length, 2)
        compare(list[0].tag, "real")
        compare(list[1].identity, "Spotify")
        compare(L.distinctPlayers([]).length, 0)
        compare(L.distinctPlayers(undefined).length, 0)
    }

    function test_pomodoro_message() {
        compare(L.pomodoroMessage("work", "break", 5), { title: "Time for a break", body: "5 minutes" })
        compare(L.pomodoroMessage("work", "longBreak", 15), { title: "Time for a break", body: "A long break: 15 minutes" })
        compare(L.pomodoroMessage("break", "work", 25), { title: "Back to focus", body: "25 minutes of focus" })
    }

    function test_bluetooth_summary() {
        compare(L.bluetoothSummary([]), { badge: "", label: "Bluetooth" })
        compare(L.bluetoothSummary(undefined), { badge: "", label: "Bluetooth" })
        compare(L.bluetoothSummary([{ name: "Mouse", battery: -1 }]), { badge: "", label: "Bluetooth · Mouse" })
        compare(L.bluetoothSummary([{ name: "Earbuds", battery: 80 }, { name: "Mouse", battery: 35 }]),
                { badge: "35", label: "Bluetooth · Earbuds 80%, Mouse 35%" })
        compare(L.lowDevice([{ name: "A", battery: 14 }, { name: "B", battery: 9 }, { name: "C", battery: -1 }]).name, "B")
        compare(L.lowDevice([{ name: "A", battery: 50 }]), null)
    }

    function test_holidays() {
        compare(L.holidayCountry("auto", "en_IN"), "indian")
        compare(L.holidayCountry("auto", "en_GB.UTF-8"), "uk")
        compare(L.holidayCountry("auto", "C"), "")
        compare(L.holidayCountry("", "en_IN"), "")
        compare(L.holidayCountry("usa", "en_IN"), "usa")
        compare(L.holidayLabel("indian"), "India")
        compare(L.holidayUrl("indian"), "https://calendar.google.com/calendar/ical/en.indian%23holiday%40group.v.calendar.google.com/public/basic.ics")
        compare(L.holidayUrl(""), "")
        const evs = [{ title: "Diwali", note: "Public holiday", start: new Date(2026, 10, 8) }, { title: "Karva Chauth", note: "Observance", start: new Date(2026, 9, 29) }]
        const all = L.holidayEvents(evs, true)
        compare(all.length, 2)
        compare(all[0].publicHoliday, true)
        compare(all[1].publicHoliday, false)
        verify(all.every(e => e.holiday))
        compare(L.holidayEvents(evs, false).map(e => e.title), ["Diwali"])
        const merged = L.mergeEvents(all, [{ title: "Standup", start: new Date(2026, 9, 30, 9) }])
        compare(merged.map(e => e.title), ["Karva Chauth", "Standup", "Diwali"])
    }

    function test_closed_line_height() {
        // The system's unless one is set, and never too high for the pill.
        compare(L.closedLine(0, 17.69, 29), 17.69)
        compare(L.closedLine(22, 17.69, 29), 22)
        compare(L.closedLine(40, 17.69, 29), 25)
        compare(L.closedLine(0, 30, 24), 20)
        compare(L.closedLine(3, 17.69, 29), L.LINE_MIN)
        compare(L.closedChip(17.69, 29), 19)
        compare(L.closedChip(17.69, 30), 18)
        compare(L.closedChip(19, 29), 19)
        for (let h = 24; h <= 48; h++) {
            for (let line = L.LINE_MIN; line <= L.lineMax(h); line += 0.5) {
                const chip = L.closedChip(line, h)
                // As high as the line or a pixel more, with the same whole number of pixels above and below.
                verify(chip >= line && chip < line + 2, line + " on " + h + " gave " + chip)
                compare((h - chip) % 2, 0, line + " on " + h)
                verify((h - chip) / 2 >= 2, line + " on " + h)
            }
            for (const size of [5, 7.4, 10, 13])
                compare((h - L.closedFit(size, h)) % 2, 0, size + " on " + h)
        }
        compare(L.lineHeightNote(18, 30), "Icons, buttons and the battery ring are 18 px, with 6 px above and below.")
        compare(L.lineHeightNote(17.69, 29), "Icons, buttons and the battery ring are 19 px, with 5 px above and below."
                + " That's 1 px more than the text's line, to stay centred in the island's 29 px.")
    }

    function test_ends_of_the_pill() {
        // 12 px at each end, then what's there and a gap; the chips are always at the right one.
        compare(L.idleEnds(60, 30, 0, 14), { left: 12 + 60 + 14, right: 12 + 30 + 14 })
        compare(L.idleEnds(0, 0, 20, 14), { left: 12, right: 12 + 20 })
        compare(L.idleEnds(0, 30, 20, 14), { left: 12, right: 12 + 20 + 30 + 14 })
        const ends = L.idleEnds(60, 30, 0, 14)
        compare(L.idleRoom(40, ends, 14, true), 86 + 40 + 56)
        // With nothing in the middle, one gap between the ends is enough.
        compare(L.idleRoom(0, ends, 14, true), 86 + 56 - 14)
        compare(L.idleRoom(0, L.idleEnds(60, 0, 0, 14), 14, false), 98)
        compare(L.middleX(300, 40, 80, 40), 130)
        // Moved off the middle by whichever end is longer, only as far as it has to be.
        compare(L.middleX(300, 40, 150, 40), 150)
        compare(L.middleX(300, 40, 20, 150), 110)
        compare(L.middleX(100, 40, 50, 40), 50)
    }

    function test_idle_sides() {
        // Half the usual width, unless an end needs more.
        compare(L.idleSides(280, 40, 100, 60), { left: 140, right: 140 })
        compare(L.idleSides(280, 40, 100, 160), { left: 140, right: 180 })
        compare(L.idleSides(100, 40.5, 90, 60), { left: 111, right: 81 })
        compare(L.CENTERING.map(c => c.key), ["island", "middle", "both"])
    }

    function test_player_icon() {
        const zen = { iconName: "zen-icon", desktopEntry: "zen" }
        compare(L.playerIcon(zen, "file:///site.png"), "file:///site.png")
        compare(L.playerIcon(zen, ""), "zen-icon")
        compare(L.playerIcon({ desktopEntry: "zen" }, ""), "zen")
        compare(L.playerIcon({}, ""), "")
        compare(L.playerIcon(null, "file:///site.png"), "")
    }

    function test_position_known() {
        // A browser before the page says how long its video is.
        compare(L.positionKnown(0, 0), false)
        // A song that hasn't started yet, and a live stream that does say where it is.
        compare(L.positionKnown(0, 200000000), true)
        compare(L.positionKnown(5000000, 0), true)
        compare(L.positionKnown(5000000, 200000000), true)
    }

    function test_note_sources() {
        const row = (service, app) => Object.assign({ desktopEntry: "e", app: app }, service === undefined ? {} : { service: service })
        compare(L.noteSources([]), [])
        // From before the island hosted them: just the app.
        compare(L.noteSources([row(undefined, "Old"), row(undefined, "Older")]), [{ desktopEntry: "e", service: "", app: "Old" }])
        compare(L.noteSources([row("a", "A"), row(undefined, "Old"), row("b", "B"), row("a", "A2")]),
                [{ desktopEntry: "e", service: "a", app: "A" }, { desktopEntry: "e", service: "b", app: "B" }])
        const n = { app: "A", desktopEntry: "e", title: "t", body: "", replaces: 0 }
        compare(L.historyAdd([], n, 1, 7)[0].service, undefined)
        compare(L.historyAdd([], Object.assign({ hostId: "1", session: "s" }, n), 1, 7)[0].service, "")
        compare(L.historyAdd([], Object.assign({ hostId: "1", session: "s", service: "svc" }, n), 1, 7)[0].service, "svc")
        compare(L.historyAdd([], n, 1, 7)[0].event, undefined)
        let kept = L.historyAdd([], Object.assign({ hostId: "1", session: "s", service: "svc", event: "one" }, n), 1, 7)
        compare(kept[0].event, "one")
        compare([{ configurable: true }, { configurable: false, desktopEntry: "e" }, { desktopEntry: "e" }, { service: "s" }, { desktopEntry: "", service: "" }, {}].map(L.noteConfigurable),
                [true, false, true, true, false, false])
        compare(L.historyAdd([], Object.assign({ hostId: "1", session: "s", configurable: true }, n), 1, 7)[0].configurable, true)
        compare(L.historyAdd([], Object.assign({ hostId: "1", session: "s" }, n), 1, 7)[0].configurable, false)
        compare(L.historyAdd([], n, 1, 7)[0].configurable, undefined)
        // An update can be of another kind.
        kept = L.historyAdd(kept, Object.assign({ hostId: "1", session: "s", service: "svc", event: "two" }, n, { replaces: 1 }), 2, 7)
        compare(kept.map(r => r.event), ["two"])

        compare(["bell", "", undefined, "Old-Sound.ogg", "file:///a/my%20ring.oga", "/a/b.c.wav", "file:///a/100%.ogg"].map(L.soundLabel),
                ["bell", "No sound chosen", "No sound chosen", "Old-Sound", "my ring", "b.c", "100%"])
    }

    function test_hosted_notifications() {
        compare(L.noteBody('<?xml version="1.0"?><html>a <b>b</b></html>\n'), "a <b>b</b>")
        compare(L.noteBody(undefined), "")
        compare(["/org/kde/notificationmanager/jobs/JobView_12", ":1.5 /x/JobView_3", "x", ""].map(L.jobId), ["12", "3", "", ""])

        // An update is known by its own id, even between others from the same app, but only in the same run.
        const n = (hostId, title, replaces, session) => ({ app: "A", desktopEntry: "a", icon: "", title: title, body: "", replaces: replaces, hostId: hostId, session: session || "s1" })
        let items = L.historyAdd([], n("1", "one", 0), 1000, 7)
        items = L.historyAdd(items, n("2", "two", 0), 2000, 7)
        items = L.historyAdd(items, n("1", "one again", 1), 3000, 7)
        compare(items.map(r => r.title), ["one again", "two"])
        items = L.historyAdd(items, n("1", "next run", 1, "s2"), 4000, 7)
        compare(items.map(r => r.title), ["next run", "one again", "two"])

        const live = { "1": { id: "1" } }
        compare(L.liveNote(items[0], live, "s2"), live["1"])
        compare(L.liveNote(items[1], live, "s2"), null)
        compare(L.liveNote(items[2], live, "s1"), null)
        compare(L.liveNote({ title: "from before" }, live, ""), null)
        compare(L.liveNote({ hostId: "", session: "" }, { "": {} }, ""), null)

        for (const state of ["off", "ready", "active"])
            compare(L.hostTrouble(true, state) && state !== "off", false, state)
        for (const state of ["waiting", "lost", "failed"]) {
            verify(L.hostTrouble(true, state), state)
            verify(!L.hostTrouble(false, state), state)
            verify(L.hostText(true, state).includes("Let Plasma host them") || L.hostText(true, state).includes("let Plasma host them"), state)
        }
        compare(L.hostText(true, "active"), "The island hosts them.")
        verify(L.hostText(false, "off").startsWith("Plasma hosts them"))
    }

    function test_power_profile() {
        compare(L.profileName("power-saver"), "Power Save")
        compare(L.profileName("balanced"), "Balanced")
        compare(L.profileName("performance"), "Performance")
        compare(L.profileName("custom"), "custom")
        compare(L.batteryIcon(81, false, "power-saver"), "battery-080-profile-powersave")
        compare(L.batteryIcon(81, false, "balanced"), "battery-080")
        compare(L.batteryIcon(81, true, "balanced"), "battery-080-charging")
        compare(L.batteryIcon(100, true, "performance"), "battery-100-charging-profile-performance")
        compare(L.batteryIcon(4, false, ""), "battery-000")
    }

    function test_island_update_text() {
        const t = (state, changes, blocked) => L.islandUpdateText(true, state, changes || [], blocked || "", "abc1234")
        verify(L.islandUpdateText(false, "", [], "", "").includes("source folder"))
        const s = (state, changes, blocked) => L.islandUpdateShort(true, state, changes || [], blocked || "", "abc1234")
        compare(L.islandUpdateShort(false, "", [], "", ""), "can't check")
        // New notifications show with the glances and overrides that stay, not a moment's flash.
        compare(L.glanceShown("notifications", { kind: "clock" }, ["notifications"], true), true)
        compare(L.glanceShown("notifications", { kind: "event" }, ["notifications"], true), true)
        compare(L.glanceShown("notifications", { kind: "activity" }, ["notifications"], true), false)
        compare(L.glanceShown("notifications", { kind: "desktopSwitch" }, ["notifications"], true), false)
        compare(L.timerLength(25 * 60000), "25 min")
        compare(L.timerLength(90 * 60000), "1 h 30 min")
        compare(L.timerLength(45000), "45 s")
        compare(L.timerLength(150000), "2 min 30 s")
        compare(L.timerLength(0), "0 s")
        compare(L.timerDoneMessage("Tea", 300000), { title: "Timer done", body: "Tea · 5 min" })
        compare(L.timerDoneMessage("", 300000), { title: "Timer done", body: "5 min" })
        compare(s(""), "abc1234")
        compare(s("checking"), "checking…")
        compare(s("current"), "up to date")
        compare(s("available", ["a"]), "1 new change")
        compare(s("available", ["a", "b"]), "2 new changes")
        compare(s("available", ["a"], "changes"), "1 new change")
        compare(L.islandChangeLines(["a", "b"]), ["• a", "• b"])
        compare(L.islandChangeLines(["1", "2", "3", "4", "5", "6", "7"]).slice(-1), ["and 2 more"])
        compare(L.islandUpdateIssue(true, "current", ""), "")
        compare(L.islandUpdateIssue(true, "available", ""), "")
        verify(L.islandUpdateIssue(true, "available", "diverged").includes("merge or rebase"))
        verify(L.islandUpdateIssue(true, "failed", "").includes("Couldn't check"))
        verify(L.islandUpdateIssue(false, "", "").includes("source folder"))
        compare(s("updating"), "updating…")
        compare(s("failed"), "couldn't check")
        compare(t(""), "Installed version: abc1234")
        compare(t("checking"), "")
        compare(t("current"), "Up to date (abc1234)")
        verify(t("failed").startsWith("Couldn't"))
        verify(t("updating").includes("terminal"))
        verify(t("noTerminal").startsWith("No terminal was found."))
        compare(t("available", ["One"]), "1 new change:\n• One")
        compare(t("available", ["1", "2", "3", "4", "5", "6", "7"]), "7 new changes:\n• 1\n• 2\n• 3\n• 4\n• 5\nand 2 more")
        verify(t("available", ["One"], "changes").endsWith("commit or stash the changes in the source folder, then check again."))
    }

    function test_terminal_choices() {
        const both = [{ key: "alacritty", label: "Alacritty" }, { key: "foot", label: "foot" }]
        const labels = (installed, chosen) => L.terminalChoices(installed, chosen).map(c => c.label)
        compare(labels(both, ""), ["Automatic (Alacritty)", "Alacritty", "foot"])
        compare(labels(both, "foot"), ["Automatic (Alacritty)", "Alacritty", "foot"])
        compare(labels(both, "konsole"), ["Automatic (Alacritty)", "Alacritty", "foot", "konsole (not found)"])
        compare(L.terminalChoices(both, "konsole")[3].key, "konsole")
        compare(labels([], ""), ["Automatic (none found)"])
        verify(L.terminalText(both, "foot").startsWith("For updates"))
        verify(L.terminalText(both, "konsole").includes("Alacritty is used"))
        verify(L.terminalText([], "konsole").startsWith("No terminal was found."))
    }

    function test_battery_tooltip() {
        compare(L.batteryTooltip(82, "Charging", 80), "82% · Charging · 1 h 20 min until full")
        compare(L.batteryTooltip(82, "Charging", -1), "82% · Charging")
        compare(L.batteryTooltip(45, "Discharging", 125), "45% · 2 h 5 min left")
        compare(L.batteryTooltip(45, "Discharging", 40), "45% · 40 min left")
        compare(L.batteryTooltip(45, "Discharging", 120), "45% · 2 h left")
        compare(L.batteryTooltip(45, "Discharging", -1), "45% · On battery")
        compare(L.batteryTooltip(100, "Full", -1), "100% · Fully charged")
        compare(L.batteryTooltip(100, "Not charging", -1), "100% · Fully charged")
        compare(L.batteryTooltip(80, "Not charging", -1), "80% · Plugged in, not charging")
        // A single battery needs no list.
        compare(L.batteryTooltip(45, "Discharging", 40, [{ percent: 45, state: "Discharging", minutes: 40 }]), "45% · 40 min left")
    }

    function test_battery_tooltip_lists_each_battery() {
        const b = (percent, state, minutes) => ({ percent: percent, state: state, minutes: minutes })
        compare(L.batteryTooltip(84, "Discharging", 325, [b(100, "Full", -1), b(77, "Discharging", 218)]),
                "Total: 84% · 5 h 25 min left\nBattery 1: 100% · Fully charged\nBattery 2: 77% · 3 h 38 min left")
        compare(L.batteryTooltip(50, "Charging", 120, [b(50, "Not charging", -1), b(50, "Charging", 80)]),
                "Total: 50% · Charging · 2 h until full\nBattery 1: 50% · Waiting to charge\nBattery 2: 50% · Charging · 1 h 20 min until full")
        compare(L.batteryTooltip(30, "Discharging", 60, [b(5, "Unknown", -1), b(40, "Discharging", 55)]),
                "Total: 30% · 1 h left\nBattery 1: 5% · Not in use\nBattery 2: 40% · 55 min left")
        compare(L.batteryTooltip(87, "Not charging", -1, [b(100, "Full", -1), b(80, "Not charging", -1)]),
                "Total: 87% · Plugged in, not charging\nBattery 1: 100% · Fully charged\nBattery 2: 80% · Plugged in, not charging")
    }

    function test_pill_menu() {
        const plain = L.pillMenu({ dnd: false }).map(r => r.key)
        compare(plain, ["dnd-hour", "timers", "settings"])
        const flipped = L.pillMenu({ dnd: true }).map(r => r.key)
        compare(flipped, ["dnd-off", "timers", "settings"])
        compare(L.pillMenu({}).find(r => r.key === "timers").minutes, [5, 10, 25])
    }

    function test_scroll_amount() {
        // A mouse wheel or classic scrolling: up is more.
        compare(L.scrollAmount(120, false), 120)
        // Natural scrolling: Qt reports the content's direction, so fingers down arrive as +120.
        compare(L.scrollAmount(120, true), -120)
        compare(L.scrollAmount(-120, true), 120)
    }

    function test_muted_after() {
        compare(L.mutedAfter(0, false, false), true)
        compare(L.mutedAfter(0, true, true), true)
        compare(L.mutedAfter(3276, true, true), false)
        compare(L.mutedAfter(3276, true, false), true)
        compare(L.mutedAfter(3276, false, false), false)
    }

    function test_volume_after_steps() {
        compare(L.volumeAfterSteps(32768, 1, 65536), 36045)
        compare(L.volumeAfterSteps(32768, -2, 65536), 26214)
        compare(L.volumeAfterSteps(64000, 3, 65536), 65536)
        compare(L.volumeAfterSteps(1000, -1, 65536), 0)
        // Above 100% (Plasma's raised maximum): scrolling up never pulls it down to 100%.
        compare(L.volumeAfterSteps(85196, 1, 65536), 85196)
        compare(L.volumeAfterSteps(85196, -1, 65536), 81919)
    }

    function test_timer_step_minutes() {
        compare(L.timerStepMinutes(300000, 2), 2)
        compare(L.timerStepMinutes(300000, -1), -1)
        // 5 min left: at most 4 can come off, leaving 1.
        compare(L.timerStepMinutes(300000, -9), -4)
        compare(L.timerStepMinutes(90000, -1), 0)
        compare(L.timerStepMinutes(30000, -1), 0)
    }

    function test_held_art() {
        // A cover is taken as soon as it comes.
        let h = L.heldArt(null, { key: "a", url: "file:///a.jpg" })
        compare(h.url, "file:///a.jpg")
        // The browser takes it away mid-song: keep it.
        h = L.heldArt(h, { key: "a", url: "" })
        compare(h.url, "file:///a.jpg")
        // Skipped to a song with no cover yet: don't show the old one.
        h = L.heldArt(h, { key: "b", url: "" })
        compare(h.url, "")
        // Its cover arrives later.
        h = L.heldArt(h, { key: "b", url: "file:///b.jpg" })
        compare(h.url, "file:///b.jpg")
    }

    function test_cover_search_url() {
        compare(L.coverSearchUrl("CG5", "Dancin’ (Official Video)"),
                "https://itunes.apple.com/search?media=music&entity=song&limit=10&term=CG5%20Dancin%E2%80%99")
    }

    function test_pick_cover() {
        const art = "https://x/Cover.jpg/100x100bb.jpg"
        const big = "https://x/Cover.jpg/600x600bb.jpg"
        // Curly and straight apostrophes match; the 600 px version is used.
        compare(L.pickCover([{ artistName: "CG5", trackName: "Dancin'", artworkUrl100: art }], "CG5", "Dancin’"), big)
        // Remix and edit tags are ignored on both sides.
        compare(L.pickCover([{ artistName: "OMI", trackName: "Cheerleader (Felix Jaehn Remix) [Radio Edit]", artworkUrl100: art }],
                            "OMI", "Cheerleader (Felix Jaehn Remix) (Radio Edit)"), big)
        // A featured artist on iTunes still matches.
        compare(L.pickCover([{ artistName: "Maroon 5 & Cardi B", trackName: "Girls Like You", artworkUrl100: art }], "Maroon 5", "Girls Like You"), big)
        // The first result that matches wins over earlier ones that don't.
        compare(L.pickCover([{ artistName: "CG5", trackName: "Other Song", artworkUrl100: "https://x/o/100x100bb.jpg" },
                             { artistName: "CG5", trackName: "Dancin'", artworkUrl100: art }], "CG5", "Dancin'"), big)
        // Same artist, different song, or different artist: no cover rather than a wrong one.
        compare(L.pickCover([{ artistName: "CG5", trackName: "Other Song", artworkUrl100: art }], "CG5", "Dancin'"), "")
        compare(L.pickCover([{ artistName: "Somebody", trackName: "Dancin'", artworkUrl100: art }], "CG5", "Dancin'"), "")
        compare(L.pickCover([], "CG5", "Dancin'"), "")
        compare(L.pickCover(undefined, "CG5", "Dancin'"), "")
        compare(L.pickCover([{ artistName: "CG5", trackName: "Dancin'", artworkUrl100: art }], "", "Dancin'"), "")
    }
}
