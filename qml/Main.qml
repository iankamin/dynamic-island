import QtQuick
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import Island
import "logic.js" as L

Window {
    id: root

    // Three notifications side by side need more room than the island alone.
    width: prefs.host.enabled ? Math.max(900, Math.min(Screen.width, 1340)) : 900
    height: 460
    visible: false
    color: "transparent"
    flags: Qt.FramelessWindowHint

    // `dynamic-island --trace` logs how long opening the panel takes, step by step.
    readonly property bool trace: Qt.application.arguments.indexOf("--trace") >= 0
    property real traceStart: 0
    function traceStep(what) {
        if (!trace)
            return
        if (what === "click")
            traceStart = Date.now()
        console.log("trace", new Date().toISOString().slice(11, 23), "+" + (traceStart ? Date.now() - traceStart : 0) + " ms", what)
    }
    property bool traceFrame: false
    onFrameSwapped: if (traceFrame) {
        traceFrame = false
        traceStep("first frame drawn")
    }

    // Both, for when the window shows.
    function updateRegions() {
        updateInputRegion()
        updateBlur()
    }
    function updateInputRegion() {
        if (prefs.host.enabled) {
            updateShapes()
            return
        }
        // Something open in the panel can reach past its edge: that takes clicks too.
        if (island.inputExtra.length > 0)
            InputRegion.setShapes(root, [Object.assign({ input: !island.mini, blur: island.blurShows }, island.outline)].concat(root.extraShapes()),
                                  island.blurBehind && island.translucent)
        else
            InputRegion.set(root, island.inputRect)
    }
    // Only for clicks: what they are has its own background.
    function extraShapes() {
        return island.inputExtra.map(r => ({ rect: r, radius: 0, ear: 0, topR: 0, input: true, blur: false }))
    }
    // The blur follows the island's outline as it's drawn, the notch's curves out at the top included.
    function updateBlur() {
        if (prefs.host.enabled || island.inputExtra.length > 0)
            updateInputRegion()
        else
            InputRegion.setBlur(root, island.outline, island.blurBehind && island.translucent && island.blurShows)
    }
    // The island and its notifications together. As the ultra-compact layout the island takes no
    // clicks, and once it has faded nothing behind it is blurred.
    function updateShapes() {
        InputRegion.setShapes(root, [Object.assign({ input: !island.mini, blur: island.blurShows }, island.outline)].concat(stack.shapes()).concat(root.extraShapes()),
                              island.blurBehind && island.translucent)
    }

    // For closing when the focus is lost. The wait lets it settle: it can leave and come straight back.
    onActiveChanged: active ? focusCheck.stop() : focusCheck.restart()
    Timer {
        id: focusCheck
        interval: 100
        onTriggered: if (island.closeOnFocusLost && !root.active) island.open = false
    }

    Prefs {
        id: prefs
        location: "file://" + AppConfig.path
    }

    // The app icon's pill follows the accent colour; also at startup, as installing puts back the default.
    readonly property string iconAccent: prefs.style.accent
    onIconAccentChanged: AppConfig.writeIcon(iconAccent)

    BlurSettings { id: blurSettings }

    SettingsWindow {
        id: settingsWindow
        prefs: prefs
        calendar: calendarSource
        appConfig: AppConfig
        updater: islandUpdater
        terminals: terminals
        hostService: hostService
        hostState: root.hostState
        blur: blurSettings
        plasmaClipboard: plasmaClipboard
        onTourRequested: {
            settingsWindow.close()
            island.startTour()
        }
        onQuitRequested: Qt.quit()
        onNoteRuleToggled: (note, option, on) => root.setNoteTitle(note, option, on)
        onNoteRuleRemoved: (key, title) => root.removeNoteRule(key, title)
    }

    MprisPlayers { id: mpris }

    SoundSource {
        id: soundSource
        monitorOutput: prefs.style.liveBars && island.wantsLevel
    }

    PlasmaClipboard {
        id: plasmaClipboard
        enabled: prefs.behaviour.plasmaClipboard
    }

    ClipboardHistory {
        id: clipboardHistory
        paused: plasmaClipboard.active
    }

    NotesStore { id: notesStore }

    TodoStore { id: todoStore }

    NotificationLog { id: notificationLog }

    NotificationHistory {
        id: history
        items: notificationLog.items
        lastSeen: prefs.history.lastSeen
        // While the island hosts notifications, KDE's settings say which apps' are kept.
        settings: prefs.host.enabled
            ? ({ save: prefs.history.save, system: true, apps: true, others: true, off: [], days: prefs.history.days })
            : ({ save: prefs.history.save, system: prefs.history.system, apps: prefs.history.apps, others: prefs.history.others,
                 off: L.toList(prefs.history.off), days: prefs.history.days })
        apps: L.parseKnownApps(prefs.history.known)
        onItemsEdited: items => notificationLog.save(items)
        onAppsEdited: apps => prefs.history.known = JSON.stringify(apps)
        onLastSeenChanged: prefs.history.lastSeen = lastSeen
        Component.onCompleted: prune()
    }

    // Who hosts notifications. The host makes its claim as soon as it's loaded, so that waits until
    // both services are free; it's a file of its own so the rest still works if KDE's library
    // changes and it can't be loaded.
    HostService {
        id: hostService
        wanted: prefs.host.enabled
        onChanged: root.followHost()
    }
    property bool hostFailed: false
    readonly property var host: hostLoader.item
    readonly property bool hosting: host !== null && hostService.state === "active"
    readonly property string hostState: hostFailed ? "failed" : hostService.state
    function followHost() {
        if (hostService.state === "ready" && !hostFailed && !hostLoader.active) {
            hostLoader.active = true
            hostCheck.restart()
        } else if (hostService.state === "lost" && hostLoader.active) {
            dropHost()
        }
    }
    // Whatever is still held goes too: Plasma can't have what the island keeps, and apps would
    // be sending to something that no longer shows them.
    function dropHost() {
        hostLoader.active = false
        stack.clear()
        hostService.release()
    }
    Loader {
        id: hostLoader
        active: false
        visible: false
        source: "NotificationHost.qml"
        onLoaded: {
            item.window = root
            item.noteRules = Qt.binding(() => root.noteRules)
        }
        onStatusChanged: if (status === Loader.Error) root.hostFailed = true
    }
    // It should have both by now, even during a busy login.
    Timer {
        id: hostCheck
        interval: 5000
        onTriggered: {
            if (root.hosting)
                return
            root.hostFailed = true
            root.dropHost()
        }
    }
    Connections {
        target: root.host
        ignoreUnknownSignals: true
        function onAdded(note) { stack.add(note) }
        function onChanged(note) { stack.update(note) }
        function onRemoved(id) { stack.remove(id) }
        function onRecorded(note) {
            // Counted among the new ones only if both its app's badge and its title's rule allow it.
            const badge = note.badge !== false && L.noteAppAllows(appNotifySettings.load(note.desktopEntry || "", note.service || ""), "badge")
            history.add({ app: note.app, desktopEntry: note.desktopEntry, icon: L.iconSource(note.icon || note.appIcon || note.desktopEntry), origin: note.origin,
                          title: note.title || note.app, body: note.body, rich: true, replaces: note.replaces, hostId: note.id, session: root.host.session,
                          service: note.service, event: note.event, configurable: note.configurable, badge: badge })
        }
        function onHistoryRequested() { root.showNotifications() }
    }
    function showNotifications() {
        island.requestedTab = "notifications"
        island.open = true
    }
    // Opens what a notification is about. With no action of its own, that's the app.
    // Read from its popup: clicked, an action, a reply, or opened up to its whole text. Closing it
    // with its X doesn't count: it stays among the new ones.
    function markRead(id) {
        if (host)
            history.markSeenHosted(id, host.session)
    }
    function openNote(id) {
        const note = host && (host.live[id] || stack.notes[id])
        if (!note)
            return
        const goes = !note.resident
        if (note.hasDefault) {
            host.activate(id)
            // The app may not raise itself.
            if (note.desktopEntry)
                activateLater.activateSoon(note.desktopEntry, note.origin)
        } else {
            if (note.desktopEntry)
                WindowActivator.activate(note.desktopEntry, WindowActivator.originHint(note.origin), true)
            if (goes)
                host.close(id)
        }
        if (goes)
            stack.remove(id)
    }
    function afterNote(id) {
        const note = stack.notes[id]
        if (note && !note.resident)
            stack.remove(id)
    }
    Binding {
        target: SystemStatus
        property: "hosting"
        value: root.hosting
    }
    Binding {
        target: SystemStatus
        property: "hostSilent"
        value: root.hosting && root.host.inhibited
    }
    Connections {
        target: SystemStatus
        function onDndRequested(on, minutes) {
            if (root.hosting)
                on ? root.host.silence(minutes) : root.host.stopInhibiting()
        }
    }
    PlasmaShortcuts {
        enabled: root.hosting
        onDoNotDisturbToggled: {
            const on = !SystemStatus.dnd
            SystemStatus.setDnd(on)
            if (!island.open)
                root.alert({ kind: "dnd", on: on }, 1500)
        }
        onHistoryCleared: {
            for (const id in root.host.live)
                root.host.close(id)
            history.clear()
        }
    }

    AppNotifySettings { id: appNotifySettings }
    // What happens to notifications while the island hosts them: KDE's settings for each app, and
    // the island's own rules for each title from one (NotificationRules).
    readonly property var noteRules: L.parseNoteRules(prefs.host.noteRules)
    function setNoteApp(n, option, on) {
        appNotifySettings.set(n.desktopEntry || "", n.service || "", L.NOTE_APP_OPTIONS[option], on)
    }
    // A title only gets what its app allows, so turning a title's switch on turns its app's on too.
    function setNoteTitle(n, option, on) {
        if (on && !L.noteAppAllows(appNotifySettings.load(n.desktopEntry || "", n.service || ""), option))
            setNoteApp(n, option, true)
        prefs.host.noteRules = JSON.stringify(L.setNoteRule(noteRules, n, option, on))
    }
    function removeNoteRule(key, title) {
        prefs.host.noteRules = JSON.stringify(L.removeNoteRule(noteRules, key, title))
    }
    // Made without a parent: a window like the island's can't have others of its own.
    property var soundPicker: null
    Component {
        id: soundPickerComponent
        FileDialog {
            property string service
            property string event
            title: "Choose a sound"
            nameFilters: ["Sounds (*.ogg *.oga *.wav)"]
            onAccepted: appNotifySettings.setSound(service, event, selectedFile.toString())
        }
    }

    // Says so when notifications aren't getting here. Not at once: at login, and while Plasma
    // restarts, it can take a moment to settle.
    readonly property bool hostTrouble: L.hostTrouble(prefs.host.enabled, hostState)
    onHostTroubleChanged: hostTrouble ? troubleTimer.restart() : troubleTimer.stop()
    Timer {
        id: troubleTimer
        interval: 10000
        onTriggered: root.queueAlert({ kind: "job", ok: false, title: "The island isn't getting notifications", body: "See Settings → Alerts" }, 10000)
    }

    // What Plasma's taskbar keeps to itself; see plasma/helper.
    PlasmaHelper { id: plasmaHelper }

    // While Plasma hosts them, the island shows what it overhears, with Plasma's own popups off.
    // Not before the saved settings are loaded: until then hosting always looks off, and as the
    // host the island would hide its own notifications along with Plasma's.
    property bool started: false
    readonly property bool overhears: started && !prefs.host.enabled
    Instantiator {
        id: overhearing
        active: root.overhears
        delegate: NotificationWatcher {
            onNotified: n => {
                // Saved before the pop-up switch: history keeps notifications even with island pop-ups off.
                history.add(n)
                if (!prefs.show.notifications)
                    return
                PlasmaSettings.hidePopupsFor(n.desktopEntry)
                newAppsTimer.restart()
                if (!island.open && !SystemStatus.dndActive(fullScreen.active))
                    root.alert(Object.assign({ kind: "notification" }, n), 5000)
            }
        }
    }

    // Plasma can list an app under another id than the notification's, or find it without one. A
    // moment later it's in Plasma's list, so its popups can be turned off too.
    Timer {
        id: newAppsTimer
        interval: 1000
        onTriggered: if (prefs.show.notifications && root.overhears) PlasmaSettings.setPopupsEnabled(false)
    }

    BluetoothWatcher {
        id: btWatcher
        onConnectFailed: name => root.alert({ kind: "job", ok: false, title: "Couldn't connect" + (name ? " " + name : ""),
                                              body: "Make sure it's on and in range, then try again." }, 5000)
        onDeviceChanged: d => {
            if (prefs.show.devices && !island.open)
                root.alert(Object.assign({ kind: "device" }, d), 4000)
        }
    }

    JobWatcher {
        enabled: root.jobsOn
        onUpdated: (key, props) => jobsModel.update(key, props)
        onEnded: (key, code, error) => jobsModel.end(key, code, error)
        onOwnerGone: sender => jobsModel.dropSender(sender)
    }

    JobsModel {
        id: jobsModel
        onFinished: job => {
            if (!SystemStatus.dndActive(fullScreen.active))
                root.queueAlert({ kind: "job", ok: true, title: L.jobDoneTitle(job), body: job.name, folder: job.folder }, 4000)
        }
        onFailed: (job, error) => root.queueAlert({ kind: "job", ok: false, title: L.jobFailTitle(job), body: job.name + (error ? " · " + error : ""), folder: job.folder }, 4000)
    }
    readonly property bool jobsOn: prefs.show.jobs && (!root.hosting || root.host.jobsShown)
    // Documents being printed are jobs too, which the pill shows and can pause, resume and cancel.
    PrintJobs {
        id: printJobs
        enabled: root.jobsOn
        onJobsChanged: {
            if (prefs.behaviour.debugLog)
                console.log("island-debug print jobs " + JSON.stringify(jobs))
            for (const j of jobs)
                jobsModel.update(L.PRINT_KEY + j.id, L.printJobProps(j))
        }
        // As KDE's jobs end: 0 done, 1 cancelled (no alert), anything else failed.
        onFinished: (id, title, printer, ok, cancelled) => {
            if (prefs.behaviour.debugLog)
                console.log("island-debug print finished " + JSON.stringify({ id: id, title: title, printer: printer, ok: ok, cancelled: cancelled }))
            jobsModel.end(L.PRINT_KEY + id, cancelled ? 1 : ok ? 0 : 2, ok ? "" : printer ? "on " + printer : "")
        }
    }
    onJobsOnChanged: if (!jobsOn) jobsModel.clear()

    // Every alert goes through here. Over a full-screen app only the kinds chosen in Settings show.
    FullScreenWatcher {
        id: fullScreen
        enabled: true
        screenName: root.screen ? root.screen.name : ""
    }
    // Clicking into another app closes the panel; the pointer may never have touched it.
    Connections {
        target: fullScreen
        function onSwitched() { island.open = false }
    }
    PanelShortcut {
        onActivated: island.toggleFromKeyboard()
        onClipboardActivated: island.openTabFromKeyboard("clipboard")
    }

    function alert(a, ms) {
        const f = prefs.fullScreen
        if (fullScreen.active && !L.fullScreenAllowed(a, { levels: f.levels, jobs: f.jobs, privacy: f.privacy, devices: f.devices, power: f.power,
                                                            allNotifications: f.allNotifications, urgent: L.toList(f.urgent) }))
            return false
        island.showAlert(a, ms)
        return true
    }

    // Job and privacy alerts wait while the panel is open or another alert is up, then play one by one.
    property var queuedAlerts: []
    function queueAlert(a, ms) {
        queuedAlerts = queuedAlerts.concat([{ alert: a, ms: ms }])
        flushAlerts()
    }
    function flushAlerts() {
        if (!queuedAlerts.length || island.open || island.alert !== null)
            return
        const next = queuedAlerts[0]
        queuedAlerts = queuedAlerts.slice(1)
        // A dropped one changes nothing that would flush the rest, so move on now.
        if (!root.alert(next.alert, next.ms))
            flushAlerts()
    }
    Connections {
        target: island
        function onOpenChanged() { root.flushAlerts() }
        function onAlertChanged() { root.flushAlerts() }
    }

    // An alert per app that starts using the mic or camera. Before levelsReady, apps already
    // recording at startup are only remembered.
    property var lastMic: []
    property var lastCamera: []
    function privacyAlerts(now, last, device) {
        if (levelsReady && prefs.show.privacy && !island.open)
            for (const app of L.newApps(last, now))
                queueAlert({ kind: "privacy", app: app, device: device }, 3000)
        return now
    }
    Connections {
        target: soundSource
        function onRecordersChanged() { root.lastMic = root.privacyAlerts(soundSource.recorders, root.lastMic, "microphone") }
    }
    Connections {
        target: cameraWatcher
        function onAppsChanged() { root.lastCamera = root.privacyAlerts(cameraWatcher.apps, root.lastCamera, "camera") }
    }

    IslandUpdater {
        id: islandUpdater
    }
    // Checked like the other updates: soon after starting, then every half hour.
    Timer {
        interval: 30 * 60 * 1000
        repeat: true
        running: islandUpdater.supported
        onTriggered: if (islandUpdater.state !== "checking" && islandUpdater.state !== "updating") islandUpdater.check()
    }
    Timer {
        interval: 10000
        running: islandUpdater.supported
        onTriggered: if (islandUpdater.state === "") islandUpdater.check()
    }

    Terminals { id: terminals }
    // Updates open in a terminal. Without this, nothing would happen when there isn't one.
    function checkOpened(opened) {
        if (opened)
            return
        terminals.refresh()
        const missing = terminals.installed.length === 0
        root.alert({ kind: "job", ok: false, title: missing ? L.NO_TERMINAL : "Couldn't open the terminal",
                     body: missing ? L.INSTALL_TERMINAL : "Choose another in Settings → General → Terminal." }, 5000)
    }

    UpdatesWatcher {
        id: updatesWatcher
        enabled: prefs.idle.mode === "glances" && prefs.idle.updates
    }

    ActivityWatcher {
        id: activityWatcher
        enabled: prefs.idle.mode === "glances" && (prefs.idle.activity || prefs.idle.activityChange)
    }

    DesktopWatcher {
        id: desktopWatcher
        enabled: prefs.idle.mode === "glances" && (prefs.idle.desktops || prefs.idle.activityChange || prefs.idle.desktopChange)
    }

    DodgeWatcher {
        id: dodgeWatcher
        // Also over full-screen apps, for the edge above the island.
        enabled: prefs.behaviour.dodgeWindows || prefs.behaviour.fullScreenEdge
        onDesktopSwitched: island.desktopSwitched()
    }

    // Under the island, which grows out over it.
    EdgeGlow {
        // Over the notifications' popups while they have the island's place.
        z: island.displaced ? 3 : 0
        x: island.restingRect.x - 40
        width: island.restingRect.width + 80
        active: island.edgeGlow
        duration: island.revealDelay
        color: island.palette.accent
    }

    CameraWatcher {
        id: cameraWatcher
        enabled: prefs.show.privacy
    }

    // Plasma's Caps Lock and Num Lock boxes go with its other on-screen boxes when levels are on, so these take their place.
    CapsLockWatcher {
        id: capsLockWatcher
        enabled: prefs.show.levels
        onCapsLockPressed: if (root.levelsReady && !island.open)
            root.alert({ kind: "capslock", on: on }, 1500)
        onNumLockPressed: if (root.levelsReady && !island.open)
            root.alert({ kind: "numlock", on: numLock }, 1500)
    }

    // Plasma's own box and popups go away while the island shows the same thing.
    readonly property bool islandLevels: prefs.show.levels
    readonly property bool islandNotifications: prefs.show.notifications
    onIslandLevelsChanged: PlasmaSettings.setOsdEnabled(!islandLevels)
    onIslandNotificationsChanged: if (root.overhears) PlasmaSettings.setPopupsEnabled(!islandNotifications)

    // Volume reports a burst of changes while the sound devices load at startup.
    property bool levelsReady: false
    Timer {
        interval: 3000
        running: true
        onTriggered: root.levelsReady = true
    }
    // Not shown for the first reading at startup, only for a real plug or unplug.
    readonly property bool plugged: SystemStatus.charging
    onPluggedChanged: if (levelsReady && prefs.show.power && !island.open)
        root.alert({ kind: "power", value: SystemStatus.battery, plugged: plugged }, 3000)
    // outputs: every output in use, when it's a volume; with more than one, each gets a row.
    function showLevel(kind, value, muted, outputs, changed) {
        if (levelsReady && prefs.show.levels && !island.open)
            root.alert({ kind: kind, value: value, muted: muted, outputs: outputs || [], changed: changed === undefined ? -1 : changed }, 1500)
    }
    Connections {
        target: soundSource
        function onLevelChanged(output) {
            root.showLevel("volume", output.volume / 65536 * 100, output.muted, L.volumeRows(soundSource.usedOutputs, output), output.index)
        }
    }

    // Several timers at once; the island shows the one that ends first.
    TimersModel {
        id: timerModel
        onFinished: t => {
            const m = L.timerDoneMessage(t.name, t.lengthMs)
            Notifier.timerDone(m.title, m.body)
        }
        onPhaseFinished: (t, ended, next) => {
            const m = L.pomodoroMessage(ended, next, next === "work" ? t.workMinutes : next === "longBreak" ? t.longBreakMinutes : t.breakMinutes)
            Notifier.timerDone(m.title, m.body)
        }
    }

    WeatherSource {
        id: weatherSource
        override: prefs.weather.city !== ""
            ? { latitude: prefs.weather.latitude, longitude: prefs.weather.longitude, city: prefs.weather.city }
            : null
        fahrenheit: prefs.weather.fahrenheit
    }

    // Public holidays and festivals, from Google's calendar for the chosen country.
    readonly property string holidayCountry: L.holidayCountry(prefs.calendar.holidays, Qt.locale().name)
    CalendarSource {
        id: holidaySource
        urls: root.holidayCountry ? [L.holidayUrl(root.holidayCountry)] : []
        refreshMinutes: 24 * 60
    }

    CalendarSource {
        id: calendarSource
        urls: L.toList(prefs.calendar.icsUrls).filter(u => !L.toList(prefs.calendar.disabled).includes(u))
        refreshMinutes: prefs.calendar.refreshMinutes
    }

    LyricsSource {
        id: lyricsSource
        enabled: prefs.behaviour.lyrics
        // The pill asks too, while it shows the current line in place of the title.
        wantedPill: island.wantsLyrics
        off: L.toList(prefs.behaviour.lyricSourcesOff)
        artist: source.player ? source.player.artist || "" : ""
        title: source.player ? source.player.track || "" : ""
        album: source.player ? source.player.album || "" : ""
        lengthUs: source.player ? source.player.length || 0 : 0
    }

    CoverColor {
        id: coverColor
        source: prefs.style.coverTint ? source.artUrl : ""
    }

    // Stands in for a cover, or for a thumbnail until it has loaded. The site is only asked when
    // there's no cover.
    SiteIcons {
        id: siteIcons
        site: prefs.behaviour.coverLookup && source.player !== null && !source.hasCover ? source.site : ""
    }

    PlayerSource {
        id: source
        onSiteWanted: (identity, title) => MprisSeeks.askSite(identity, title)
        players: mpris.list
        pauseTimeoutMs: prefs.behaviour.pausedMinutes * 60000
        coverLookup: prefs.behaviour.coverLookup
    }

    // A song starting over (repeat one, previous) seeks to 0, which Plasma doesn't pass on when its
    // copy of the position already reads 0; the player's own Seeked signal is taken straight.
    Connections {
        target: MprisSeeks
        function onSeeked(identity, title, position) {
            if (source.player && source.player.identity === identity && (source.player.track || "") === title)
                island.songClock.moveTo(position)
        }
        // A new song can take a moment to start after it says it's at 0:00, and a player can stall,
        // so the counted time is checked against the player's own while it's shown. Smaller
        // differences are left alone, so the time never twitches.
        function onSiteRead(identity, title, site, thumbnail) { source.setSite(identity, title, site, thumbnail) }
        function onPositionRead(identity, title, position) {
            if (source.player && source.player.identity === identity && (source.player.track || "") === title
                    && L.positionKnown(position, source.player.length || 0))
                island.songClock.read(position)
        }
    }
    Timer {
        interval: 2000
        repeat: true
        triggeredOnStart: true
        running: island.songClock.active && island.songClock.player !== null
        onTriggered: if (source.player) MprisSeeks.askPosition(source.player.identity || "", source.player.track || "")
    }

    Island {
        id: island
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: shift
        screenMiddle: root.width / 2 - x
        centered: prefs.idle.centered
        // The pill floats a little below the screen edge. Below notifications, everything floats.
        y: 6 * island.pillAmount + lowered
        displaced: stack.count > 0
        // Below the notifications: an alert, its menu or the tour. Closed, it goes up off the screen
        // instead (offTop), and they come over the open panel.
        readonly property bool belowNotifications: displaced && !closedMode && mode !== "open"
        lowered: belowNotifications ? stack.lowest + 8 : 0
        z: overNotifications ? 2 : 0
        // Only moves where it can be seen; the closed pill is folded away then.
        Behavior on lowered {
            enabled: !island.closedMode
            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
        }
        pill: prefs.style.look === "pill" || belowNotifications
        palette.accent: prefs.style.accent
        player: source.player
        playerChoices: source.choices
        onPlayerPicked: p => source.pin(p)
        onVolumeStep: steps => {
            const out = soundSource.defaultOutput
            if (!out)
                return
            const v = L.volumeAfterSteps(out.volume, steps, 65536)
            const muted = L.mutedAfter(v, out.muted, steps > 0)
            out.volume = v
            if (muted !== out.muted)
                out.muted = muted
        }
        artUrl: source.artUrl
        siteIcon: siteIcons.icon.toString()
        lightTheme: prefs.style.theme === "light" || (prefs.style.theme === "system" && Kirigami.Theme.backgroundColor.hslLightness > 0.5)
        customColor: prefs.style.color || "transparent"
        fillOpacity: L.islandOpacity(prefs.style.opacity, prefs.style.translucent) / 100
        blurBehind: prefs.style.translucent
        onTranslucentChanged: root.updateBlur()
        onBlurBehindChanged: root.updateBlur()
        audioLevel: prefs.style.liveBars ? soundSource.outputLevel : -1
        pillLyrics: prefs.behaviour.pillLyrics
        activityPills: prefs.behaviour.activityPills
        coverTinted: coverColor.valid
        coverTint: coverColor.valid ? coverColor.color : "transparent"
        timer: timerModel.soonest
        timers: timerModel
        weather: weatherSource
        calendar: calendarSource
        sound: soundSource
        micApps: prefs.show.privacy ? soundSource.recorders : []
        jobs: jobsModel.summary
        cameraApps: cameraWatcher.apps
        onNotificationClicked: (entry, origin) => WindowActivator.activate(entry, WindowActivator.originHint(origin), true)
        onNotificationAction: (serverId, key, entry, origin) => {
            if (overhearing.object)
                overhearing.object.invokeAction(serverId, key)
            // The app gets the click but can't raise itself on Wayland; bring its window forward
            // once it has switched to the right tab or chat.
            if (key === "default" && entry)
                Qt.callLater(() => activateLater.activateSoon(entry, origin))
        }
        onLinkRequested: url => Qt.openUrlExternally(url)
        clipboard: plasmaClipboard.active ? plasmaClipboard : clipboardHistory
        notes: notesStore
        todos: todoStore
        lyrics: lyricsSource
        holidays: holidaySource
        observances: prefs.calendar.observances
        onTodoDone: id => todoStore.setDone(id, true)
        history: history
        newNotifications: history.newCount
        onNotificationsLeft: history.leave()
        liveNotes: root.hosting ? root.host.live : ({})
        noteSession: root.hosting ? root.host.session : ""
        noteSettings: root.hosting ? appNotifySettings : null
        noteRules: root.noteRules
        onNoteAppRuleToggled: (row, option, on) => root.setNoteApp(row, option, on)
        onNoteTitleRuleToggled: (row, option, on) => root.setNoteTitle(row, option, on)
        // As on its popup, for as long as KDE has the notification: some apps open settings of their
        // own. After that, the page KDE would open. The panel would be in front of it.
        onNoteConfigured: row => {
            island.open = false
            const id = row.hostId
            if (root.hosting && id && row.session === root.host.session && (root.host.live[id] || root.host.shown[id])) {
                root.host.configure(id)
            } else {
                hostService.openKdeSettings(row.desktopEntry || "", row.service || "", row.event || "")
                activateLater.activateSoon("systemsettings", "")
            }
        }
        // The panel would be in front of the file picker.
        onNoteSoundRequested: (service, event) => {
            island.open = false
            root.soundPicker = soundPickerComponent.createObject(null, { service: service, event: event })
            root.soundPicker.open()
        }
        onNoteActivated: hostId => root.openNote(hostId)
        onNoteActionClicked: (hostId, key) => {
            root.host.act(hostId, key)
            root.afterNote(hostId)
        }
        onNoteReplied: (hostId, text) => {
            root.host.reply(hostId, text)
            root.afterNote(hostId)
        }
        onNoteClosed: hostId => {
            root.host.close(hostId)
            stack.remove(hostId)
        }
        jobControls: Object.assign({}, plasmaHelper.jobs, L.printControls(printJobs.jobs))
        onJobControlled: (id, action) => {
            if (id.startsWith("print-"))
                printJobs.control(Number(id.slice(6)), action)
            else
                plasmaHelper.control(id, action)
        }
        links: L.parseLinks(prefs.tools.links)
        colors: L.toList(prefs.tools.colors)
        onColorPickRequested: SystemStatus.pickColor()
        onCopyRequested: text => clipboardHistory.copyText(text)
        pageLayout: L.pageLayout(prefs.panel.pages)
        pagesOff: L.toList(prefs.panel.pagesOff)
        recentPages: L.recentPages(prefs.panel.recentPages, prefs.panel.extraTool)
        onPagesUsed: recent => prefs.panel.recentPages = JSON.stringify(recent)
        focus: true
        closeOnFocusLost: prefs.behaviour.closeOnFocusLost
        barHeight: prefs.shape.height
        wantedLine: prefs.idle.lineHeight
        idleWidth: prefs.shape.idleWidth
        compactWidth: prefs.shape.compactWidth
        cornerRadius: prefs.shape.radius
        earSize: prefs.shape.ears
        cycleInterval: prefs.behaviour.cycleSeconds * 1000
        swipeHold: prefs.behaviour.swipeHoldSeconds * 1000
        openOnHover: prefs.behaviour.openOnHover
        idleScroll: prefs.behaviour.idleScroll
        hideOverrideScroll: prefs.behaviour.hideOverride
        debugLogging: prefs.behaviour.debugLog
        dodge: prefs.behaviour.dodgeWindows
        miniWhenHidden: prefs.behaviour.miniWhenHidden
        miniShows: prefs.behaviour.miniShows || "time"
        miniApproach: prefs.behaviour.miniApproach
        miniRetreat: prefs.behaviour.miniRetreat
        pointer: dodgeWatcher.pointer
        fullScreenEdge: prefs.behaviour.fullScreenEdge
        windowsBehind: dodgeWatcher.windows
        edgeX: dodgeWatcher.edgeX
        revealDelay: prefs.behaviour.revealDelay
        onTuckedChanged: root.traceStep(tucked ? "hidden" : "shown")
        onEdgeGlowChanged: root.traceStep(edgeGlow ? "edge glow on" : "edge glow off")
        quickHidden: L.toList(prefs.quickButtons.hidden)
        quickOrder: L.quickOrder(prefs.quickButtons.order)
        panelTime: prefs.panel.time
        panelDate: prefs.panel.date
        battery: SystemStatus.battery
        charging: SystemStatus.charging
        batteryState: SystemStatus.batteryState
        batteryMinutes: SystemStatus.batteryMinutes
        batteries: SystemStatus.batteries
        idleMode: prefs.idle.mode
        glances: ({ events: prefs.idle.events, battery: prefs.idle.battery, time: prefs.idle.time, weather: prefs.idle.weather, updates: prefs.idle.updates, todo: prefs.idle.todo, meetings: prefs.show.meetings,
                    activity: prefs.idle.activity, desktops: prefs.idle.desktops, volumes: prefs.idle.volumes, activityChange: prefs.idle.activityChange, desktopChange: prefs.idle.desktopChange, notifications: prefs.idle.notifications,
                    batteryLow: prefs.idle.batteryLow, deviceLow: prefs.idle.deviceLow, batteryCharging: prefs.idle.batteryCharging, batteryPlugged: prefs.idle.batteryPlugged,
                    jobsOverride: prefs.idle.jobsOverride })
        pills: ({ music: prefs.idle.musicPill, timer: prefs.idle.timerPill, jobs: prefs.idle.jobsPill })
        glanceLayout: L.glanceLayout(prefs.idle.layout)
        previewGlances: settingsWindow.visible && settingsWindow.glancePreview
        busyOutputs: soundSource.busyOutputs
        kdeActivity: activityWatcher.activity
        activityNames: activityWatcher.names
        onActivitySwitcherRequested: activityWatcher.openSwitcher()
        desktops: desktopWatcher.desktops
        onDesktopPicked: id => desktopWatcher.switchTo(id)
        updates: updatesWatcher.count
        updatePackages: updatesWatcher.packages
        aurUpdates: updatesWatcher.aurCount
        aurPackages: updatesWatcher.aurPackages
        aurHelper: updatesWatcher.aurHelper
        btDevices: btWatcher.devices
        bluetooth: btWatcher
        onUpgradeRequested: root.checkOpened(updatesWatcher.upgrade(prefs.behaviour.terminal))
        onAurUpgradeRequested: root.checkOpened(updatesWatcher.upgradeAur(prefs.behaviour.terminal))
        updater: islandUpdater
        onIslandUpgradeRequested: {
            islandUpdater.update(prefs.behaviour.terminal)
            root.checkOpened(islandUpdater.state === "updating")
        }
        idleAnimation: prefs.idle.animation || "builtin:aurora"
        animateOnHoverOnly: prefs.idle.animateOnHoverOnly
        userIdle: SystemStatus.userIdle
        onSettingsRequested: root.showSettings()
        onTourFinished: prefs.behaviour.tourSeen = true
        dnd: SystemStatus.dnd
        onMenuAction: key => {
            if (key === "dnd-hour") {
                SystemStatus.setDnd(true, 60)
                // KDE's own setting has the end time in it.
                if (!root.hosting)
                    dndHour.restart()
            } else if (key === "dnd-off") {
                dndHour.stop()
                SystemStatus.setDnd(false)
            } else if (key === "settings") {
                root.showSettings()
            }
        }
        onPressedForTrace: root.traceStep("click")
        onPanelReady: {
            root.traceStep("panel built")
            root.traceFrame = root.trace
        }
        onOpenChanged: if (!open) {
            root.traceStep("closed")
        } else {
            // Focus lost before it opened has nothing to do with it.
            focusCheck.stop()
            plasmaClipboard.refresh()
            root.traceStep("open")
            SystemStatus.refresh()
            calendarSource.refreshIfStale()
        }
        onInputRectChanged: root.updateInputRegion()
        onInputExtraChanged: root.updateInputRegion()
        onOutlineChanged: root.updateBlur()
        onBlurShowsChanged: root.updateBlur()
        coveredByFullScreen: fullScreen.active
    }

    // Over the island, which keeps out of their way. Only used while the island hosts them.
    NotificationStack {
        id: stack
        width: root.width
        height: root.height
        palette.window: island.theme.window
        palette.windowText: island.theme.windowText
        palette.text: island.theme.text
        palette.placeholderText: island.theme.placeholderText
        palette.mid: island.theme.mid
        palette.base: island.theme.base
        palette.alternateBase: island.theme.alternateBase
        palette.button: island.theme.button
        palette.dark: island.theme.dark
        palette.accent: prefs.style.accent
        // From the theme: reading the palette here is a binding loop. Solid over the open panel,
        // which would show through.
        fill: Qt.alpha(island.theme.window, island.open ? 1 : island.fillOpacity)
        edge: island.lightLook ? Qt.rgba(0, 0, 0, 0.14) : "transparent"
        pill: prefs.style.look === "pill"
        earSize: prefs.shape.ears
        home: island.mini ? Qt.size(island.sizes.mini.w, island.sizes.mini.h) : Qt.size(island.restingRect.width, island.barHeight)
        usualTime: root.hosting ? root.host.popupTimeout : 5000
        showTimeLeft: !root.hosting || root.host.showTimeLeft
        // Over the island, the open panel too.
        away: false
        onMoved: Qt.callLater(root.updateInputRegion)
        onClicked: id => {
            root.markRead(id)
            root.openNote(id)
        }
        onActionClicked: (id, key) => {
            root.markRead(id)
            root.host.act(id, key)
            root.afterNote(id)
        }
        onReplied: (id, text) => {
            root.markRead(id)
            root.host.reply(id, text)
            root.afterNote(id)
        }
        onExpanded: id => root.markRead(id)
        onClosed: id => {
            root.host.close(id)
            stack.remove(id)
        }
        // Up reads it, as a click would; down leaves it among the new ones, as its X does.
        onSwiped: (id, read) => {
            if (read)
                root.markRead(id)
            root.host.close(id)
            stack.remove(id)
        }
        onConfigured: id => root.host.configure(id)
        appSettings: root.hosting ? appNotifySettings : null
        noteRules: root.noteRules
        onAppRuleToggled: (note, option, on) => root.setNoteApp(note, option, on)
        onTitleRuleToggled: (note, option, on) => root.setNoteTitle(note, option, on)
        onTimedOut: id => {
            root.host.expire(id)
            stack.remove(id)
        }
        onLinkRequested: url => Qt.openUrlExternally(url)
        onMoreRequested: root.showNotifications()
    }

    // Typed replies need the keyboard too: a click on a notification that takes one gives it.
    readonly property bool wantsKeyboard: island.wantsKeyboard || stack.wantsKeyboard
    readonly property bool takesKeyboard: island.wantsKeyboard && island.takesKeyboard
    onWantsKeyboardChanged: InputRegion.setKeyboard(root, wantsKeyboard, takesKeyboard)
    onTakesKeyboardChanged: InputRegion.setKeyboard(root, wantsKeyboard, takesKeyboard)
    // In front of everything, windows kept above others included, when it can come out over
    // full-screen apps (Settings → General → Hiding); otherwise only while it shows over one.
    readonly property bool wantsFront: prefs.behaviour.fullScreenEdge || island.wantsFront || (fullScreen.active && stack.front)
    onWantsFrontChanged: InputRegion.setLayer(root, wantsFront)

    // The tour waits until startup's burst of alerts is over.
    Timer {
        interval: 4000
        running: !prefs.behaviour.tourSeen
        onTriggered: island.startTour()
    }

    Timer {
        id: activateLater
        interval: 200
        property string entry
        property string origin
        function activateSoon(e, o) {
            entry = e
            origin = o
            restart()
        }
        onTriggered: WindowActivator.activate(entry, WindowActivator.originHint(origin))
    }

    function showSettings() {
        terminals.refresh()
        settingsWindow.show()
        settingsWindow.raise()
        settingsWindow.requestActivate()
    }
    // "Pause notifications for 1 hour" from the pill's menu.
    Timer {
        id: dndHour
        interval: 3600000
        onTriggered: SystemStatus.setDnd(false)
    }
    // Turned off elsewhere (Plasma's tray): the hour is over, so it can't end a later pause.
    Connections {
        target: SystemStatus
        function onChanged() { if (!SystemStatus.dnd) dndHour.stop() }
    }

    // A backstop for the charge level; plugging in and pulling the charger arrive from UPower at once.
    Timer {
        interval: 20000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: SystemStatus.refreshBattery()
    }

    // Plasma's edit mode puts its toolbar where the island sits. It sends no change signal, so ask once a second.
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: SystemStatus.refreshEditMode()
    }

    Connections {
        target: SystemStatus
        function onChanged() {
            if (root.visible === SystemStatus.editMode) {
                island.open = false
                root.visible = !SystemStatus.editMode
                root.updateRegions()
            }
        }
        function onAboutToScreenshot() { island.open = false }
        function onColorPicked(hex) {
            prefs.tools.colors = L.pushColor(L.toList(prefs.tools.colors), hex)
            clipboardHistory.copyText(L.colorFormats(hex).hex)
            root.alert({ kind: "color", value: hex }, 2500)
        }
        function onBrightnessChanged(percent) { root.showLevel("brightness", percent, false) }
    }

    Component.onCompleted: {
        AppConfig.writeIcon(iconAccent)
        // The first To-Do version's list, moved over once.
        todoStore.importLegacy()
        updateRegions()
        PlasmaSettings.setOsdEnabled(!islandLevels)
        started = true
        if (overhears)
            PlasmaSettings.setPopupsEnabled(!islandNotifications)
        root.followHost()
    }
}
