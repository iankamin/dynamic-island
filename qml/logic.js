.pragma library

// Same values as PlaybackStatus.Status in org.kde.plasma.private.mpris.
var Status = { Unknown: 0, Stopped: 1, Playing: 2, Paused: 3 }

// Quick links are kept as JSON text in the config; a bad value means no links.
function parseLinks(json) {
    try {
        const list = JSON.parse(json || "[]")
        return Array.isArray(list) ? list.filter(l => l && l.url) : []
    } catch (e) {
        return []
    }
}

// What the user typed into an address: a folder path, ~/path, or a site with or without https://.
function linkUrl(input, homeUrl) {
    const s = String(input).trim()
    if (s.startsWith("~/"))
        return homeUrl.replace(/\/$/, "") + s.substring(1)
    if (s.startsWith("/"))
        return "file://" + s
    return /^[a-z][a-z0-9+.-]*:/i.test(s) ? s : "https://" + s
}

// A short name for a link nobody named: the folder's name or the site without www.
function linkName(url) {
    if (url.startsWith("file://"))
        return decodeURIComponent(url.replace(/\/$/, "").split("/").pop()) || "/"
    const host = url.replace(/^[a-z][a-z0-9+.-]*:\/\//i, "").split(/[/?#]/)[0]
    return host.replace(/^www\./, "")
}

// Newest first, no repeats.
function pushColor(list, hex, max) {
    return [hex].concat(list.filter(c => c !== hex)).slice(0, max || 12)
}

function colorFormats(hex) {
    const n = parseInt(hex.substring(1), 16)
    const r = (n >> 16) & 255, g = (n >> 8) & 255, b = n & 255
    const max = Math.max(r, g, b) / 255, min = Math.min(r, g, b) / 255
    const l = (max + min) / 2
    const d = max - min
    let h = 0
    if (d > 0) {
        const rr = r / 255, gg = g / 255, bb = b / 255
        h = max === rr ? ((gg - bb) / d) % 6 : max === gg ? (bb - rr) / d + 2 : (rr - gg) / d + 4
        h = Math.round(h * 60 + 360) % 360
    }
    const s = d === 0 ? 0 : d / (1 - Math.abs(2 * l - 1))
    return {
        hex: hex.toUpperCase(),
        rgb: "rgb(" + r + ", " + g + ", " + b + ")",
        hsl: "hsl(" + h + ", " + Math.round(s * 100) + "%, " + Math.round(l * 100) + "%)"
    }
}

// MPRIS LoopStatus / ShuffleStatus as Plasma's model numbers them.
var Loop = { Unknown: 0, None: 1, Playlist: 2, Track: 3 }
var Shuffle = { Unknown: 0, Off: 1, On: 2 }

// Repeat button cycles off → all → one, like most players.
function nextLoop(status) {
    return status === Loop.None ? Loop.Playlist : status === Loop.Playlist ? Loop.Track : Loop.None
}

var PAUSE_TIMEOUT_MS = 300000

// The players to choose between in the Music tab. Plasma's list repeats the active player (its
// "multiplexer" row comes first, with the same name) and may hold playerctld, which mirrors
// another player; each real player is kept once, as its own (last) row.
function distinctPlayers(players) {
    const byName = new Map()
    for (const p of players || []) {
        const name = p.objectName || p.identity || ""
        if (!name || name === "playerctld" || name.indexOf("playerctld.") === 0)
            continue
        byName.set(name, p)
    }
    return Array.from(byName.values())
}

// The cover to show for the current song. Browsers (Plasma's browser integration) often send a
// skipped-to song with no cover, and can take a cover away again moments after sending it, so a
// cover is kept until the song changes. A new song never inherits the previous song's cover.
// held: { key, url } from the last call; now: { key, url } as the player reports it.
function heldArt(held, now) {
    if (now.url)
        return { key: now.key, url: now.url }
    if (held && held.key === now.key)
        return held
    return { key: now.key, url: "" }
}

// Words without punctuation, so "Dancin’" and "Dancin'" compare equal. Letters of any script stay;
// QML's JavaScript has no \p{L}, so punctuation is named by range: ASCII, Latin-1, General and CJK punctuation.
function coverWords(s) {
    return String(s || "").toLowerCase()
        .replace(/['\u2018\u2019\u02bc]/g, "")
        .replace(/[\u0000-\u002f\u003a-\u0040\u005b-\u0060\u007b-\u00bf\u2000-\u206f\u3000-\u303f]+/g, " ")
        .replace(/\s+/g, " ").trim()
}

// A title without a browser tab's "| YouTube Music" suffix, as shown on screen.
function displayTitle(title) {
    return String(title || "").replace(/\s*[|-]\s*(YouTube Music|YouTube)\s*$/i, "")
}

// The title to search for: also without "(Official Video)", "[Radio Edit]" and the like.
function searchTitle(title) {
    return displayTitle(title).replace(/\s*[(\[][^)\]]*[)\]]/g, "").trim()
}

function coverBaseTitle(title) {
    return coverWords(searchTitle(title))
}

// iTunes search for a song that came without a cover. Only the artist and title are sent.
function coverSearchUrl(artist, title) {
    const term = (String(artist || "") + " " + searchTitle(title)).trim()
    return "https://itunes.apple.com/search?media=music&entity=song&limit=10&term=" + encodeURIComponent(term)
}

// The cover of the first result with the same artist and title, at 600 px; "" if none matches.
// A wrong cover is worse than none, so a result from the right artist but another song is skipped.
function pickCover(results, artist, title) {
    const a = coverWords(artist)
    const t = coverBaseTitle(title)
    if (!a || !t)
        return ""
    for (const r of results || []) {
        const ra = coverWords(r.artistName)
        if (!ra || !(ra.includes(a) || a.includes(ra)))
            continue
        if (coverBaseTitle(r.trackName) !== t || !r.artworkUrl100)
            continue
        return String(r.artworkUrl100).replace(/\/\d+x\d+bb\./, "/600x600bb.")
    }
    return ""
}

function pickPlayer(entries, nowMs, timeoutMs) {
    if (timeoutMs === undefined)
        timeoutMs = PAUSE_TIMEOUT_MS
    var best = -1
    var bestPaused = -1
    for (var i = 0; i < entries.length; ++i) {
        var e = entries[i]
        if (!e.title)
            continue
        if (e.status === Status.Playing) {
            if (best < 0 || e.playingSinceMs > entries[best].playingSinceMs)
                best = i
        } else if (e.status === Status.Paused && nowMs - e.pausedSinceMs < timeoutMs) {
            if (bestPaused < 0 || e.pausedSinceMs > entries[bestPaused].pausedSinceMs)
                bestPaused = i
        }
    }
    return best >= 0 ? best : bestPaused
}

function islandState(hasPlayer, hovered, open, hasAlert, menu, tour) {
    if (open)
        return "open"
    if (tour)
        return "tour"
    if (menu)
        return "menu"
    if (hasAlert)
        return "alert"
    if (!hasPlayer)
        return "idle"
    return hovered ? "peek" : "compact"
}

// What stands in for a cover: the icon of the website it's playing from, or the app's.
function playerIcon(player, siteIcon) {
    return player ? siteIcon || player.iconName || player.desktopEntry || "" : ""
}

// Whether a position read from a player can be right. Until a page says how long its video is,
// browsers give no length and stay at 0, however far it has played.
function positionKnown(position, length) {
    return position > 0 || length > 0
}

function formatTime(us) {
    var total = Math.floor(us / 1000000)
    if (!(total > 0))
        return "0:00"
    var h = Math.floor(total / 3600)
    var m = Math.floor(total / 60) % 60
    var s = String(total % 60).padStart(2, "0")
    return h > 0 ? h + ":" + String(m).padStart(2, "0") + ":" + s : m + ":" + s
}

// Whole weeks from the Sunday on or before the 1st, only as many as the month needs.
function monthGrid(year, month0) {
    const first = new Date(year, month0, 1)
    const start = new Date(year, month0, 1 - first.getDay())
    const cells = []
    const days = new Date(year, month0 + 1, 0).getDate()
    const count = Math.ceil((first.getDay() + days) / 7) * 7
    for (let i = 0; i < count; ++i) {
        const d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i)
        cells.push({ y: d.getFullYear(), m: d.getMonth(), d: d.getDate(), inMonth: d.getMonth() === month0 })
    }
    return cells
}

// The left column of Up next: start time, or "All day".
function eventWhen(ev) {
    if (ev.allDay)
        return "All day"
    const start = new Date(ev.start)
    return String(start.getHours()).padStart(2, "0") + ":" + String(start.getMinutes()).padStart(2, "0")
}

// The battery ring's tooltip: "82% · Charging · 1 h 20 min until full", "45% · 2 h 5 min left",
// "100% · Fully charged". state is the battery's sysfs status; minutes -1 when unknown.
// With more than one battery ({percent, state, minutes} each), that line is their total and each
// battery gets its own line below. One waiting its turn isn't "plugged in" or "on battery" itself.
function batteryTooltip(percent, state, minutes, batteries) {
    if (batteries && batteries.length > 1) {
        const lines = batteries.map((b, i) => {
            const waiting = b.state !== "Full" && b.state !== "Charging" && b.state !== "Discharging" && b.percent < 100
            const line = waiting && state === "Discharging" ? b.percent + "% · Not in use"
                       : waiting && state === "Charging" ? b.percent + "% · Waiting to charge"
                       : batteryTooltip(b.percent, b.state, b.minutes)
            return "Battery " + (i + 1) + ": " + line
        })
        return ["Total: " + batteryTooltip(percent, state, minutes)].concat(lines).join("\n")
    }
    const time = batteryTime(minutes)
    const parts = [percent + "%"]
    if (state === "Full" || (state !== "Discharging" && percent >= 100))
        parts.push("Fully charged")
    else if (state === "Charging")
        parts.push(time ? "Charging · " + time + " until full" : "Charging")
    else if (state === "Not charging")
        parts.push("Plugged in, not charging")
    else if (state === "Discharging")
        parts.push(time ? time + " left" : "On battery")
    return parts.join(" · ")
}

// How long until full or empty: "1 h 20 min", "45 min", or "" when unknown (-1).
function batteryTime(minutes) {
    if (!(minutes >= 0))
        return ""
    return minutes >= 60 ? Math.floor(minutes / 60) + " h" + (minutes % 60 ? " " + (minutes % 60) + " min" : "") : minutes + " min"
}

// At this charge or less, on battery, the battery is low. plugged: the charger is in.
var BATTERY_LOW = 15
function isBatteryLow(percent, plugged) {
    return percent >= 0 && percent <= BATTERY_LOW && !plugged
}

// What the plugged-in glance says beside the charge. state is the battery's sysfs status.
function pluggedText(percent, state) {
    if (state === "Full" || percent >= 100)
        return "full"
    if (state === "Charging")
        return "charging"
    if (state === "Not charging")
        return "not charging"
    return "plugged in"
}

