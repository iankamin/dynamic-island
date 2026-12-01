import QtQuick
import org.kde.notificationmanager as NM
import "../../plasma/helper/contents/ui"

// Plasma with its Notifications widget off: the taskbar's hold on jobs, and the real helper widget.
Item {
    id: root
    // The taskbar uses the job model alone, from C++; this is as close as QML gets.
    NM.Notifications { id: taskbar; showNotifications: false; Component.onCompleted: showJobs = true }
    Jobs { id: jobs }
    // Turning the Notifications widget back on.
    property var widget: null
    Component { id: widgetComp; NM.Notifications { showNotifications: true; showJobs: true } }
    function command(name, json) {
        if (name === "widget") root.widget = widgetComp.createObject(root)
        return JSON.stringify({ valid: NM.Server.valid, jobs: taskbar.rowCount(), connected: jobs.connected })
    }
}
