import QtQuick
import "logic.js" as L

// A notification's gear menu (NotificationRules), as a small popup by its gear, kept inside bounds.
// Not a Popup, for the same reason as DeviceList. A press anywhere else in bounds puts it away, and
// with leaveTime set, so does the pointer staying away from it (and from keptBy) that long: over
// the notifications' popups there's often nothing else to press.
Item {
    id: menu

    required property Item bounds
    // KDE's settings (AppNotifySettings) and the island's own rules for titles (L.noteRule()).
    property var appSettings: null
    property var noteRules: ({})
    // Whose it is; null while it's closed.
    property var note: null
    readonly property bool opened: note !== null
    property int leaveTime: 0
    // While this is pointed at too, it stays: the notification it's for.
    property bool keptBy: false
    property real buttonRight: 0
    property real boxTop: 0
    property var appValues: ({})
    // Where it is in bounds, for the window's input region.
    readonly property rect area: opened ? Qt.rect(box.x, box.y, box.width, box.height) : Qt.rect(0, 0, 0, 0)
    readonly property real radius: box.radius

    signal appToggled(var note, string option, bool on)
    signal titleToggled(var note, string option, bool on)
    signal settingsRequested(var note)

    // Opens by button, at its right edge and under it, or at top if that's given; closes if it's
    // open for the same notification.
    function toggle(n, button, at) {
        if (opened && note.id === n.id) {
            close()
            return
        }
        const corner = button.mapToItem(bounds, button.width, button.height)
        buttonRight = corner.x
        boxTop = at !== undefined ? at : corner.y + 6
        note = n
        load()
    }
    function close() { note = null }
    function load() {
        appValues = appSettings && note ? appSettings.load(note.desktopEntry || "", note.service || "") : ({})
    }
    onAppSettingsChanged: if (!appSettings) close()
    Connections {
        target: menu.appSettings
        enabled: menu.opened
        ignoreUnknownSignals: true
        function onChanged() { menu.load() }
    }

    // A press anywhere else only puts it away.
    MouseArea {
        objectName: "rulesMenuDismiss"
        parent: menu.bounds
        anchors.fill: parent
        z: 99
        visible: menu.opened
        acceptedButtons: Qt.AllButtons
        onPressed: menu.close()
        onWheel: wheel => wheel.accepted = true
    }
    Rectangle {
        id: box
        objectName: "rulesMenu"
        parent: menu.bounds
        z: 100
        visible: menu.opened
        width: Math.min(310, menu.bounds.width)
        height: rules.height + 24
        x: Math.max(0, Math.min(menu.buttonRight - width, menu.bounds.width - width))
        // Over its place if there's no room below it.
        y: Math.max(0, Math.min(menu.boxTop, menu.bounds.height - height))
        radius: 14
        color: palette.alternateBase
        border.color: palette.dark

        HoverHandler { id: boxHover }
        // Presses between the rows don't fall through.
        MouseArea {
            anchors.fill: parent
            onWheel: wheel => wheel.accepted = true
        }
        NotificationRules {
            id: rules
            x: 12
            y: 12
            width: box.width - 24
            note: menu.note || ({})
            appValues: menu.appValues
            titleValues: L.noteRule(menu.noteRules, menu.note || ({}))
            canOpenSettings: !!menu.note && L.noteConfigurable(menu.note)
            onAppToggled: (option, on) => menu.appToggled(menu.note, option, on)
            onTitleToggled: (option, on) => menu.titleToggled(menu.note, option, on)
            onSettingsRequested: {
                const n = menu.note
                menu.close()
                menu.settingsRequested(n)
            }
        }
    }
    Timer {
        interval: menu.leaveTime
        running: menu.opened && menu.leaveTime > 0 && !boxHover.hovered && !menu.keptBy
        onTriggered: menu.close()
    }
}