// A power profile's name, as in Plasma's battery widget.
function profileName(key) {
    return { "power-saver": "Power Save", "balanced": "Balanced", "performance": "Performance" }[key] || key
}

// Breeze's battery icon for a charge level, with a leaf (power save) or rocket (performance) in
// the lower right corner. Balanced is the standard profile, so it gets the plain battery.
function batteryIcon(percent, charging, profile) {
    const level = Math.max(0, Math.min(100, Math.round(percent / 10) * 10))
    const symbol = { "power-saver": "-profile-powersave", "performance": "-profile-performance" }[profile] || ""
    return "battery-" + String(level).padStart(3, "0") + (charging ? "-charging" : "") + symbol
}

// The line under Settings → General's update button; the arguments are IslandUpdater's properties.
// The island's repository, linked from Settings → General.
var REPO_URL = "https://github.com/iankamin/dynamic-island"

var NO_TERMINAL = "No terminal was found."
// The island's own new version: its count in the glance, and what stands in its way on the Updates page.
var SELF_UPDATE_COLOR = "#ffd60a"
var INSTALL_TERMINAL = "Install one, such as Konsole or Alacritty."

// The choices in Settings. installed is Terminals' list; its first is what automatic uses. A chosen
// one that's gone stays in the list, so it's clear why another opens.
function terminalChoices(installed, chosen) {
    const auto = { key: "", label: installed.length ? "Automatic (" + installed[0].label + ")" : "Automatic (none found)" }
    const gone = chosen && !installed.some(t => t.key === chosen) ? [{ key: chosen, label: chosen + " (not found)" }] : []
    return [auto].concat(installed, gone)
}

function terminalText(installed, chosen) {
    if (!installed.length)
        return NO_TERMINAL + " " + INSTALL_TERMINAL
    if (chosen && !installed.some(t => t.key === chosen))
        return "It wasn't found, so " + installed[0].label + " is used for now."
    return "For updates, and for switching who hosts notifications. Terminals installed as Flatpaks aren't listed, as updates may not work in them."
}

// The island's own update in a few words, for its row on the Updates page.
function islandUpdateShort(supported, state, changes, blocked, version) {
    if (!supported)
        return "can't check"
    switch (state) {
    case "": return version
    case "checking": return "checking…"
    case "current": return "up to date"
    case "updating": return "updating…"
    case "noTerminal": return "didn't start"
    case "failed": return "couldn't check"
    case "available": return changes.length === 1 ? "1 new change" : changes.length + " new changes"
    default: return ""
    }
}

// What the new commits say, as a list: the first five, then how many more.
function islandChangeLines(changes) {
    const shown = changes.slice(0, 5).map(c => "• " + c)
    if (changes.length > 5)
        shown.push("and " + (changes.length - 5) + " more")
    return shown
}

// What stands in the way of checking or updating, and what to do about it; "" when nothing does.
function islandUpdateIssue(supported, state, blocked) {
    if (!supported)
        return "This needs Git and the source folder the island was built in."
    if (state === "failed")
        return "Couldn't check or start the update. Try again in a moment."
    if (state === "noTerminal")
        return NO_TERMINAL + " " + INSTALL_TERMINAL
    if (state !== "available" || !blocked)
        return ""
    const why = { branch: "To update, switch the source folder to the main branch, then check again.",
                  changes: "To update, commit or stash the changes in the source folder, then check again.",
                  diverged: "To update, merge or rebase main in the source folder, then check again." }
    return why[blocked] || "The source folder can't be updated."
}

function islandUpdateText(supported, state, changes, blocked, version) {
    const issue = islandUpdateIssue(supported, state, blocked)
    if (!supported || state === "failed" || state === "noTerminal")
        return issue
    switch (state) {
    case "": return "Installed version: " + version
    case "current": return "Up to date (" + version + ")"
    case "updating": return "Updating in a terminal. The island restarts when it's done."
    case "available": break
    default: return ""
    }
    const shown = islandChangeLines(changes)
    if (issue)
        shown.push(issue)
    return [changes.length === 1 ? "1 new change:" : changes.length + " new changes:"].concat(shown).join("\n")
}

// Countries with a public holiday calendar from Google, and the region code that picks each
// one automatically from the system's language setting (en_IN -> India).
var HOLIDAY_COUNTRIES = [
    { key: "indian", label: "India", region: "IN" }, { key: "usa", label: "United States", region: "US" },
    { key: "uk", label: "United Kingdom", region: "GB" }, { key: "canadian", label: "Canada", region: "CA" },
    { key: "australian", label: "Australia", region: "AU" }, { key: "new_zealand", label: "New Zealand", region: "NZ" },
    { key: "irish", label: "Ireland", region: "IE" }, { key: "german", label: "Germany", region: "DE" },
    { key: "french", label: "France", region: "FR" }, { key: "japanese", label: "Japan", region: "JP" },
    { key: "china", label: "China", region: "CN" }, { key: "singapore", label: "Singapore", region: "SG" },
    { key: "malaysia", label: "Malaysia", region: "MY" }, { key: "indonesian", label: "Indonesia", region: "ID" },
    { key: "philippines", label: "Philippines", region: "PH" }, { key: "ae", label: "United Arab Emirates", region: "AE" },
    { key: "pk", label: "Pakistan", region: "PK" }, { key: "bd", label: "Bangladesh", region: "BD" },
    { key: "lk", label: "Sri Lanka", region: "LK" }, { key: "np", label: "Nepal", region: "NP" },
    { key: "sa", label: "South Africa", region: "ZA" }
]

// The holiday calendar to show: pref is a country key, "" for none, or "auto" to go by the
// locale name (like "en_IN").
function holidayCountry(pref, localeName) {
    if (pref !== "auto")
        return pref || ""
    const region = String(localeName || "").split(/[_.@-]/)[1] || ""
    const c = HOLIDAY_COUNTRIES.find(x => x.region === region.toUpperCase())
    return c ? c.key : ""
}

function holidayLabel(key) {
    const c = HOLIDAY_COUNTRIES.find(x => x.key === key)
    return c ? c.label : ""
}

// Google's public iCal feed of a country's holidays and observances.
function holidayUrl(key) {
    return key ? "https://calendar.google.com/calendar/ical/en." + key + "%23holiday%40group.v.calendar.google.com/public/basic.ics" : ""
}

// Holiday-calendar events tagged as such; observances (festivals, religious days) only when wanted.
function holidayEvents(events, observances) {
    const out = []
    for (const e of events || []) {
        const isPublic = e.note === "Public holiday"
        if (!isPublic && !observances)
            continue
        out.push(Object.assign({}, e, { holiday: true, publicHoliday: isPublic, link: "" }))
    }
    return out
}

// Two event lists as one, in start order.
function mergeEvents(a, b) {
    return (a || []).concat(b || []).sort((x, y) => new Date(x.start) - new Date(y.start))
}

var WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

// "Today", "Tomorrow", "Yesterday", or "Thu 12 Nov" for any other day.
function dayName(date, now) {
    const d = new Date(date)
    const days = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(now.getFullYear(), now.getMonth(), now.getDate())) / 86400000)
    if (days === 0)
        return "Today"
    if (days === 1)
        return "Tomorrow"
    if (days === -1)
        return "Yesterday"
    return WEEKDAYS[d.getDay()] + " " + d.getDate() + " " + MONTHS[d.getMonth()]
}

// "Today · 45 min"; without the day (a picked day's list has it in its heading) just "45 min".
function eventDetail(ev, now, withoutDay) {
    const start = new Date(ev.start)
    const day = dayName(start, now)
    if (ev.allDay)
        return withoutDay ? "All day" : day
    const mins = Math.round((new Date(ev.end) - start) / 60000)
    const h = Math.floor(mins / 60)
    const m = mins % 60
    const length = h > 0 ? h + " h" + (m > 0 ? " " + m + " min" : "") : m + " min"
    return withoutDay ? length : day + " · " + length
}

// Countdowns round up, so 4:59.9 still reads 5:00 and 0:00 only shows at the end.
function countdownText(ms) {
    return formatTime(Math.ceil(ms / 1000) * 1000000)
}

// Touchpads send many small wheel deltas; step once per 120 units (one mouse notch).
// Speaker volume after scrolling over the pill: 5% per step, between silent and 100%
// (or the current volume, if Plasma's raised maximum already put it above 100%).
// normal is the device's 100% (PulseAudio's PA_VOLUME_NORM, 65536).
function volumeAfterSteps(volume, steps, normal) {
    return Math.round(Math.max(0, Math.min(Math.max(normal, volume), volume + steps * normal * 0.05)))
}

// Minutes to add when scrolling over the timer; taking time off never leaves less than a minute.
function timerStepMinutes(remainingMs, steps) {
    if (steps >= 0)
        return steps
    const most = Math.floor((remainingMs - 60000) / 60000)
    return -Math.min(-steps, Math.max(0, most))
}

// A vertical scroll as "up is more", whatever the touchpad's setting: with natural scrolling
// (inverted) Qt reports the content's direction, so moving fingers down reads as up.
function scrollAmount(angleDeltaY, inverted) {
    return inverted ? -angleDeltaY : angleDeltaY
}

// Whether a device is muted after its volume is set: reaching 0 mutes (so the keyboard's mute
// light comes on, like Plasma's own volume control), turning it up from muted unmutes.
function mutedAfter(volume, wasMuted, raised) {
    if (volume <= 0)
        return true
    return raised ? false : wasMuted
}

function wheelSteps(accum, delta) {
    const total = accum + delta
    const steps = total > 0 ? Math.floor(total / 120) : Math.ceil(total / 120)
    return { steps: steps, accum: total - steps * 120 }
}

// Things currently going on, in the order the closed pill cycles through them.
function activities(hasPlayer, timerActive, hasJobs) {
    const list = []
    if (hasPlayer)
        list.push("music")
    if (timerActive)
        list.push("timer")
    if (hasJobs)
        list.push("jobs")
    return list
}

// A name for a calendar link that leaves out its secret part.
function calendarLabel(url) {
    const m = /^https?:\/\/([^/]+)(\/.*)?$/.exec(url)
    if (!m)
        return "Calendar"
    const google = /\/ical\/([^/]+)\//.exec(m[2] || "")
    return google ? decodeURIComponent(google[1]) : m[1]
}

// QSettings reads a one-item list back as a plain string, and a longer one as a QStringList.
function toList(value) {
    if (!value)
        return []
    return typeof value === "string" ? [value] : Array.from(value)
}

