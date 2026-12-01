import QtQuick
import org.kde.notificationmanager as NM
import org.kde.plasma.workspace.dbus as DBus

// Pausing, resuming and cancelling jobs, such as file copies. Plasma's taskbar holds the job
// service, so they can only be reached from in here: this tells the island which ones it can
// control, and does what's clicked there. See src/plasmahelper.h for the other side.
Item {
    id: helper
    visible: false

    // Goes up when the messages change, so that an older half isn't misunderstood.
    readonly property int protocol: 1
    readonly property string service: "io.github.alnyz.DynamicIsland"
    readonly property string path: "/PlasmaHelper"
    readonly property string iface: "io.github.alnyz.DynamicIsland.PlasmaHelper"
    readonly property alias connected: island.registered
    // What the island was last told. Progress isn't in it, so a running copy doesn't send anything.
    property string told: ""

    NM.Notifications {
        id: jobs
        // Never anything but jobs. Notifications are on by default, and turning jobs on while they
        // are claims them, which would take them from the island: inside Plasma that's by force.
        // Which of two properties is set first isn't certain, so jobs wait until this one is made.
        showNotifications: false
        Component.onCompleted: showJobs = true
        showExpired: true
        showDismissed: true
        groupMode: NM.Notifications.GroupDisabled
        onDataChanged: soon.start()
        onRowsInserted: soon.start()
        onRowsRemoved: soon.start()
        onModelReset: soon.start()
    }

    function find(id) {
        for (let row = 0; row < jobs.rowCount(); ++row)
            if (String(jobs.data(jobs.index(row, 0), NM.Notifications.IdRole)) === id)
                return jobs.index(row, 0)
        return null
    }
    function send(again) {
        if (!island.registered)
            return
        const list = []
        for (let row = 0; row < jobs.rowCount(); ++row) {
            const get = role => jobs.data(jobs.index(row, 0), role)
            const state = get(NM.Notifications.JobStateRole)
            if (get(NM.Notifications.TypeRole) !== NM.Notifications.JobType || state === NM.Notifications.JobStateStopped)
                continue
            list.push({ id: String(get(NM.Notifications.IdRole)), canPause: !!get(NM.Notifications.SuspendableRole),
                        canCancel: !!get(NM.Notifications.KillableRole), paused: state === NM.Notifications.JobStateSuspended })
        }
        const message = JSON.stringify({ protocol: protocol, jobs: list })
        if (message === told && !again)
            return
        told = message
        DBus.SessionBus.asyncCall({ service: service, path: path, iface: iface, member: "update",
                                    arguments: [new DBus.string(message)], signature: "(s)" })
    }

    // Changes come in bursts. Not restarted by each, or a steady stream of them would put it off for good.
    Timer {
        id: soon
        interval: 100
        onTriggered: helper.send(false)
    }
    DBus.DBusServiceWatcher {
        id: island
        busType: DBus.BusType.Session
        watchedService: helper.service
        // A new island knows nothing yet.
        onRegisteredChanged: if (registered) Qt.callLater(helper.send, true)
    }
    DBus.SignalWatcher {
        busType: DBus.BusType.Session
        service: helper.service
        path: helper.path
        iface: helper.iface
        // The name can be there a moment before what's behind it.
        function dbusready() { helper.send(true) }
        function dbusjobAction(id, action) {
            const job = helper.find(String(id))
            if (!job)
                return
            switch (String(action)) {
            case "pause": jobs.suspendJob(job); break
            case "resume": jobs.resumeJob(job); break
            case "cancel": jobs.killJob(job); break
            }
        }
    }
}
