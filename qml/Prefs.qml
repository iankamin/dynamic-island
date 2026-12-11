import QtQuick
import QtCore

QtObject {
    id: prefs

    // file: URL of the config file.
    required property string location

    readonly property var defaults: ({
        style: { look: "notch", accent: "#0a84ff", coverTint: true, liveBars: true, theme: "dark", translucent: false, color: "", opacity: -1 },
        shape: { height: 32, idleWidth: 180, compactWidth: 260, radius: 12, ears: 8 },
        behaviour: { activityPills: true, cycleSeconds: 6, swipeHoldSeconds: 15, pausedMinutes: 5, openOnHover: false, coverLookup: true, lyrics: true, pillLyrics: true, lyricSourcesOff: [],
                     closeOnFocusLost: false, plasmaClipboard: true, idleScroll: true, hideOverride: false, debugLog: false, dodgeWindows: false, miniWhenHidden: false, miniShows: "time", miniApproach: 20, miniRetreat: 60, miniLinked: false, fullScreenEdge: false, revealDelay: 300, terminal: "" },
        weather: { city: "", latitude: 0, longitude: 0, fahrenheit: false },
        quickButtons: { hidden: [], order: "" },
        panel: { time: true, date: true, pages: "", pagesOff: ["updates"] },
        show: { levels: true, notifications: true, privacy: true, devices: true, meetings: true, power: true, jobs: true },
        idle: { mode: "glances", centered: "island", events: true, battery: true, time: true, weather: true, updates: false, todo: true, activity: true, desktops: true, volumes: true,
                layout: "", musicPill: true, timerPill: true, jobsPill: true, notifications: true, activityChange: true, desktopChange: false, batteryLow: false, deviceLow: true, jobsOverride: true, batteryCharging: false, batteryPlugged: false,
                animateOnHoverOnly: true, lineHeight: 0 },
        history: { save: true, days: 7, system: true, apps: true, others: true, off: [] },
        fullScreen: { levels: true, jobs: true, privacy: true, devices: true, power: true, allNotifications: false, urgent: [] }
    })

    // look: "notch" (joined to the top edge) or "pill" (floating below it).
    property Settings style: Settings {
        location: prefs.location
        category: "style"
        property string look: prefs.defaults.style.look
        property string accent: prefs.defaults.style.accent
        // Music controls take the cover's main colour.
        property bool coverTint: prefs.defaults.style.coverTint
        // The pill's level bars follow the sound instead of a loop.
        property bool liveBars: prefs.defaults.style.liveBars
        // "dark", "light" or "system" (follows Plasma's colour scheme).
        property string theme: prefs.defaults.style.theme
        // Blur what shows through when the island isn't fully opaque.
        property bool translucent: prefs.defaults.style.translucent
        // "" for the theme's colour, else "#rrggbb".
        property string color: prefs.defaults.style.color
        // Percent, 20..100; -1 until first set (see L.islandOpacity).
        property int opacity: prefs.defaults.style.opacity
    }

    property Settings shape: Settings {
        location: prefs.location
        category: "shape"
        property int height: prefs.defaults.shape.height
        property int idleWidth: prefs.defaults.shape.idleWidth
        property int compactWidth: prefs.defaults.shape.compactWidth
        property int radius: prefs.defaults.shape.radius
        property int ears: prefs.defaults.shape.ears
    }

    property Settings behaviour: Settings {
        location: prefs.location
        category: "behaviour"
        property int cycleSeconds: prefs.defaults.behaviour.cycleSeconds
        property int swipeHoldSeconds: prefs.defaults.behaviour.swipeHoldSeconds
        property int pausedMinutes: prefs.defaults.behaviour.pausedMinutes
        property bool openOnHover: prefs.defaults.behaviour.openOnHover
        // Close the panel when it loses focus, not when the pointer leaves.
        property bool closeOnFocusLost: prefs.defaults.behaviour.closeOnFocusLost
        // Show Plasma's clipboard history, when it has one, instead of keeping another.
        property bool plasmaClipboard: prefs.defaults.behaviour.plasmaClipboard
        // Scrolling on the idle pill changes the volume.
        property bool idleScroll: prefs.defaults.behaviour.idleScroll
        // Scrolling up on an override puts it away, showing the glances; down brings it back.
        property bool hideOverride: prefs.defaults.behaviour.hideOverride
        // Troubleshooting: what the island does, written to its log.
        property bool debugLog: prefs.defaults.behaviour.debugLog
        // Hide while a window is behind the island; waiting this long (ms) at the edge above it brings it out.
        property bool dodgeWindows: prefs.defaults.behaviour.dodgeWindows
        // While it's hidden behind a window, show a small island with the time and the mic and camera dots.
        property bool miniWhenHidden: prefs.defaults.behaviour.miniWhenHidden
        // What it shows: "time", or an animation as for the idle island ("builtin:cat", or a file URL).
        property string miniShows: prefs.defaults.behaviour.miniShows
        // How near the pointer comes (px) before it goes up out of the way, and how far it then
        // goes (px) before it comes back down.
        property int miniApproach: prefs.defaults.behaviour.miniApproach
        property int miniRetreat: prefs.defaults.behaviour.miniRetreat
        // The two kept the same, moving together.
        property bool miniLinked: prefs.defaults.behaviour.miniLinked
        // Over a full-screen app, waiting at the edge above it brings it out too.
        property bool fullScreenEdge: prefs.defaults.behaviour.fullScreenEdge
        property int revealDelay: prefs.defaults.behaviour.revealDelay
        // What updates and switching who hosts notifications open in, a key from Terminals; "" picks one.
        property string terminal: prefs.defaults.behaviour.terminal
        property bool coverLookup: prefs.defaults.behaviour.coverLookup
        property bool lyrics: prefs.defaults.behaviour.lyrics
        // The pill shows the line being sung instead of the title.
        property bool pillLyrics: prefs.defaults.behaviour.pillLyrics
        // Music, the timer and jobs as small pills on the idle island, instead of in its place.
        property bool activityPills: prefs.defaults.behaviour.activityPills
        // Lyrics sources turned off in Settings, by name (L.lyricSources).
        property var lyricSourcesOff: prefs.defaults.behaviour.lyricSourcesOff
        // The first-run tour has been seen or skipped.
        property bool tourSeen: false
    }

    // Calendar links are not part of reset: they are the user's data, not a look.
    property Settings calendar: Settings {
        location: prefs.location
        category: "calendar"
        property var icsUrls: []
        property var disabled: []
        property int refreshMinutes: 15
        // A country key from L.HOLIDAY_COUNTRIES, "" for none, or "auto" (from the system language).
        property string holidays: "auto"
        // Festivals and religious days, besides public holidays.
        property bool observances: true
    }

    // An empty city means: find the location from the internet connection.
    property Settings weather: Settings {
        location: prefs.location
        category: "weather"
        property string city: prefs.defaults.weather.city
        property real latitude: prefs.defaults.weather.latitude
        property real longitude: prefs.defaults.weather.longitude
        property bool fahrenheit: prefs.defaults.weather.fahrenheit
    }

    property Settings quickButtons: Settings {
        location: prefs.location
        category: "quickButtons"
        property var hidden: []
        // JSON of { buttons: [keys] } in their order (L.quickOrder); "" for the usual one.
        property string order: prefs.defaults.quickButtons.order
    }

    // The animation file is kept on reset, like calendar links: it's the user's own pick.
    property Settings idle: Settings {
        location: prefs.location
        category: "idle"
        property string mode: prefs.defaults.idle.mode
        // What stays in the middle of the screen, a key from L.CENTERING.
        property string centered: prefs.defaults.idle.centered
        // JSON of the glances' sections, { left, center, right }, each in order (L.glanceLayout); "" for the usual ones.
        property string layout: prefs.defaults.idle.layout
        // Each glance on or off. KDE's current Activity, and a pager for the virtual desktops.
        property bool activity: prefs.defaults.idle.activity
        property bool desktops: prefs.defaults.idle.desktops
        property bool time: prefs.defaults.idle.time
        property bool weather: prefs.defaults.idle.weather
        property bool updates: prefs.defaults.idle.updates
        // Music, the timer and jobs as small pills (with behaviour.activityPills), each on its own.
        property bool musicPill: prefs.defaults.idle.musicPill
        property bool timerPill: prefs.defaults.idle.timerPill
        property bool jobsPill: prefs.defaults.idle.jobsPill
        // The count of new notifications, while there are some.
        property bool notifications: prefs.defaults.idle.notifications
        // The battery ring, with a "!" in it when the battery is low.
        property bool battery: prefs.defaults.idle.battery
        // What takes the whole row's place while it applies; the first one wins. activityChange is
        // for a moment after switching Activity; batteryLow is at 15% or less, on battery.
        property bool activityChange: prefs.defaults.idle.activityChange
        // The same moment after switching virtual desktop.
        property bool desktopChange: prefs.defaults.idle.desktopChange
        property bool events: prefs.defaults.idle.events
        property bool batteryLow: prefs.defaults.idle.batteryLow
        property bool deviceLow: prefs.defaults.idle.deviceLow
        // Each output's volume, while more than one has something playing.
        property bool volumes: prefs.defaults.idle.volumes
        property bool batteryCharging: prefs.defaults.idle.batteryCharging
        property bool batteryPlugged: prefs.defaults.idle.batteryPlugged
        // Downloads, copies and printing as an override, in place of their pill.
        property bool jobsOverride: prefs.defaults.idle.jobsOverride
        property bool todo: prefs.defaults.idle.todo
        property bool animateOnHoverOnly: prefs.defaults.idle.animateOnHoverOnly
        // The closed pill's line height in px; 0 matches the system font's.
        property int lineHeight: prefs.defaults.idle.lineHeight
        property string animation: ""
    }

    // Whether the island hosts notifications instead of Plasma. data/host-switch.sh sets it, along
    // with what else that takes, so it isn't in the defaults: resetting it alone would leave
    // nothing to host them.
    property Settings host: Settings {
        location: prefs.location
        category: "host"
        property bool enabled: false
        // The island's own rules for notifications of one title from one app (L.parseNoteRules()).
        // Not reset with the rest: they're made one at a time.
        property string noteRules: ""
    }

    property Settings show: Settings {
        location: prefs.location
        category: "show"
        property bool levels: prefs.defaults.show.levels
        property bool notifications: prefs.defaults.show.notifications
        property bool privacy: prefs.defaults.show.privacy
        property bool devices: prefs.defaults.show.devices
        property bool meetings: prefs.defaults.show.meetings
        property bool power: prefs.defaults.show.power
        property bool jobs: prefs.defaults.show.jobs
    }

    // Notification history. off holds the keys of apps switched off. known is JSON text of the apps
    // seen so far, [{ key, name, icon, kind }]; it and lastSeen are data, so reset leaves them alone.
    property Settings history: Settings {
        location: prefs.location
        category: "history"
        property bool save: prefs.defaults.history.save
        property int days: prefs.defaults.history.days
        property bool system: prefs.defaults.history.system
        property bool apps: prefs.defaults.history.apps
        property bool others: prefs.defaults.history.others
        property var off: prefs.defaults.history.off
        property string known: "[]"
        property real lastSeen: 0
    }

    // What comes in front of a full-screen app. urgent holds notification keys (L.notifKey).
    property Settings fullScreen: Settings {
        location: prefs.location
        category: "fullScreen"
        property bool levels: prefs.defaults.fullScreen.levels
        property bool jobs: prefs.defaults.fullScreen.jobs
        property bool privacy: prefs.defaults.fullScreen.privacy
        property bool devices: prefs.defaults.fullScreen.devices
        property bool power: prefs.defaults.fullScreen.power
        property bool allNotifications: prefs.defaults.fullScreen.allNotifications
        property var urgent: prefs.defaults.fullScreen.urgent
    }

    // The user's own data, so reset leaves it alone. Links are JSON: [{ name, url }].
    property Settings tools: Settings {
        location: prefs.location
        category: "tools"
        property string links: "[]"
        property var colors: []
    }

    property Settings panel: Settings {
        location: prefs.location
        category: "panel"
        // The ⋯ menu's page last picked, from before there were two of them: recentPages starts from it.
        property string extraTool: "clipboard"
        // JSON of the pages used last, most recent first (L.usedPage); "" until one is.
        property string recentPages: ""
        // JSON of { bar: [keys], menu: [keys] } in their order (L.pageLayout); "" for the usual one.
        property string pages: prefs.defaults.panel.pages
        // Pages switched off, by key.
        property var pagesOff: prefs.defaults.panel.pagesOff
        // The clock and date at the top of the open panel.
        property bool time: prefs.defaults.panel.time
        property bool date: prefs.defaults.panel.date
    }

    function reset() {
        for (const group in defaults)
            for (const key in defaults[group])
                prefs[group][key] = defaults[group][key]
    }
}