// What the idle pill shows. The overrides the user chose take the whole row, in Settings' order:
// a switch of Activity or virtual desktop, an event starting within 30 minutes, low battery on the
// laptop or a Bluetooth device, each output's volume while more than one is playing, charging,
// plugged in, the next task. Otherwise it's the clock: the glances the user chose, plus the pending
// update count when there is one.
function idleGlance(o) {
    // A preview of the glances has no overrides, nor what's under an override put away (o.under).
    const show = o.preview || o.under ? Object.assign({}, o.show, { activityChange: false, desktopChange: false, events: false, batteryLow: false, deviceLow: false,
                                                         volumes: false, batteryCharging: false, batteryPlugged: false, todo: false })
                           : o.show
    // Just after switching Activity, for a moment: the desktops on the left and the Activity on the right.
    if (show.activityChange && o.activityChanged && o.activity && o.activity.name)
        return { kind: "activity", title: o.activity.name, showDesktops: !!o.desktops && o.desktops.length > 1 }
    // Just after switching virtual desktop, when that's on: with the pager among the glances, the
    // glances themselves, in place of any other override, so it can be seen; without it, the
    // desktops alone, in the middle.
    const desktopSwitch = !!show.desktopChange && !!o.desktopChanged && !!o.desktops && o.desktops.length > 1
    if (desktopSwitch && !show.desktops)
        return { kind: "desktopSwitch" }
    const override = desktopSwitch ? null : overrideGlance(show, o)
    if (override)
        return override
    const showTime = !!show.time
    const showWeather = !!show.weather && !isNaN(o.temperature)
    const showBattery = !!show.battery && o.battery >= 0
    const showActivity = !!show.activity && !!o.activity && !!o.activity.name
    // Like Plasma's pager, a single desktop shows nothing.
    const showDesktops = !!show.desktops && !!o.desktops && o.desktops.length > 1
    if (!showTime && !showWeather && !showBattery && !showActivity && !showDesktops)
        return { kind: "none" }
    const time = clockText(o.now)
    const updates = show.updates && o.updates > 0 ? o.updates : 0
    // The island's own new version counts with the AUR's: it too is built from source.
    const selfUpdate = !!show.updates && !!o.selfUpdate
    const aurUpdates = (show.updates && o.aurUpdates > 0 ? o.aurUpdates : 0) + (selfUpdate ? 1 : 0)
    // A low battery only puts a "!" in the ring; the battery glances above can take the row instead.
    return { kind: "clock", time: time, showTime: showTime, showWeather: showWeather, showBattery: showBattery,
             lowBattery: showBattery && isBatteryLow(o.battery, o.charging), updates: updates, aurUpdates: aurUpdates,
             selfUpdate: selfUpdate, showActivity: showActivity, showDesktops: showDesktops }
}

// The override the user chose that applies now, in Settings' order after the switches, or null.
function overrideGlance(show, o) {
    const ev = o.event
    if (show.events && ev && !ev.allDay) {
        const start = new Date(ev.start)
        const mins = Math.ceil((start - o.now) / 60000)
        if (new Date(ev.end) > o.now && mins <= 30)
            return { kind: "event", title: ev.title, detail: mins <= 0 ? "now" : "in " + mins + " min", link: ev.link || "" }
    }
    if (show.batteryLow && isBatteryLow(o.battery, o.charging))
        return { kind: "batteryLow", title: o.battery + "%", detail: "plug in", icon: "battery-010" }
    const low = lowDevice(o.devices)
    if (show.deviceLow && low)
        return { kind: "deviceLow", title: low.name, detail: low.battery + "%", icon: low.icon || "bluetooth" }
    // Downloads, copies, extractions and documents being printed: the one going on, or how many.
    const jobs = o.jobs
    if (show.jobsOverride && jobs && jobs.count > 0) {
        const one = jobs.count === 1 ? jobs.shown[0] : null
        return { kind: "jobs", title: one ? jobName(one) : jobs.count + " jobs",
                 detail: one ? (one.title === "Printing" && one.indeterminate && one.printState !== "processing" ? jobVerb(one).split(" ")[0] : jobProgress(one))
                             : jobs.percent >= 0 ? jobs.percent + "%" : "",
                 icon: one && one.title === "Printing" ? "printer-symbolic" : "download-symbolic", percent: jobs.percent }
    }
    // One output's volume is nothing special; several at once are easy to lose track of.
    if (show.volumes && o.volumes && o.volumes.length > 1)
        return { kind: "volumes", count: o.volumes.length }
    // charging only means plugged in: a battery held at a charge limit isn't charging.
    if (show.batteryCharging && o.battery >= 0 && o.battery < 100 && o.charging && o.batteryState === "Charging") {
        const time = batteryTime(o.batteryMinutes)
        return { kind: "batteryCharging", title: o.battery + "%", detail: time ? time + " until full" : "charging", icon: batteryIcon(o.battery, true) }
    }
    if (show.batteryPlugged && o.battery >= 0 && o.charging)
        return { kind: "batteryPlugged", title: o.battery + "%", detail: pluggedText(o.battery, o.batteryState), icon: batteryIcon(o.battery, true) }
    if (show.todo !== false && o.todo && o.todo.text)
        return { kind: "todo", id: o.todo.id, title: o.todo.text, detail: "" }
    return null
}

// The idle pill's pager: at most this many desktops, with this gap between their pills.
// Everything on the closed pill shares one line height: the system font's, or the one set in
// Settings (wanted, 0 for the system's). At least 2 px stay free above and below.
var LINE_MIN = 12
function lineMax(height) {
    return height - 4
}
function closedLine(wanted, system, height) {
    return Math.max(LINE_MIN, Math.min(lineMax(height), wanted > 0 ? wanted : system))
}
// A whole size, odd or even like the pill's height, so the same space is left above and below:
// 18 px on a 29 px pill would have 6 above and 5 below.
function closedFit(size, height) {
    const odd = height % 2
    return odd + 2 * Math.round((size - odd) / 2)
}
// The height of icons, buttons and the battery ring: the line's, with a pixel more where centring
// needs it. Never less, so the text always fits.
function closedChip(line, height) {
    const whole = Math.ceil(line - 0.05)
    return whole + (height - whole) % 2
}
// What Settings says about a line height on a pill this high.
function lineHeightNote(line, height) {
    const chip = closedChip(line, height)
    return "Icons, buttons and the battery ring are " + chip + " px, with " + (height - chip) / 2 + " px above and below."
        + (chip !== Math.round(line) ? " That's 1 px more than the text's line, to stay centred in the island's " + height + " px." : "")
}

var PAGER_MAX = 9
var PAGER_GAP = 4

// The desktops the pager shows: all of them, or with a lot of them the ones around the current one.
function pagerDesktops(desktops) {
    const all = Array.from(desktops || [])
    if (all.length <= PAGER_MAX)
        return all
    const at = Math.max(0, all.findIndex(d => d.current))
    const from = Math.max(0, Math.min(all.length - PAGER_MAX, at - Math.floor(PAGER_MAX / 2)))
    return all.slice(from, from + PAGER_MAX)
}

// A pill fits its number: two digits need a little more room.
function pagerPillWidth(number, scale) {
    return Math.round((number < 10 ? 20 : 26) * (scale || 1))
}

function pagerWidth(desktops, scale) {
    return desktops.reduce((w, d) => w + pagerPillWidth(d.number, scale), 0) + Math.max(0, desktops.length - 1) * PAGER_GAP
}

// What the Updates tab says beside a heading; count is -1 before the first answer.
function updatesText(count) {
    return count < 0 ? "not checked yet" : count === 0 ? "up to date" : count === 1 ? "1 update" : count + " updates"
}

