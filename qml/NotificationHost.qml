import QtQuick
import org.kde.notificationmanager as NM
import "logic.js" as L

// Hosts notifications with KDE's own library, the one Plasma's widget uses, and follows KDE's
// notification settings. Making the models below claims both services, so Main.qml only loads this
// once both are free. What it says about a notification is a plain object (see describe()).
Item {
    id: host
    visible: false

    // For bringing an app's window forward when it's clicked.
    property var window: null

    readonly property bool valid: NM.Server.valid
    readonly property int popupTimeout: settings.popupTimeout
    readonly property bool showTimeLeft: settings.showPopupTimeout
    readonly property bool jobsShown: settings.jobsInNotifications
    readonly property bool quietInFullScreen: settings.inhibitNotificationsWhenFullscreen
    // Ids start over with the island, so saved notifications say which run they're from.
    readonly property string session: String(Date.now())
    // Everything that can still be clicked or answered, by id; some of it has left the screen.
    property var live: ({})
    // The island's own rules for titles from an app (L.noteRule()), on top of KDE's for the app.
    property var noteRules: ({})
    // Whether one will be kept in history, as its card shows: KDE's settings and the island's rule.
    function keeps(note, rule) {
        return !note.transient && rule.history && find(past, note.id) >= 0
    }

    // Do not disturb, worked out as Plasma's widget does.
    property int clock: 0
    readonly property bool inhibited: {
        clock
        const until = settings.notificationsInhibitedUntil
        return (!isNaN(until.getTime()) && Date.now() < until.getTime())
            || settings.notificationsInhibitedByApplication
            || (settings.inhibitNotificationsWhenFullscreen && settings.fullscreenFocused)
            || (settings.inhibitNotificationsWhenScreensMirrored && settings.screensMirrored)
    }
    onInhibitedChanged: {
        // First, so the summary isn't counted as one that came during it.
        NM.Server.inhibited = inhibited
        if (inhibited)
            popups.hideInhibitionSummary()
        else
            popups.showInhibitionSummary(settings.lowPriorityHistory ? NM.Notifications.LowUrgency : NM.Notifications.NormalUrgency,
                                         settings.historyBlacklistedApplications, settings.historyBlacklistedServices)
    }
    // Looks again when its time is up, at least daily, as longer timers can't be set.
    Timer {
        running: true
        interval: {
            host.clock
            const left = settings.notificationsInhibitedUntil.getTime() - Date.now()
            return left > 0 ? Math.min(left + 50, 86400000) : 86400000
        }
        onTriggered: {
            ++host.clock
            restart()
        }
    }

    // A notification to show, one that changed, and one that shouldn't be shown any more.
    signal added(var note)
    signal changed(var note)
    signal removed(string id)
    // One for the history, as KDE's settings allow. note.replaces is 1 for an update.
    signal recorded(var note)
    // The summary after do not disturb was clicked.
    signal historyRequested()

    function act(id, key) { on(id, (model, at, close) => model.invokeAction(at, key, close)) }
    function activate(id) { on(id, (model, at, close) => model.invokeDefaultAction(at, close)) }
    function reply(id, text) { on(id, (model, at, close) => model.reply(at, text, close)) }
    function close(id) { on(id, (model, at) => model.close(at)) }
    function configure(id) { on(id, (model, at) => model.configure(at)) }
    // Its time is up. Like in Plasma, one with something left to click stays usable in the history.
    function expire(id) {
        on(id, (model, at, close, note) => {
            if (note.resident || (note.usable && !note.transient))
                model.setData(at, true, NM.Notifications.ExpiredRole)
            else
                model.expire(at)
        })
    }
    // Do not disturb, for so many minutes, or with 0 until it's turned off (a year, as in Plasma).
    function silence(minutes) {
        settings.notificationsInhibitedUntil = new Date(Date.now() + (minutes > 0 ? minutes * 60000 : 365 * 86400000))
        settings.save()
        ++clock
    }
    // Turned off by hand, which also ends the apps' own.
    function stopInhibiting() {
        settings.notificationsInhibitedUntil = undefined
        settings.revokeApplicationInhibitions()
        settings.fullscreenFocused = false
        settings.screensMirrored = false
        settings.save()
        ++clock
    }

    NM.Settings {
        id: settings
        onNotificationsInhibitedUntilChanged: ++host.clock
    }

    NM.Notifications {
        id: popups
        showNotifications: true
        showJobs: false
        showExpired: false
        showDismissed: false
        showAddedDuringInhibition: false
        groupMode: NM.Notifications.GroupDisabled
        blacklistedDesktopEntries: settings.popupBlacklistedApplications
        blacklistedNotifyRcNames: settings.popupBlacklistedServices
        whitelistedDesktopEntries: host.inhibited ? settings.doNotDisturbPopupWhitelistedApplications : []
        whitelistedNotifyRcNames: host.inhibited ? settings.doNotDisturbPopupWhitelistedServices : []
        urgencies: {
            let allowed = 0
            if (!host.inhibited || settings.criticalPopupsInDoNotDisturbMode)
                allowed |= NM.Notifications.CriticalUrgency
            if (!host.inhibited)
                allowed |= NM.Notifications.NormalUrgency
            if (!host.inhibited && settings.lowPriorityPopups)
                allowed |= NM.Notifications.LowUrgency
            return allowed
        }
        window: host.window
        onShowNotificationsRequested: host.historyRequested()
    }
    NM.Notifications {
        id: past
        showNotifications: true
        showJobs: false
        showExpired: true
        showDismissed: true
        groupMode: NM.Notifications.GroupDisabled
        blacklistedDesktopEntries: settings.historyBlacklistedApplications
        blacklistedNotifyRcNames: settings.historyBlacklistedServices
        urgencies: NM.Notifications.CriticalUrgency | NM.Notifications.NormalUrgency
                   | (settings.lowPriorityHistory ? NM.Notifications.LowUrgency : 0)
        window: host.window
    }

    function describe(model, row) {
        const at = model.index(row, 0)
        const get = role => model.data(at, role)
        if (get(NM.Notifications.TypeRole) !== NM.Notifications.NotificationType)
            return null
        const names = Array.from(get(NM.Notifications.ActionNamesRole) || [])
        const labels = Array.from(get(NM.Notifications.ActionLabelsRole) || [])
        const urgency = get(NM.Notifications.UrgencyRole)
        const time = role => {
            const t = get(role)
            return t && t.getTime && !isNaN(t.getTime()) ? t.getTime() : 0
        }
        const note = {
            id: String(get(NM.Notifications.IdRole)),
            title: get(NM.Notifications.SummaryRole) || "",
            body: L.noteBody(get(NM.Notifications.BodyRole)),
            app: get(NM.Notifications.ApplicationNameRole) || "",
            appIcon: get(NM.Notifications.ApplicationIconNameRole) || "",
            origin: get(NM.Notifications.OriginNameRole) || "",
            icon: get(NM.Notifications.IconNameRole) || "",
            image: get(NM.Notifications.ImageRole),
            desktopEntry: get(NM.Notifications.DesktopEntryRole) || "",
            service: get(NM.Notifications.NotifyRcNameRole) || "",
            // The kind of notification it is, as listed in the service's events.
            event: String((get(NM.Notifications.HintsRole) || {})["x-kde-eventId"] || ""),
            urgency: urgency === NM.Notifications.CriticalUrgency ? 2 : urgency === NM.Notifications.LowUrgency ? 0 : 1,
            // -1 for the usual time, 0 to stay.
            timeout: get(NM.Notifications.TimeoutRole),
            buttons: names.map((key, i) => ({ key: key, label: labels[i] || key })),
            hasDefault: !!get(NM.Notifications.HasDefaultActionRole),
            hasReply: !!get(NM.Notifications.HasReplyActionRole),
            replyLabel: get(NM.Notifications.ReplyActionLabelRole) || "",
            replyHint: get(NM.Notifications.ReplyPlaceholderTextRole) || "",
            replySend: get(NM.Notifications.ReplySubmitButtonTextRole) || "",
            files: Array.from(get(NM.Notifications.UrlsRole) || []).map(String),
            configurable: !!get(NM.Notifications.ConfigurableRole),
            resident: !!get(NM.Notifications.ResidentRole),
            transient: !!get(NM.Notifications.TransientRole),
            created: time(NM.Notifications.CreatedRole),
            updated: time(NM.Notifications.UpdatedRole)
        }
        note.usable = note.hasDefault || note.hasReply || note.buttons.length > 0
        // In front of a full-screen app, as Plasma decides it.
        note.front = note.urgency === 2 || (note.urgency === 1 && !quietInFullScreen)
        note.stamp = JSON.stringify([note.title, note.body, note.icon, note.created, note.updated, note.buttons, note.hasDefault, note.hasReply, note.files, note.timeout])
        return note
    }
    function all(model) {
        const notes = []
        for (let i = 0; i < model.rowCount(); ++i) {
            const note = describe(model, i)
            if (note)
                notes.push(note)
        }
        return notes.sort((a, b) => a.created - b.created || Number(a.id) - Number(b.id))
    }
    function find(model, id) {
        for (let i = 0; i < model.rowCount(); ++i)
            if (String(model.data(model.index(i, 0), NM.Notifications.IdRole)) === id)
                return i
        return -1
    }
    function on(id, what) {
        for (const model of [popups, past]) {
            const row = find(model, id)
            if (row < 0)
                continue
            const note = describe(model, row)
            what(model, model.index(row, 0), note.resident ? NM.Notifications.None : NM.Notifications.Close, note)
            return
        }
    }

    // What was last told, by id.
    property var shown: ({})
    property var kept: ({})
    // The models change a row at a time, and can move rows; looking at all of it at once is simpler.
    function look() {
        const now = all(popups), before = shown, next = {}
        for (const note of now)
            next[note.id] = note
        shown = next
        for (const id in before) {
            if (next[id])
                continue
            // Still there but not to be shown, as when do not disturb comes on: the library times it again.
            popups.startTimeout(Number(id))
            removed(id)
        }
        for (const note of now) {
            const old = before[note.id]
            const rule = L.noteRule(noteRules, note)
            note.kept = keeps(note, rule)
            if (!old) {
                const at = popups.index(find(popups, note.id), 0)
                // KDE's settings page lists the apps that have shown one. Those with events of their own are there already.
                if (note.desktopEntry && !note.service) {
                    settings.registerKnownApplication(note.desktopEntry)
                    settings.save()
                }
                // The island's rule for its title can keep it off the screen, or out of do not disturb.
                if (!rule.popup || (inhibited && !rule.dnd)) {
                    expire(note.id)
                    continue
                }
                // The cards time it: it may have to wait for room first.
                popups.stopTimeout(at)
                popups.playSoundHint(at)
                added(note)
            } else if (old.stamp !== note.stamp || old.kept !== note.kept) {
                popups.stopTimeout(popups.index(find(popups, note.id), 0))
                changed(note)
            }
        }

        const usable = {}, nextKept = {}
        for (const note of all(past)) {
            nextKept[note.id] = note.stamp
            if (note.usable)
                usable[note.id] = note
            if (note.transient)
                continue
            // The island's rule for its title can keep it out, or out of the count of new ones.
            const rule = L.noteRule(noteRules, note)
            if (!rule.history)
                continue
            const old = kept[note.id]
            if (old === undefined)
                recorded(Object.assign({ replaces: 0, badge: rule.badge }, note))
            else if (old !== note.stamp && note.updated > 0 && !JSON.parse(old).includes(note.updated))
                recorded(Object.assign({ replaces: 1, badge: rule.badge }, note))
        }
        kept = nextKept
        // Ones whose app's popups are shown but that its history leaves out can be used while they're up.
        for (const id in next)
            if (next[id].usable)
                usable[id] = next[id]
        live = usable
    }
    Timer {
        id: soon
        interval: 0
        onTriggered: host.look()
    }
    component Follow: Connections {
        function onRowsInserted() { soon.restart() }
        function onRowsRemoved() { soon.restart() }
        function onDataChanged() { soon.restart() }
        function onLayoutChanged() { soon.restart() }
        function onModelReset() { soon.restart() }
    }
    Follow { target: popups }
    Follow { target: past }

    Component.onCompleted: {
        NM.Server.inhibited = inhibited
        soon.restart()
    }
}
