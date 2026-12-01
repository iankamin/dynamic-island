import QtQuick
import org.kde.notificationmanager as NM

// What KDE's notification settings page checks before it enables its controls, from its own process.
QtObject {
    readonly property var owner: NM.Server.currentOwner
    function command(name, json) {
        return JSON.stringify({ available: owner.status === NM.ServerInfo.Running && owner.vendor === "KDE" && owner.name === "Plasma",
                                vendor: owner.vendor, name: owner.name, version: owner.version })
    }
}
