import QtQuick
import IslandTest
import "../../qml"

// The real host, loaded the way Main.qml does, with the real cards in front of it.
Window {
    id: root
    width: 1366
    height: 460
    visible: true

    property var log: []
    property int dnd: 0
    property int cleared: 0
    property int historyAsked: 0
    readonly property var host: loader.item
    readonly property bool hosting: host !== null && service.state === "active"

    HostService {
        id: service
        wanted: true
        onChanged: {
            if (state === "ready" && !loader.active)
                loader.active = true
            else if (state === "lost" && loader.active) {
                loader.active = false
                stack.clear()
                release()
            }
        }
    }
    Loader {
        id: loader
        active: false
        source: "../../qml/NotificationHost.qml"
        onLoaded: item.window = root
    }
    Connections {
        target: root.host
        ignoreUnknownSignals: true
        function onAdded(note) { stack.add(note) }
        function onChanged(note) { stack.update(note) }
        function onRemoved(id) { stack.remove(id) }
        function onRecorded(note) { root.log = root.log.concat([{ summary: note.title, id: note.id, replaces: note.replaces }]) }
        function onHistoryRequested() { ++root.historyAsked }
    }
    NotificationStack {
        id: stack
        anchors.fill: parent
        usualTime: root.hosting ? root.host.popupTimeout : 5000
        onTimedOut: id => {
            root.host.expire(id)
            stack.remove(id)
        }
    }
    PlasmaHelper { id: helper }
    AppNotifySettings { id: appSettings }
    PlasmaShortcuts {
        enabled: Qt.application.arguments.includes("shortcut")
        onDoNotDisturbToggled: ++root.dnd
        onHistoryCleared: ++root.cleared
    }
    Component.onCompleted: if (service.state === "ready") loader.active = true

    function plain(n) {
        return { id: n.id, summary: n.title, body: n.body, entry: n.desktopEntry, service: n.service, event: n.event, app: n.app, actions: n.buttons.map(b => b.key), labels: n.buttons.map(b => b.label),
                 hasDefault: n.hasDefault, hasReply: n.hasReply, urls: n.files, urgency: n.urgency, timeout: n.timeout, usable: n.usable, front: n.front,
                 hasImage: n.image !== undefined && n.image !== null && String(n.image) !== "", shown: stack.order.includes(n.id) }
    }
    function command(name, json) {
        const a = json ? JSON.parse(json) : {}
        const all = host ? Object.assign({}, host.live, host.shown) : {}
        const id = a.summary ? Object.keys(all).find(i => all[i].title === a.summary) : ""
        switch (name) {
        case "popups": return JSON.stringify(host ? Object.values(host.shown).map(plain) : [])
        case "live": return JSON.stringify(host ? Object.values(host.live).map(plain) : [])
        case "recorded": return JSON.stringify(log)
        case "cards": return JSON.stringify(stack.order.map(i => stack.notes[i].title))
        case "state": return JSON.stringify({ state: service.state, direct: service.direct, portal: service.portal, inhibited: hosting && host.inhibited,
                                              timeout: hosting ? host.popupTimeout : 0, dnd: dnd, cleared: cleared, asked: historyAsked })
        case "appSettings": return JSON.stringify(appSettings.load(a.entry, a.service))
        case "setApp": appSettings.set(a.entry, a.service, a.option, a.on); return "ok"
        case "jobs": return JSON.stringify({ connected: helper.connected, jobs: helper.jobs })
        case "job": helper.control(a.id, a.action); return "ok"
        case "action": host.act(id, a.action); return "ok"
        case "default": host.activate(id); return "ok"
        case "reply": host.reply(id, a.text); return "ok"
        case "close": host.close(id); return "ok"
        case "expire": host.expire(id); return "ok"
        case "silence": host.silence(a.minutes); return "ok"
        case "clearDnd": host.stopInhibiting(); return "ok"
        }
        return "unknown"
    }
}