// Whether a build file skips a download's checksum: "skips", "ok", or "failed" for anything that
// isn't one, like the sign-in page Arch's GitLab gives for a missing file.
// The PKGBUILD for AUR packages: it's what runs, and the .SRCINFO beside it may say something else.
// Without running it there's no telling which download a SKIP is for, so any counts.
function pkgbuildChecksums(text) {
    if (!/^\s*pkg(name|base)=/m.test(text || ""))
        return "failed"
    const code = text.split("\n").filter(line => !/^\s*#/.test(line)).join("\n")
    return /(^|[\s(='"])SKIP($|[\s)'"])/m.test(code) ? "skips" : "ok"
}

// The .SRCINFO for official packages, which lists each kind of checksum in the same order as the
// downloads. One kind is enough. A signature's own checksum is always skipped, so it doesn't count.
function srcinfoChecksums(text) {
    if (!/^pkgbase = /m.test(text || ""))
        return "failed"
    const sources = {}, sums = {}
    for (const line of text.split("\n")) {
        const m = /^\s*(source|(?:md5|sha1|sha224|sha256|sha384|sha512|b2|ck)sums)(_\w+)? = (.+?)\s*$/.exec(line)
        if (!m)
            continue
        const arch = m[2] || ""
        if (m[1] === "source") {
            sources[arch] = (sources[arch] || []).concat(m[3])
        } else {
            sums[arch] = sums[arch] || {}
            sums[arch][m[1]] = (sums[arch][m[1]] || []).concat(m[3])
        }
    }
    const skipped = (arch, i) => Object.values(sums[arch] || {}).every(kind => !kind[i] || kind[i] === "SKIP")
    const signature = source => /\.(sig|sign|asc)$/.test(source.replace(/[?#].*$/, ""))
    return Object.keys(sources).some(arch => sources[arch].some((s, i) => !signature(s) && skipped(arch, i))) ? "skips" : "ok"
}

// What the Updates tab says about that. Never nothing when it isn't known: that would look safe.
function checksumText(state) {
    return { skips: "SKIPS CHECKSUM", checking: "Checking…", failed: "CHECKSUM UNKNOWN" }[state] || ""
}




// What can stay in the middle of the screen while the island is idle.
var CENTERING = [
    { key: "island", label: "The island", hint: "The time, or whatever else is in its middle, moves over when one side needs the room." },
    { key: "middle", label: "The time, or whatever's in the middle", hint: "Each side is as wide as it needs to be, so the island itself can be off-centre." },
    { key: "both", label: "Both", hint: "Both sides are as wide as the wider one." }
]

// ── Arranging things in Settings: keys in named groups, in order. ──

// Known keys in their groups, as saved: unknown keys are dropped, a repeated one keeps its first
// place, and a key missing from every group joins its default group at the end. defaults is
// { group: [keys] }, and also says which groups there are.
function arrangement(saved, defaults) {
    const out = {}
    const seen = new Set()
    const known = new Set([].concat(...Object.values(defaults)))
    for (const group in defaults) {
        out[group] = []
        const list = saved && Array.isArray(saved[group]) ? saved[group] : []
        for (const key of list) {
            if (known.has(key) && !seen.has(key)) {
                seen.add(key)
                out[group].push(key)
            }
        }
    }
    for (const group in defaults) {
        for (const key of defaults[group]) {
            if (!seen.has(key)) {
                seen.add(key)
                out[group].push(key)
            }
        }
    }
    return out
}
// The same from the JSON text it's saved as.
function parseArrangement(text, defaults) {
    try {
        return arrangement(JSON.parse(text || "{}"), defaults)
    } catch (e) {
        return arrangement(null, defaults)
    }
}
// key moved to place `at` of group `to`, out of wherever it was.
function arrangeMove(placement, key, to, at) {
    const out = {}
    for (const group in placement)
        out[group] = (placement[group] || []).filter(k => k !== key)
    if (!out[to])
        out[to] = []
    out[to].splice(Math.max(0, Math.min(at, out[to].length)), 0, key)
    return out
}

// ── The idle island's glances, each in one of three sections. ──

var GLANCE_SECTIONS = [
    { key: "left", title: "Left Glance" },
    { key: "center", title: "Center Glance" },
    { key: "right", title: "Right Glance" }
]
// pref: its on/off switch in Prefs.idle. The pills only show while theirs is going on, and new
// notifications while there are some.
var GLANCES = [
    { key: "activity", label: "Current Activity", icon: "activities", pref: "activity" },
    { key: "desktops", label: "Virtual desktops (click one to switch to it)", icon: "virtual-desktops", pref: "desktops" },
    { key: "time", label: "Time", icon: "clock", pref: "time" },
    { key: "weather", label: "Weather", icon: "weather-few-clouds", pref: "weather" },
    { key: "updates", label: "Pending system updates", icon: "update-none", pref: "updates" },
    { key: "music", label: "Music", icon: "media-playback-start", pref: "musicPill" },
    { key: "timer", label: "Timer", icon: "chronometer", pref: "timerPill" },
    { key: "jobs", label: "Downloads, copies and extractions", icon: "download", pref: "jobsPill" },
    { key: "notifications", label: "New notifications (click to see them)", icon: "notifications", pref: "notifications" },
    { key: "battery", label: "Battery (with a ! in it at 15% or less, on battery)", icon: "battery-080", pref: "battery" }
]
var GLANCE_LAYOUT = { left: ["activity", "desktops"], center: ["time", "weather", "updates"], right: ["music", "timer", "jobs", "notifications", "battery"] }
var PILLS = ["music", "timer", "jobs"]
// There whatever the glance is, while they have something to show (going lists them).
var LIVE_GLANCES = PILLS.concat(["notifications"])
function glanceLayout(text) {
    return parseArrangement(text, GLANCE_LAYOUT)
}
// Where each one goes on the island. Without the glances the middle is the animation's (or
// empty), so pills put there go to the right end, before what's already there.
function placedGlances(layout, glancesShown) {
    if (glancesShown)
        return layout
    return { left: layout.left, center: layout.center.filter(k => !PILLS.includes(k)),
             right: layout.center.filter(k => PILLS.includes(k)).concat(layout.right) }
}
// Whether a glance takes the place of the others.
function isOverride(glance) {
    return !!glance && glance.kind !== "clock" && glance.kind !== "none"
}
// Whether one has something to show: a pill while its activity is going on, unless an override
// glance has the island; new notifications while there are some (going lists those); the others
// only on the clock glance, while the glances are shown.
function glanceShown(key, glance, going, glancesShown) {
    if (PILLS.includes(key))
        return (going || []).includes(key) && !(glancesShown && isOverride(glance))
    // Not on a moment's flash of the Activity or desktop: only with the glances or an override that stays.
    if (key === "notifications")
        return (going || []).includes(key) && !(glancesShown && !!glance && (glance.kind === "activity" || glance.kind === "desktopSwitch"))
    if (!glancesShown || !glance || glance.kind !== "clock")
        return false
    switch (key) {
    case "activity": return !!glance.showActivity
    case "desktops": return !!glance.showDesktops
    case "time": return !!glance.showTime
    case "weather": return !!glance.showWeather
    case "updates": return glance.updates > 0 || glance.aurUpdates > 0
    case "battery": return !!glance.showBattery
    }
    return false
}
// What shows in each section, in order.
function shownGlances(placed, glance, going, glancesShown) {
    const shown = keys => keys.filter(k => glanceShown(k, glance, going, glancesShown))
    return { left: shown(placed.left), center: shown(placed.center), right: shown(placed.right) }
}
// In a preview, every one that's on (enabled lists them), whether or not it has something to show.
function previewGlances(placed, enabled) {
    const on = keys => keys.filter(k => enabled.includes(k))
    return { left: on(placed.left), center: on(placed.center), right: on(placed.right) }
}
// A thin line goes between two glances side by side; the pills, the notifications chip and the
// battery ring are shapes of their own.
function glanceDivider(before, key) {
    const shape = k => LIVE_GLANCES.includes(k) || k === "battery"
    return !!before && !shape(before) && !shape(key)
}

// How far the idle island's middle row stays from each end: 12 px, plus what's at that end (0
// when nothing is) and a gap. chips are at the very right end: new notifications, the mic and camera.
function idleEnds(left, right, chips, gap) {
    return { left: 12 + (left > 0 ? left + gap : 0), right: 12 + chips + (right > 0 ? right + gap : 0) }
}
// The least width for what's in the middle (0 for nothing) between those ends. With nothing in
// the middle, things at both ends only need one gap between them.
function idleRoom(middle, ends, gap, bothEnds) {
    return Math.ceil(ends.left + middle + ends.right - (middle <= 0 && bothEnds ? gap : 0))
}

// ── The panel's pages. ──

var PAGES = [
    { key: "home", label: "Home", icon: "go-home" },
    { key: "music", label: "Music", icon: "media-playback-start" },
    { key: "timer", label: "Timer", icon: "chronometer" },
    { key: "mixer", label: "Sound Mixer", icon: "view-media-equalizer" },
    { key: "notifications", label: "Notifications", icon: "notifications" },
    { key: "todo", label: "To-Do", icon: "view-list-symbolic" },
    { key: "clipboard", label: "Clipboard", icon: "edit-paste-symbolic" },
    { key: "notes", label: "Notes", icon: "document-edit-symbolic" },
    { key: "shelf", label: "Shelf", icon: "folder-download-symbolic" },
    { key: "links", label: "Quick links", icon: "link-symbolic" },
    { key: "color", label: "Colour picker", icon: "color-picker-symbolic" },
    { key: "updates", label: "Updates", icon: "update-none" }
]
var PAGE_GROUPS = [
    { key: "bar", title: "Always in the bar" },
    { key: "menu", title: "In the ⋯ menu" }
]
var PAGE_LAYOUT = { bar: ["home", "music", "timer", "mixer", "notifications", "todo"], menu: ["clipboard", "notes", "shelf", "links", "color", "updates"] }
// Off until turned on: Updates opens from the count on the idle island.
var PAGES_OFF = ["updates"]
// How many of the ⋯ menu's pages the bar shows too: the ones used last.
var RECENT_PAGES = 2
function pageLayout(text) {
    return parseArrangement(text, PAGE_LAYOUT)
}
function pageInfo(key) {
    return PAGES.find(p => p.key === key) || { key: key, label: key, icon: "" }
}
// The tabs: the bar's pages, then the menu's last used ones (recent, most recent first), filled
// up from the menu's order, but in that order. off are left out, and so are those in absent
// (Notifications while they aren't kept). menu is everything the ⋯ menu lists.
function panelTabs(layout, off, recent, absent) {
    const on = k => !(off || []).includes(k) && !(absent || []).includes(k)
    const bar = layout.bar.filter(on)
    const menu = layout.menu.filter(on)
    const picked = (recent || []).filter(k => menu.includes(k)).slice(0, RECENT_PAGES)
    for (const k of menu)
        if (picked.length < RECENT_PAGES && !picked.includes(k))
            picked.push(k)
    return { bar: bar, recent: menu.filter(k => picked.includes(k)), menu: menu }
}
// The pages used last, most recent first, after key is opened.
function usedPage(recent, key) {
    return [key].concat((recent || []).filter(k => k !== key)).slice(0, PAGES.length)
}
// The same from the JSON it's saved as; before there was any, the one page the bar had room for.
function recentPages(text, legacy) {
    try {
        const list = JSON.parse(text || "null")
        if (Array.isArray(list))
            return list.filter(k => typeof k === "string")
    } catch (e) {
    }
    return legacy ? [legacy] : []
}

// ── Quick buttons, in the panel's top right. ──

var QUICK_BUTTONS = [
    { key: "battery", label: "Battery", icon: "battery-080" },
    { key: "volume", label: "Volume", icon: "audio-volume-high" },
    { key: "wifi", label: "Wi-Fi", icon: "network-wireless" },
    { key: "bluetooth", label: "Bluetooth", icon: "network-bluetooth" },
    { key: "dnd", label: "Do not disturb", icon: "notifications-disabled" },
    { key: "awake", label: "Keep screen awake", icon: "system-suspend-inhibited" },
    { key: "screenshot", label: "Screenshot", icon: "camera-photo-symbolic" },
    { key: "lock", label: "Lock screen", icon: "system-lock-screen-symbolic" }
]
function quickOrder(text) {
    return parseArrangement(text, { buttons: QUICK_BUTTONS.map(b => b.key) }).buttons
}

// How far the idle pill reaches to either side of the centre of what's in its middle: half its
// usual width (base), or more if what's at that end needs it.
function idleSides(base, middle, left, right) {
    return { left: Math.ceil(Math.max(base / 2, middle / 2 + left)), right: Math.ceil(Math.max(base / 2, middle / 2 + right)) }
}

// Where something goes to be in the middle of width, but left and right clear of its ends. Without
// room for both, it's clear of the left one.
function middleX(width, size, left, right) {
    return Math.max(left, Math.min((width - size) / 2, width - right - size))
}

// Each output's volume on the idle pill: its icon, a gap, and room for "100%".
var VOLUME_WIDTH = 16 + 4 + 34
var VOLUME_GAP = 8


// "Ryzen HD Audio Controller Speaker" → "Speaker": the port name when the device name ends with it.
function deviceLabel(description, portDescription) {
    return portDescription && description.endsWith(portDescription) ? portDescription : description
}

// Every output or input there is, virtual ones too (EasyEffects, loopbacks, combined outputs). Only
// left out: monitors, which record an output rather than a microphone, and PipeWire's stand-in for
// having no device at all.
function soundDevices(list) {
    return list.filter(d => !d.name.endsWith(".monitor") && d.name !== "auto_null")
}

// The outputs with an app's sound on them. Paused apps count too, unless it's only about what's playing.
function outputsInUse(outputs, apps, playingOnly) {
    return outputs.filter(o => o && apps.some(a => a && a.deviceIndex === o.index && !(playingOnly && a.corked)))
}

// The outputs whose volume matters now: the default one, then any other an app is on.
function usedOutputs(outputs, apps, defaultOutput) {
    const others = outputsInUse(outputs, apps).filter(o => !defaultOutput || o.index !== defaultOutput.index)
    return defaultOutput ? [defaultOutput].concat(others) : others
}

// The outputs a volume alert shows, at most four; the one that changed is always among them.
var VOLUME_ROWS = 4
function volumeRows(used, changed) {
    const rows = used.slice(0, VOLUME_ROWS)
    if (changed && !rows.some(o => o.index === changed.index)) {
        if (rows.length === VOLUME_ROWS)
            rows.pop()
        rows.push(changed)
    }
    return rows
}

// A device's short name.
function deviceName(d) {
    // Virtual devices have no ports.
    const port = d.ports && d.ports.length ? d.ports[d.activePortIndex] : null
    return deviceLabel(d.description, port ? port.description : "")
}

// The output picked for an app, or null while it plays on the default one.
function ownOutput(app, outputs, defaultOutput) {
    if (!defaultOutput || app.deviceIndex === defaultOutput.index)
        return null
    return outputs.find(o => o.index === app.deviceIndex) || null
}

// Whether any window (rects) covers part of the pill. Touching edges don't count.
// The time as the island shows it: 09:41.
function clockText(date) {
    return String(date.getHours()).padStart(2, "0") + ":" + String(date.getMinutes()).padStart(2, "0")
}

// Whether a point is in a rect, or within margin of it.
function pointIn(p, r, margin) {
    const m = margin || 0
    return p.x >= r.x - m && p.x < r.x + r.width + m && p.y >= r.y - m && p.y < r.y + r.height + m
}

function windowBehind(windows, pill) {
    return Array.from(windows || []).some(w => w.x < pill.x + pill.width && w.x + w.width > pill.x
                                            && w.y < pill.y + pill.height && w.y + w.height > pill.y)
}

var MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

function dayStart(ms) {
    const d = new Date(ms)
    return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
}

function shortDate(ms) {
    const d = new Date(ms)
    return d.getDate() + " " + MONTHS[d.getMonth()]
}

// Clipboard row times: "now", "9 min", "2 h", then "Yesterday" or "20 Oct".
function ago(ms, nowMs) {
    const mins = Math.floor((nowMs - ms) / 60000)
    if (mins < 1)
        return "now"
    if (mins < 60)
        return mins + " min"
    if (ms >= dayStart(nowMs))
        return Math.floor(mins / 60) + " h"
    if (ms >= dayStart(nowMs) - 86400000)
        return "Yesterday"
    return shortDate(ms)
}

function noteWhen(ms, nowMs) {
    if (ms >= dayStart(nowMs)) {
        const d = new Date(ms)
        return "Today " + String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0")
    }
    return ms >= dayStart(nowMs) - 86400000 ? "Yesterday" : shortDate(ms)
}

function clipMeta(item, nowMs) {
    const a = ago(item.time, nowMs)
    const when = a === "now" ? "just now" : a.endsWith(" min") || a.endsWith(" h") ? a + " ago" : a
    if (item.kind === "image")
        return "Image · " + item.width + " × " + item.height + " · " + when
    if (item.kind === "link")
        return "Link · " + when
    return "Text · " + item.text.length + " characters · " + when
}

// The clipboard list: pinned first, then recent, each under a header; kind is "all", "text", "link" or "image".
function clipRows(items, query, kind) {
    const q = query.toLowerCase()
    const match = items.filter(it => (kind === "all" || it.kind === kind)
        && (q === "" || (it.text || "").toLowerCase().includes(q)))
    const rows = []
    const pinned = match.filter(it => it.pinned)
    const recent = match.filter(it => !it.pinned)
    if (pinned.length)
        rows.push({ header: "Pinned" }, ...pinned)
    if (recent.length)
        rows.push({ header: "Recent" }, ...recent)
    return rows
}

// The pill's size while it shows an alert.
// The first-run tour, one card per step.
var TOUR = [
    { icon: "input-keyboard", title: "Open the panel", body: "Click the island, or press Meta+N from anywhere. Esc or Meta+N closes it." },
    { icon: "input-touchpad", title: "Music, timers and downloads", body: "Point at one's small pill to see more. Scroll for volume; middle-click plays or pauses." },
    { icon: "configure", title: "Quick menu and settings", body: "Right-click for timers, do not disturb or hiding. The gear in the panel opens Settings." }
]

// What a Pomodoro phase change says: { title, body } for the notification.
// How long a timer was set for, in words: "25 min", "1 h 30 min", "45 s", "2 min 30 s".
function timerLength(ms) {
    const total = Math.round((ms || 0) / 1000)
    const h = Math.floor(total / 3600)
    const m = Math.floor(total / 60) % 60
    const s = total % 60
    const parts = []
    if (h)
        parts.push(h + " h")
    if (m)
        parts.push(m + " min")
    if (s || parts.length === 0)
        parts.push(s + " s")
    return parts.join(" ")
}

// The notification for a timer that ran out: which one, by its name if it has one.
function timerDoneMessage(name, lengthMs) {
    return { title: "Timer done", body: (name ? name + " · " : "") + timerLength(lengthMs) }
}

function pomodoroMessage(ended, next, minutes) {
    if (next === "work")
        return { title: "Back to focus", body: minutes + " minutes of focus" }
    return { title: ended === "work" ? "Time for a break" : "Break", body: (next === "longBreak" ? "A long break: " : "") + minutes + " minutes" }
}

// A connected Bluetooth device at 15% or less (the emptiest), or null.
function lowDevice(devices) {
    let low = null
    for (const d of devices || [])
        if (d.battery >= 0 && d.battery <= BATTERY_LOW && (!low || d.battery < low.battery))
            low = d
    return low
}

// The Bluetooth quick button's badge and tooltip: { badge: "80" or "", label }.
function bluetoothSummary(devices) {
    const list = devices || []
    const withBattery = list.filter(d => d.battery >= 0)
    const shown = withBattery.length ? withBattery.reduce((a, b) => (b.battery < a.battery ? b : a)) : null
    const names = list.map(d => d.name + (d.battery >= 0 ? " " + d.battery + "%" : ""))
    return { badge: shown ? String(shown.battery) : "", label: names.length ? "Bluetooth · " + names.join(", ") : "Bluetooth" }
}

// The island's colours for each theme, as Qt palette roles.
// The island's opacity in percent. opacity < 0 means never set: islands that had the old
// see-through switch on keep its 78%, others are solid.
function islandOpacity(opacity, translucent) {
    return opacity >= 0 ? Math.max(20, Math.min(100, opacity)) : translucent ? 78 : 100
}

// Relative luminance (WCAG) of a colour, 0 (black) to 1 (white).
function luminance(c) {
    const q = Qt.color(c)
    const ch = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
    return 0.2126 * ch(q.r) + 0.7152 * ch(q.g) + 0.0722 * ch(q.b)
}

function contrastRatio(a, b) {
    const x = luminance(a), y = luminance(b)
    return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)
}

// Whether text on this background reads better dark than light.
function wantsDarkText(background) {
    return contrastRatio(background, "#000000") > contrastRatio(background, "#ffffff")
}

// The island's colours for a theme, or built around a custom background colour: its surfaces are
// shades of it, and its text is dark or light, whichever reads better on it.
function themeColors(light, custom) {
    if (custom) {
        const bg = Qt.color(custom)
        const dark = wantsDarkText(bg)
        // A softened black, unless the background is a mid-tone that needs the full contrast.
        const ink = !dark ? "#ffffff" : contrastRatio("#111113", bg) >= 4.5 ? "#111113" : "#000000"
        const toward = (c, a) => Qt.tint(bg, Qt.rgba(c, c, c, a))
        const mix = a => toward(dark ? 0 : 1, a)
        // Raised surfaces normally shade toward the text; on mid-tones, with little contrast to
        // spare, they shade away from it instead so the text on them stays readable.
        const roomy = contrastRatio(ink, bg) >= 7
        const surface = a => roomy ? mix(a) : toward(dark ? 1 : 0, a * 1.6)
        return {
            window: Qt.rgba(bg.r, bg.g, bg.b, 1), windowText: ink, text: mix(0.86), placeholderText: mix(0.68),
            mid: mix(0.55), base: surface(0.07), alternateBase: surface(0.11), button: surface(0.16), dark: surface(0.24),
            brightText: dark ? "#3d2c05" : "#f1ebd9", light: dark
        }
    }
    return light ? {
        window: "#f2f2f7", windowText: "#1c1c1e", text: "#2c2c2e", placeholderText: "#6e6e73", mid: "#8e8e93",
        base: "#ffffff", alternateBase: "#e9e9ee", button: "#dedee3", dark: "#c7c7cc", brightText: "#7a5c12"
    } : {
        window: "#000000", windowText: "#ffffff", text: "#e5e9f0", placeholderText: "#9aa3ad", mid: "#8a929c",
        base: "#141414", alternateBase: "#1c1c1c", button: "#262626", dark: "#333333", brightText: "#e8e2d0"
    }
}

// Rows of the right-click menu on the pill. s: { dnd }.
function pillMenu(s) {
    return [
        s.dnd ? { key: "dnd-off", label: "Resume notifications", icon: "notifications" }
              : { key: "dnd-hour", label: "Pause notifications for 1 hour", icon: "notifications-disabled" },
        { key: "timers", label: "Timer", icon: "chronometer", minutes: [5, 10, 25] },
        { key: "settings", label: "Settings", icon: "configure" }
    ]
}

// Height (3..14 px) of one of the pill's four level bars for a sound level of 0..1. Each bar has
// its own reach, swayed by phase so they don't move as one. Peaks are lifted (square root)
// since music rarely sits near full scale.
function barHeight(level, index, phase) {
    const reach = [0.85, 1.0, 0.92, 0.78][index % 4]
    const sway = 0.85 + 0.15 * Math.sin(phase + index * 1.7)
    const v = Math.sqrt(Math.max(0, Math.min(1, level))) * reach * sway
    return 3 + Math.round(v * 11 * 10) / 10
}

// --- Lyrics (LRCLIB, the last choice) ---

// The exact lookup: LRCLIB matches title, artist and length (within a couple of seconds).
function lyricsGetUrl(artist, title, album, lengthUs) {
    let url = "https://lrclib.net/api/get?artist_name=" + encodeURIComponent(artist || "") + "&track_name=" + encodeURIComponent(title || "")
    if (album)
        url += "&album_name=" + encodeURIComponent(album)
    if (lengthUs > 0)
        url += "&duration=" + Math.round(lengthUs / 1e6)
    return url
}

// The fallback when the exact lookup finds nothing: a looser search.
function lyricsSearchUrl(artist, title) {
    return "https://lrclib.net/api/search?artist_name=" + encodeURIComponent(artist || "") + "&track_name=" + encodeURIComponent(searchTitle(title))
}

// The best search result: same artist and title, length within 10 s when known, timed lyrics first.
function pickLyrics(results, artist, title, lengthUs) {
    const a = coverWords(artist)
    const t = coverBaseTitle(title)
    const len = lengthUs > 0 ? lengthUs / 1e6 : 0
    let best = null
    let bestScore = -1
    for (const r of results || []) {
        const ra = coverWords(r.artistName)
        if (!a || !ra || !(ra.includes(a) || a.includes(ra)) || coverBaseTitle(r.trackName) !== t)
            continue
        if (!r.syncedLyrics && !r.plainLyrics && !r.instrumental)
            continue
        const off = len > 0 && r.duration > 0 ? Math.abs(r.duration - len) : 0
        if (off > 10)
            continue
        const score = (r.syncedLyrics ? 100 : 0) + (r.plainLyrics ? 10 : 0) - off
        if (score > bestScore) {
            best = r
            bestScore = score
        }
    }
    return best
}

// "[01:02.50]Words" lines -> [{ ms, text }] by time. A line may carry several time tags;
// tags like [ar:...] and lines without a time are skipped.
function parseLrc(text) {
    const out = []
    const tag = /\[(\d+):(\d{1,2})(?:[.:](\d{1,3}))?\]/g
    for (const raw of String(text || "").split(/\r?\n/)) {
        const times = []
        let m
        let last = 0
        tag.lastIndex = 0
        while ((m = tag.exec(raw)) !== null) {
            const frac = m[3] ? Number((m[3] + "00").slice(0, 3)) : 0
            times.push(Number(m[1]) * 60000 + Number(m[2]) * 1000 + frac)
            last = tag.lastIndex
        }
        if (!times.length)
            continue
        const words = raw.slice(last).trim()
        for (const ms of times)
            out.push({ ms: ms, text: words })
    }
    return out.sort((x, y) => x.ms - y.ms)
}

// --- Word-timed lyrics (BetterLyrics, lrc.red, QQ Music), the same sources Spotifry asks ---
// Their lines are { ms, text, words: [{ ms, end, text }] }; each word keeps the space after it.

// Every lyrics source, best first, as listed in Settings; the first three are asked together.
var lyricSources = [
    { key: "betterlyrics", label: "BetterLyrics", note: "word by word" },
    { key: "lrcred", label: "lrc.red", note: "word by word" },
    { key: "qq", label: "QQ Music", note: "word by word, a big catalogue" },
    { key: "lrclib", label: "LRCLIB", note: "line by line, the last choice" }
]

function wordLyricsQuery(artist, title, lengthUs) {
    return "?s=" + encodeURIComponent(searchTitle(title)) + "&a=" + encodeURIComponent(artist || "")
        + (lengthUs > 0 ? "&d=" + Math.round(lengthUs / 1e6) : "")
}
function betterLyricsUrl(artist, title, lengthUs) {
    return "https://lyrics-api.boidu.dev/getLyrics" + wordLyricsQuery(artist, title, lengthUs)
}
function qqLyricsUrl(artist, title, lengthUs) {
    return "https://lyrics-api.boidu.dev/qq/getLyrics" + wordLyricsQuery(artist, title, lengthUs)
}
function lrcRedSearchUrl(artist, title) {
    return "https://lrc.red/search.json?q=" + encodeURIComponent(searchTitle(title) + " " + (artist || ""))
}
function lrcRedTtmlUrl(isrc) {
    return "https://lrc.red/s/" + encodeURIComponent(isrc) + ".ttml"
}

// lrc.red's search is free text: a hit counts only with the same title and artist, a real
// recording code and a length within 3 s; the nearest in length wins.
// ponytail: no check for version words (live, remix) in the title; the length check covers most.
function pickLrcRed(hits, artist, title, lengthUs) {
    const a = coverWords(artist)
    const t = coverBaseTitle(title)
    const len = lengthUs > 0 ? lengthUs / 1e6 : 0
    let best = ""
    let bestOff = Infinity
    for (const h of hits || []) {
        const ha = coverWords(h.artist)
        if (!/^[A-Z]{2}[A-Z0-9]{3}\d{7}$/.test(h.isrc || "") || coverBaseTitle(h.title) !== t)
            continue
        if (!a || !ha || !(ha.includes(a) || a.includes(ha)))
            continue
        const off = len > 0 && h.duration > 0 ? Math.abs(h.duration - len) : 0
        if (off <= 3 && off < bestOff) {
            best = h.isrc
            bestOff = off
        }
    }
    return best
}

function unescapeXml(s) {
    return String(s).replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"")
        .replace(/&apos;/g, "'").replace(/&#39;/g, "'").replace(/&amp;/g, "&")
}

// "1:02.345", "62.345" or "1:01:02.3" to ms; null when it isn't a time.
function ttmlTime(attrs, name) {
    const m = new RegExp("\\b" + name + "=\"([^\"]*)\"").exec(attrs)
    if (!m)
        return null
    let s = 0
    for (const part of m[1].split(":")) {
        const n = Number(part)
        if (isNaN(n))
            return null
        s = s * 60 + n
    }
    return Math.round(s * 1000)
}

// Apple Music's TTML (BetterLyrics, lrc.red): a <p> per line, a <span> per word or syllable
// (spans with no space between are one word). Background singing and translations are left out.
function parseTtml(ttml) {
    let body = String(ttml || "").split("<body")[1]
    if (!body)
        return []
    body = body.replace(/<span[^>]*ttm:role="x-(bg|translation|roman)[^"]*"[^>]*>(?:\s*<span[^>]*>[^<]*<\/span>)*[^<]*<\/span>/g, "")
    const out = []
    const pRe = /<p\b([^>]*)>([\s\S]*?)<\/p>/g
    let p
    while ((p = pRe.exec(body)) !== null) {
        const at = ttmlTime(p[1], "begin")
        if (at === null)
            continue
        const words = []
        const sRe = /<span\b([^>]*)>([^<]*)<\/span>(\s*)/g
        let s
        while ((s = sRe.exec(p[2])) !== null) {
            const start = ttmlTime(s[1], "begin")
            if (start === null)
                continue
            const end = ttmlTime(s[1], "end")
            words.push({ ms: start, end: end === null ? start : end, text: unescapeXml(s[2]) + (s[3] ? " " : "") })
        }
        const text = (words.length ? words.map(w => w.text).join("") : unescapeXml(p[2].replace(/<[^>]+>/g, ""))).trim()
        if (text)
            out.push(words.length ? { ms: at, text: text, words: words } : { ms: at, text: text })
    }
    return out.sort((x, y) => x.ms - y.ms)
}

// QQ Music's karaoke format inside an XML wrapper: "[lineMs,lengthMs]word(ms,length) word(...)".
// Credit lines ("Lyrics by：…") and the title line are dropped. Plain "[mm:ss.xx]" lines are
// used as they are, timed by line.
function parseQrc(raw) {
    const m = /LyricContent="([^"]*)"/.exec(String(raw || ""))
    const body = m ? unescapeXml(m[1]) : String(raw || "")
    const out = []
    for (const src of body.split(/\r?\n/)) {
        const lm = /^\[(\d+),(\d+)\](.*)$/.exec(src.trim())
        if (!lm)
            continue
        const words = []
        const re = /([\s\S]*?)\((\d+),(\d+)\)/g
        let w
        while ((w = re.exec(lm[3])) !== null)
            if (w[1])
                words.push({ ms: Number(w[2]), end: Number(w[2]) + Number(w[3]), text: w[1] })
        const text = words.map(x => x.text).join("").trim()
        // Credits ("Lyrics by：…") come before the first sung line.
        if (!text || (!out.length && text.indexOf("：") >= 0) || (lm[1] === "0" && text.indexOf(" - ") >= 0))
            continue
        out.push({ ms: Math.min(Number(lm[1]), words[0].ms), text: text, words: words })
    }
    return out.length ? out.sort((x, y) => x.ms - y.ms) : parseLrc(body)
}

// --- Lyrics motion, the numbers from Spotifry's lyrics page (LyricsMotion.kt) ---

// A line starts growing FOCUS_LEAD_MS before it's sung and takes FOCUS_MS to get there.
var LYRIC_FOCUS_LEAD_MS = 240
var LYRIC_FOCUS_MS = 500
// The page waits this long after a line starts, then moves in a chain: each lower line
// LYRIC_STAGGER_MS after the one above, at most LYRIC_CHAIN_LINES deep, over LYRIC_TRAVEL_MS.
var LYRIC_SCROLL_DELAY_MS = 100
var LYRIC_TRAVEL_MS = 860
var LYRIC_STAGGER_MS = 95
var LYRIC_CHAIN_LINES = 6

function smooth01(x) {
    const t = Math.max(0, Math.min(1, x))
    return t * t * (3 - 2 * t)
}

// Where the focus is, in lines: -1 before the first, then easing to 0, 1, 2… as each line's turn
// comes, so it never jumps and the next line has grown a little by the time it's sung.
function lyricFocus(lines, ms) {
    let c = -1
    for (const l of lines || []) {
        if (l.ms - LYRIC_FOCUS_LEAD_MS >= ms)
            break
        c += smooth01((ms - (l.ms - LYRIC_FOCUS_LEAD_MS)) / LYRIC_FOCUS_MS)
    }
    return c
}

// How far through a word the song is: 0 before it, 1 at its end.
function wordSweep(ms, w) {
    if (ms < w.ms)
        return 0
    return w.end <= w.ms ? 1 : Math.min(1, (ms - w.ms) / (w.end - w.ms))
}

// 0..1: a word lifts as it's sung, stays up and settles 500 ms after it ends.
function wordRise(ms, w) {
    if (ms < w.ms)
        return 0
    return smooth01((ms - w.ms) / 250) * (1 - smooth01((ms - Math.max(w.end, w.ms)) / 500))
}

// A line without word times lights as a whole over 300 ms.
function lineLight(ms, line) {
    return smooth01((ms - line.ms) / 300)
}

function lyricTable(d, xs, ys) {
    if (d <= xs[0])
        return ys[0]
    for (let k = 1; k < xs.length; ++k)
        if (d <= xs[k])
            return ys[k - 1] + (ys[k] - ys[k - 1]) * (d - xs[k - 1]) / (xs[k] - xs[k - 1])
    return ys[ys.length - 1]
}

// Opacity of words not yet sung, d lines from the focus (negative: behind it). Lower than
// Spotifry's, which sits on a coloured page: on the island's dark panel its values hid the sweep.
function unlitAlpha(d) {
    return d >= 0 ? lyricTable(d, [0, 1, 2, 3, 4], [0.45, 0.40, 0.34, 0.28, 0.24])
                  : lyricTable(d, [-3, -2, -1, 0], [0.24, 0.28, 0.34, 0.45])
}
// Opacity of sung words: full on the focus line, dimming as it falls behind.
function litAlpha(d) {
    return d >= 0 ? 1 : lyricTable(d, [-3, -2, -1, 0], [0.24, 0.28, 0.40, 1])
}
// The focus line is 10% bigger, easing back as the focus moves on.
function focusScale(d) {
    return 1 + 0.1 * (1 - Math.min(1, Math.abs(d)))
}

// How long line i waits before moving when the page goes from line prev to now.
function chainDelayMs(i, prev, now) {
    const behind = now >= prev ? i - prev : prev - i
    return Math.max(0, Math.min(LYRIC_CHAIN_LINES, behind)) * LYRIC_STAGGER_MS
}
// A move of one to three lines chains; the first one, a seek or a skip just jumps.
function lyricChains(prev, now) {
    const n = Math.abs(now - prev)
    return prev >= 0 && n >= 1 && n <= 3
}

// Index of the line being sung at ms: the last one that has started, or -1 before the first.
function lyricLine(lines, ms) {
    let lo = 0, hi = lines.length - 1, found = -1
    while (lo <= hi) {
        const mid = (lo + hi) >> 1
        if (lines[mid].ms <= ms) {
            found = mid
            lo = mid + 1
        } else {
            hi = mid - 1
        }
    }
    return found
}

// The words to show on the pill at ms: the line being sung, or the last one that had words
// (an instrumental gap keeps the line before it), or "" before the first words.
function lyricTextAt(lines, ms) {
    if (!lines || !lines.length)
        return ""
    for (let i = lyricLine(lines, ms); i >= 0; --i) {
        const words = String(lines[i].text || "").trim()
        if (words)
            return words
    }
    return ""
}

// a: the alert itself, for kinds whose size depends on it (a notification with buttons is taller).
function alertSize(kind, barHeight, radius, a) {
    if (kind === "notification" && a && a.buttons && a.buttons.length > 0)
        return { w: 400, h: 100, r: 24 }
    if (kind === "notification" || kind === "job")
        return { w: 400, h: 64, r: 22 }
    if (kind === "volume" && a && a.outputs && a.outputs.length > 1)
        return { w: 400, h: 12 + a.outputs.length * 26, r: 22 }
    if (kind === "device")
        return { w: 330, h: 72, r: 24 }
    if (kind === "privacy")
        return { w: 330, h: barHeight, r: radius }
    return { w: 300, h: barHeight, r: radius }
}

// Whether an alert may come in front of a full-screen app.
// f: { levels, jobs, privacy, devices, power, allNotifications, urgent: [keys] }
function fullScreenAllowed(a, f) {
    switch (a.kind) {
    case "volume":
    case "brightness":
    case "capslock":
    case "numlock": return !!f.levels
    case "job": return !!f.jobs
    case "privacy": return !!f.privacy
    case "device": return !!f.devices
    case "power": return !!f.power
    case "notification": return !!f.allNotifications || a.urgency === 2 || toList(f.urgent).includes(notifKey(a))
    default: return true
    }
}

// Apps in after that weren't in before, e.g. ones that just started recording.
function newApps(before, after) {
    return after.filter(name => !before.includes(name))
}

// Apps recording from a microphone, leaving out the island's own level meter and Plasma's.
function recordingApps(streams) {
    const names = []
    for (const s of streams) {
        if (s.virtualStream)
            continue
        const name = (s.client && s.client.name) || (s.properties && s.properties["application.name"]) || ""
        if (name && name !== "dynamic-island" && name !== "plasmashell" && !names.includes(name))
            names.push(name)
    }
    return names
}

function privacyText(mic, camera) {
    const parts = []
    if (mic.length)
        parts.push("Microphone: " + mic.join(", "))
    if (camera.length)
        parts.push("Camera: " + camera.join(", "))
    return parts.join(" · ")
}

// Jobs are the progress reports apps send to Plasma's job tracker; each update carries only what changed.
function jobMerge(job, props, nowMs) {
    const next = Object.assign({ startMs: nowMs }, job, props)
    if (next.percent !== undefined)
        next.percent = Math.max(0, Math.min(100, Number(next.percent) || 0))
    return next
}

// Local paths come in raw, so only URLs drop their query and get decoded.
function lastSegment(s) {
    let path = String(s || "")
    const url = /^[a-z]+:\/\//i.test(path)
    if (url)
        path = path.split(/[?#]/)[0]
    const last = path.replace(/\/+$/, "").split("/").pop() || ""
    try {
        return url ? decodeURIComponent(last) : last
    } catch (e) {
        return last
    }
}

// An extraction's destination is a folder, so it is named after its archive instead.
// The number at the end of a job's path (".../JobView_3"), which Plasma knows it by.
function jobId(key) {
    const end = /_(\d+)$/.exec(key)
    // A document being printed, from CUPS, kept apart from the file jobs' numbers.
    if (end && String(key).startsWith(PRINT_KEY))
        return "print-" + end[1]
    return end ? end[1] : ""
}

// Documents being printed (PrintJobs) among the jobs: their key in JobsModel, and what it shows.
var PRINT_KEY = "cups /print_"
function printJobProps(j) {
    const known = j.pages > 0 && j.sheets >= 0
    // Without a total from CUPS or the printer there's no percentage, only the page it's on.
    return { title: "Printing", descriptionValue2: j.title || "Document", printer: j.printer || "", printState: j.state || "pending",
             sheets: j.sheets, pages: j.pages, percent: known ? j.sheets / j.pages * 100 : undefined, indeterminate: !known }
}
// Their pause (hold), resume (release) and cancel, as the pill's job rows take them.
function printControls(jobs) {
    const out = {}
    for (const j of jobs || [])
        out["print-" + j.id] = { canPause: j.state !== "stopped", paused: j.state === "held", canCancel: true }
    return out
}

function jobName(job) {
    // A document's name can have slashes in it.
    if (job.title === "Printing")
        return job.descriptionValue2 || "Document"
    const first = job.title === "Extracting Files" ? [job.descriptionValue1, job.descriptionValue2] : [job.descriptionValue2, job.descriptionValue1]
    return lastSegment(first[0]) || lastSegment(first[1]) || job.title || "File"
}

function jobVerb(job) {
    if (job.title === "Printing") {
        const on = job.printer ? " " + (job.printState === "pending" ? "for " : "on ") + job.printer : ""
        // The page on its own is its progress (jobProgress); with the total, it goes here.
        const pages = job.pages > 0 && job.sheets >= 0 ? " · page " + Math.min(job.pages, job.sheets + 1) + " of " + job.pages : ""
        return job.printState === "held" ? "Paused" + on
             : job.printState === "pending" ? "Waiting" + on
             : job.printState === "stopped" ? "Stopped" + on
             : "Printing" + on + pages
    }
    const folder = lastSegment(job.destUrl)
    return job.title === "Copying" && folder ? "Copying to " + folder : job.title || ""
}

function jobTimeLeft(job) {
    if (!(job.speed > 0) || !(job.totalBytes > 0) || job.processedBytes === undefined)
        return ""
    const secs = Math.ceil((job.totalBytes - job.processedBytes) / job.speed)
    if (secs < 60)
        return Math.max(1, secs) + " s"
    const mins = Math.ceil(secs / 60)
    return mins < 60 ? mins + " min" : Math.floor(mins / 60) + " h " + (mins % 60) + " min"
}

// Jobs younger than 2 s are left out: a rename or a small copy would only flicker.
function jobsSummary(jobs, nowMs) {
    const shown = Object.values(jobs).filter(j => nowMs - j.startMs >= 2000).sort((a, b) => a.startMs - b.startMs)
    if (!shown.length)
        return { shown: [], count: 0, percent: 0 }
    // Those with no percentage (a document whose page count isn't known) are left out of it; -1 when none has one.
    const known = shown.filter(j => !j.indeterminate)
    if (!known.length)
        return { shown: shown, count: shown.length, percent: -1 }
    const bytes = known.every(j => j.totalBytes > 0)
    const percent = bytes ? known.reduce((a, j) => a + (j.processedBytes || 0), 0) / known.reduce((a, j) => a + j.totalBytes, 0) * 100
                          : known.reduce((a, j) => a + (j.percent || 0), 0) / known.length
    return { shown: shown, count: shown.length, percent: Math.round(percent) }
}
// How far one job has got: its percentage, or the page a document with no page count is on
// (nothing while it waits or is paused).
function jobProgress(job) {
    if (!job.indeterminate)
        return Math.round(job.percent || 0) + "%"
    return job.printState === "processing" ? "Page " + (Math.max(0, job.sheets) + 1) : ""
}
// The same for all of them together, as the pills show it: how many, then how far.
function jobsProgress(summary) {
    const how = summary.percent >= 0 ? summary.percent + "%" : summary.count === 1 ? jobProgress(summary.shown[0]) : ""
    return [summary.count > 1 ? String(summary.count) : "", how].filter(s => s !== "").join(" · ")
}

var JOB_DONE = { "Downloading": "Downloaded", "Copying": "Copied", "Moving": "Moved", "Extracting Files": "Extracted", "Printing": "Printed" }
var JOB_FAIL = { "Downloading": "Download failed", "Copying": "Copy failed", "Moving": "Move failed", "Extracting Files": "Extraction failed", "Printing": "Print failed" }

function jobDoneTitle(job) {
    return JOB_DONE[job.title] || job.title || ""
}

function jobFailTitle(job) {
    return JOB_FAIL[job.title] || (job.title || "Job") + " failed"
}

function formatSize(bytes) {
    if (bytes >= 1e9)
        return (bytes / 1e9).toFixed(1) + " GB"
    return bytes >= 1e6 ? Math.round(bytes / 1e6) + " MB" : Math.round(bytes / 1e3) + " KB"
}

// What Settings says about who hosts notifications. state is HostService's, or "failed".
function hostText(wanted, state) {
    if (!wanted)
        return "Plasma hosts them, and the island shows what it sees."
    switch (state) {
    case "active": return "The island hosts them."
    case "ready": return "The island is taking them over…"
    case "waiting": return "Something else has them, so the island hasn't taken them. If Plasma's Notifications widget is on, turn it off in the system tray's settings, then log out and back in. Or let Plasma host them."
    case "lost": return "Plasma took them back, usually because its Notifications widget was turned on. Let Plasma host them, which also restarts it: until then, some may not show."
    default: return "KDE's notification library couldn't be used, perhaps after a Plasma update. Let Plasma host them until the island is updated."
    }
}
function hostTrouble(wanted, state) {
    return wanted && state !== "active" && state !== "ready"
}

// A notification's text from KDE's library, which cleans it up but leaves it wrapped in a document.
function noteBody(html) {
    return String(html || "").replace(/^\s*<\?xml[^>]*\?>/, "").replace(/<\/?html>/g, "").trim()
}

// The same on one line, for a history row that isn't opened up: its line breaks become spaces.
function oneLine(html) {
    return String(html || "").replace(/(\s*<br\s*\/?>\s*)+/gi, " ").trim()
}

// An icon's name or address; apps can send a plain path.
function iconSource(icon) {
    return String(icon || "").startsWith("/") ? "file://" + icon : icon || ""
}

function isPicture(url) {
    return /\.(png|jpe?g|webp|gif|bmp|svgz?|avif)$/i.test(String(url || "").split(/[?#]/)[0])
}

function fileNameOf(url) {
    const path = String(url || "").replace(/\/+$/, "")
    const name = path.slice(path.lastIndexOf("/") + 1)
    try {
        return decodeURIComponent(name)
    } catch (e) {
        return name
    }
}

function folderOf(url) {
    const path = String(url || "").replace(/\/+$/, "")
    return path.slice(0, Math.max(0, path.lastIndexOf("/") + 1))
}

// How long a notification stays up, in ms; 0 is until it's closed. One with files gets longer, as
// in Plasma, to open or drag them.
function noteTime(note, usual) {
    return note.timeout >= 0 ? note.timeout : usual + (note.files && note.files.length > 0 ? 5000 : 0)
}

// Notifications sit side by side in the middle of the screen. room is the space across it.
// How many fit (at most three), and how wide they are.
var CARD_MAX = 3
var CARD_WIDTH = 400
var CARD_MIN = 260
function cardsThatFit(room, gap) {
    return Math.max(1, Math.min(CARD_MAX, Math.floor((room + gap) / (CARD_MIN + gap))))
}
function cardWidth(count, room, gap) {
    const n = Math.max(1, count)
    return Math.floor(Math.max(Math.min(CARD_MIN, room), Math.min(CARD_WIDTH, (room - (n - 1) * gap) / n)))
}
// The middle of the index-th of count cards, from the middle of them all.
function cardMiddle(index, count, width, gap) {
    return (index - (count - 1) / 2) * (width + gap)
}

// Notification history. Plasma's own parts count as System; anything without a desktop entry
// (notify-send, scripts) is Others and is told apart by its app name.
var SYSTEM_ENTRIES = ["org.kde.plasmashell", "org.kde.kdeconnect.daemon", "org.kde.kdeconnect.app", "org.kde.discover",
    "org.kde.discover.notifier", "org.kde.powerdevil", "org.kde.kded6", "org.kde.kwin", "org.kde.kscreen",
    "org.kde.bluedevil", "org.kde.plasma.networkmanagement", "org.freedesktop.network-manager-applet"]
var HISTORY_MAX = 200

function notifKind(n) {
    if (!n.desktopEntry)
        return "others"
    return SYSTEM_ENTRIES.includes(n.desktopEntry) ? "system" : "apps"
}

function notifKey(n) {
    return n.desktopEntry || "app:" + n.app
}

// h: { save, system, apps, others, off: [keys] }
function historyAllowed(n, h) {
    return !!h.save && !!h[notifKind(n)] && !toList(h.off).includes(notifKey(n))
}

// Plasma's ids aren't tracked, so an update replaces the newest row from the same app.
function historyAdd(items, n, nowMs, days) {
    const key = notifKey(n)
    // The island's own ids are certain, for as long as it runs.
    const at = !(n.replaces > 0) ? -1
        : n.hostId ? items.findIndex(r => r.hostId === n.hostId && r.session === n.session) : items.findIndex(r => r.key === key)
    const row = at >= 0
        ? Object.assign({}, items[at], { title: n.title, body: n.body, icon: n.icon, time: nowMs, seen: false })
        : { id: nowMs + "-" + Math.random().toString(36).slice(2, 8), key: key, app: n.app, desktopEntry: n.desktopEntry, icon: n.icon,
            origin: n.origin || "", title: n.title, body: n.body, time: nowMs, seen: false,
            hostId: n.hostId || "", session: n.session || "" }
    // Which of KDE's settings it goes by. Only known of those the island has hosted.
    if (n.hostId) {
        row.service = n.service || ""
        row.event = n.event || ""
        row.configurable = !!n.configurable
    }
    // Formatted as on its popup (KDE's cleaned-up text, as NotificationHost gives it), or plain.
    // Set again on an update, whose text may be plain where the one it replaces wasn't.
    if (n.rich)
        row.rich = true
    else
        delete row.rich
    // A rule can leave it out of the count of new ones (newCount).
    if (n.badge === false)
        row.badge = false
    else
        delete row.badge
    return historyPrune([row].concat(items.filter((r, i) => i !== at)), nowMs, days)
}

// The notification behind a saved row, if it can still be clicked or answered. live: by id, from
// this run of the island; ids start over with the next.
function liveNote(row, live, session) {
    return row.hostId && row.session === session && live[row.hostId] || null
}

// Where an app's saved notifications came from, as KDE's settings know them, newest first: one app
// can speak for several services, as kded6 does for the network and Bluetooth.
function noteSources(rows) {
    const sure = rows.filter(r => r.service !== undefined)
    const sources = []
    for (const r of sure.length > 0 ? sure : rows.slice(0, 1)) {
        const service = r.service || ""
        if (!sources.some(s => s.service === service))
            sources.push({ desktopEntry: r.desktopEntry || "", service: service, app: r.app })
    }
    return sources
}

// Whether KDE has settings for a saved notification, as its popup would show. Ones saved before
// that was kept had them if it knew their app.
// ── The island's own rules for one title from one app, on top of KDE's for the app. ──
// Each switch is on unless turned off; what shows is the app's and the title's together.
var NOTE_RULES = [
    { key: "history", label: "Show in history", short: "History" },
    { key: "popup", label: "Show as a popup", short: "Popup" },
    { key: "dnd", label: "Show during Do Not Disturb", short: "Do Not Disturb" },
    { key: "badge", label: "Show badge", short: "Badge" }
]
// KDE's name for each, as AppNotifySettings takes it.
var NOTE_APP_OPTIONS = { history: "history", popup: "popups", dnd: "dnd", badge: "badges" }
// Whose rules they are: the app, or its service, or, for one KDE can't tell apart, its name.
function noteRuleKey(n) {
    return n.desktopEntry || (n.service ? "service:" + n.service : "@other:" + (n.app || ""))
}
// The saved rules: { key: { name, icon, desktopEntry, service, titles: { title: { option: false } } } }.
function parseNoteRules(text) {
    try {
        const rules = JSON.parse(text || "{}")
        return rules && typeof rules === "object" && !Array.isArray(rules) ? rules : {}
    } catch (e) {
        return {}
    }
}
// A title's own switches, each on unless it was turned off.
function noteRule(rules, n) {
    const app = (rules || {})[noteRuleKey(n)]
    const own = app && app.titles ? app.titles[n.title || ""] : null
    const out = {}
    for (const r of NOTE_RULES)
        out[r.key] = !own || own[r.key] !== false
    return out
}
function setNoteRule(rules, n, option, on) {
    const key = noteRuleKey(n), title = n.title || ""
    const next = Object.assign({}, rules)
    const app = Object.assign({}, next[key] || {}, { name: n.app || (next[key] || {}).name || "", icon: n.appIcon || n.icon || (next[key] || {}).icon || n.desktopEntry || "",
                                                     desktopEntry: n.desktopEntry || "", service: n.service || "" })
    app.titles = Object.assign({}, app.titles || {})
    const own = Object.assign({}, app.titles[title] || {})
    if (on)
        delete own[option]
    else
        own[option] = false
    // It stays, with every switch on too, until it's removed (removeNoteRule()).
    app.titles[title] = own
    next[key] = app
    return next
}
function removeNoteRule(rules, key, title) {
    const app = rules[key]
    if (!app || !app.titles || !(title in app.titles))
        return rules
    const next = Object.assign({}, rules)
    const titles = Object.assign({}, app.titles)
    delete titles[title]
    if (Object.keys(titles).length > 0)
        next[key] = Object.assign({}, app, { titles: titles })
    else
        delete next[key]
    return next
}
// Every rule, by app and then by title: { key, name, icon, desktopEntry, service, titles: [{ title, history, popup, dnd, badge }] }.
// A title with every switch on is listed too, until it's removed.
function noteRuleApps(rules) {
    return Object.keys(rules || {}).map(key => {
        const app = rules[key]
        const titles = Object.keys(app.titles || {}).sort((a, b) => a.localeCompare(b)).map(title => {
            const row = { title: title }
            for (const r of NOTE_RULES)
                row[r.key] = app.titles[title][r.key] !== false
            return row
        })
        return { key: key, name: app.name || key, icon: app.icon || "", desktopEntry: app.desktopEntry || "", service: app.service || "", titles: titles }
    }).filter(a => a.titles.length > 0).sort((a, b) => a.name.localeCompare(b.name))
}
// Whether the app lets it (AppNotifySettings.load(), values). An app without badges counts them on.
function noteAppAllows(values, option) {
    if (option === "badge" && values && values.hasBadges === false)
        return true
    return !values || values[NOTE_APP_OPTIONS[option]] !== false
}

function noteConfigurable(row) {
    return row.configurable !== undefined ? row.configurable : !!(row.desktopEntry || row.service)
}

// A sound's name, without its folder and type if it's a file.
function soundLabel(sound) {
    if (!sound)
        return "No sound chosen"
    let name = sound.slice(sound.lastIndexOf("/") + 1)
    if (sound.startsWith("file:")) {
        try {
            name = decodeURIComponent(name)
        } catch (e) {
        }
    }
    return name.replace(/\.(oga|ogg|wav)$/i, "")
}

function historyPrune(items, nowMs, days) {
    return items.filter(r => nowMs - r.time <= days * 86400000).slice(0, HISTORY_MAX)
}

function isNewItem(item, lastSeen) {
    return !item.seen && item.time > lastSeen
}

// Those a badge counts: not the ones a rule leaves out of it.
function newCount(items, lastSeen) {
    return items.filter(r => isNewItem(r, lastSeen) && r.badge !== false).length
}

// Items are newest first, so groups come out ordered by their newest row.
function historyGroups(items) {
    const groups = []
    const byKey = {}
    for (const r of items) {
        if (!byKey[r.key]) {
            byKey[r.key] = { key: r.key, app: r.app, icon: r.icon, rows: [] }
            groups.push(byKey[r.key])
        }
        byKey[r.key].rows.push(r)
    }
    return groups
}

// The apps seen so far are kept as JSON text in the config, like quick links.
function parseKnownApps(json) {
    try {
        const list = JSON.parse(json || "[]")
        return Array.isArray(list) ? list.filter(a => a && a.key) : []
    } catch (e) {
        return []
    }
}

// The apps listed in Settings; Others have no desktop entry, so they get only the kind switch.
function rememberApp(apps, n) {
    const kind = notifKind(n)
    const key = notifKey(n)
    if (kind === "others" || apps.some(a => a.key === key))
        return apps
    return apps.concat([{ key: key, name: n.app, icon: n.icon, kind: kind }])
}
