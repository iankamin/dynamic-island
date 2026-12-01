import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "logic.js" as L

// KDE's settings for an app's notifications and each of its events, or for the event that one
// notification is for. Opens beside a button and stays inside bounds. Not a Popup, for the same
// reason as DeviceList.
Item {
    id: menu

    required property Item bounds
    // AppNotifySettings.
    property var settings: null
    // Whose they are, as one of the tab's groups; nothing while it's closed.
    property string key: ""
    readonly property bool opened: key !== ""
    // An app can speak for several services, each with settings of its own (L.noteSources).
    property var sources: []
    property int at: 0
    readonly property var source: sources[at] || null
    // What AppNotifySettings.load() says.
    property var values: ({})
    readonly property var events: values.events || []
    // The notification it's for, and its event; nothing for the whole app.
    property string entry: ""
    property string entryEvent: ""
    // Only from the notification's own service: another's event can have the same id.
    readonly property var entryInfo: entry !== "" && entryEvent !== "" && source !== null && values.service === source.service
                                     ? events.find(e => e.id === entryEvent) || null : null
    property string openEvent: ""
    property bool choosing: false
    property var sounds: []
    property real buttonRight: 0
    property real buttonBottom: 0

    signal soundFileRequested(string service, string event)

    // For one of the tab's groups.
    function toggle(group, button) { show(group.key, group.rows, null, button) }
    // For one of their rows.
    function toggleRow(row, button) { show(row.key, [row], row, button) }
    function show(group, rows, row, button) {
        if (opened) {
            close()
            return
        }
        const corner = button.mapToItem(bounds, button.width, button.height)
        buttonRight = corner.x
        buttonBottom = corner.y
        sources = L.noteSources(rows)
        entry = row ? row.id : ""
        entryEvent = row && row.event || ""
        key = group
        pick(0)
    }
    function close() {
        key = ""
        entry = ""
    }
    // It goes with what it's for.
    function follow(groups) {
        const group = groups.find(g => g.key === key)
        if (opened && (!group || (entry !== "" && !group.rows.some(r => r.id === entry))))
            close()
    }
    function pick(index) {
        at = index
        openEvent = entry !== "" ? entryEvent : ""
        choosing = false
        flick.contentY = 0
        load()
    }
    function showApp() {
        entry = ""
        pick(at)
    }
    function load() {
        values = settings && source ? settings.load(source.desktopEntry, source.service) : ({})
    }
    // Here, as putting the list away takes the row that was clicked with it. Nothing is for a file.
    function choose(event, sound) {
        choosing = false
        if (sound)
            settings.setSound(values.service, event, sound)
        else
            soundFileRequested(values.service, event)
    }
    function set(option, on) { settings.set(source.desktopEntry, source.service, option, on) }

    // Back to Plasma, with the menu open.
    onSettingsChanged: if (!settings) close()
    Connections {
        target: menu.settings
        enabled: menu.opened
        function onChanged() { menu.load() }
    }

    component Option: Item {
        id: option
        property string label
        property bool checked
        property real indent: 0
        signal toggled(bool on)
        width: parent ? parent.width : 0
        height: 30
        opacity: enabled ? 1 : 0.45
        Text {
            x: option.indent
            anchors.verticalCenter: parent.verticalCenter
            width: track.x - x - 8
            text: option.label
            color: palette.windowText
            font.pixelSize: 12
            elide: Text.ElideRight
        }
        Rectangle {
            id: track
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 16
            radius: 8
            color: option.checked ? palette.accent : palette.dark
            Behavior on color { ColorAnimation { duration: 120 } }
            Rectangle {
                x: option.checked ? parent.width - width - 2 : 2
                y: 2
                width: 12
                height: 12
                radius: 6
                color: "white"
                Behavior on x { NumberAnimation { duration: 120 } }
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: option.toggled(!option.checked)
        }
    }

    component SmallButton: Rectangle {
        id: small
        property string iconName
        signal clicked()
        width: 24
        height: 24
        radius: 12
        opacity: enabled ? 1 : 0.35
        color: smallArea.containsMouse ? palette.button : "transparent"
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 14
            height: 14
            source: small.iconName
            color: palette.windowText
            isMask: true
        }
        MouseArea {
            id: smallArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: small.clicked()
        }
    }

    component EventOptions: Column {
        id: options
        property var info: ({})
        readonly property bool choosing: menu.choosing && menu.openEvent !== "" && menu.openEvent === info.id
        bottomPadding: 6
        Option {
            objectName: "noteEventPopup"
            label: "Show a message in a pop-up"
            checked: options.info.popup === true
            onToggled: on => menu.settings.setAction(menu.values.service, options.info.id, "Popup", on)
        }
        Option {
            objectName: "noteEventSound"
            label: "Play a sound"
            checked: options.info.sound === true
            onToggled: on => menu.settings.setAction(menu.values.service, options.info.id, "Sound", on)
        }
        Item {
            width: parent.width
            height: 30
            Rectangle {
                objectName: "noteEventChoose"
                enabled: options.info.sound === true
                opacity: enabled ? 1 : 0.45
                anchors.verticalCenter: parent.verticalCenter
                width: soundButtons.x - 6
                height: 24
                radius: 12
                color: palette.base
                Text {
                    objectName: "noteEventSoundName"
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: Text.AlignVCenter
                    text: L.soundLabel(options.info.soundName)
                    textFormat: Text.PlainText
                    color: palette.windowText
                    font.pixelSize: 11
                    elide: Text.ElideMiddle
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menu.sounds = menu.settings.sounds()
                        menu.choosing = !menu.choosing
                    }
                }
            }
            Row {
                id: soundButtons
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                SmallButton {
                    objectName: "noteEventPlay"
                    enabled: !!options.info.soundName
                    iconName: "media-playback-start"
                    onClicked: menu.settings.play(options.info.soundName)
                }
                SmallButton {
                    objectName: "noteEventReset"
                    enabled: options.info.sound === true && options.info.soundChanged === true
                    iconName: "edit-reset"
                    onClicked: menu.settings.setSound(menu.values.service, options.info.id, "")
                }
            }
        }
        Rectangle {
            visible: options.choosing
            width: parent.width
            height: 150
            radius: 10
            color: palette.base
            ListView {
                objectName: "noteEventSounds"
                anchors.fill: parent
                anchors.margins: 4
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                QQC.ScrollBar.vertical: QQC.ScrollBar {
                    id: soundBar
                    policy: QQC.ScrollBar.AsNeeded
                }
                // The first is for a file.
                model: options.choosing ? [""].concat(menu.sounds) : []
                delegate: Rectangle {
                    id: soundRow
                    required property string modelData
                    required property int index
                    objectName: "noteSound" + index
                    width: ListView.view.width - (soundBar.size < 1 ? soundBar.implicitWidth + 2 : 0)
                    height: 26
                    radius: 7
                    color: soundArea.containsMouse ? palette.button : "transparent"
                    Text {
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 24
                        text: soundRow.modelData ? L.soundLabel(soundRow.modelData) : "Choose a file…"
                        textFormat: Text.PlainText
                        color: palette.windowText
                        font.pixelSize: 11
                        font.weight: !soundRow.modelData || soundRow.modelData === options.info.soundName ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        id: soundArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: menu.choose(options.info.id, soundRow.modelData)
                    }
                }
            }
        }
    }

    // A press anywhere else only puts it away.
    MouseArea {
        objectName: "noteMenuDismiss"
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
        objectName: "noteMenu"
        parent: menu.bounds
        z: 100
        visible: menu.opened
        width: Math.min(344, menu.bounds.width)
        height: Math.min(column.height + 20, menu.bounds.height)
        x: Math.max(0, Math.min(menu.buttonRight - width, menu.bounds.width - width))
        // Over the button if there's no room below it.
        y: Math.max(0, Math.min(menu.buttonBottom + 6, menu.bounds.height - height))
        radius: 14
        color: palette.alternateBase
        border.color: palette.dark

        // Presses between the rows don't fall through.
        MouseArea {
            anchors.fill: parent
            onWheel: wheel => wheel.accepted = true
        }
        Flickable {
            id: flick
            objectName: "noteMenuFlick"
            anchors.fill: parent
            anchors.margins: 10
            clip: true
            contentHeight: column.height
            boundsBehavior: Flickable.StopAtBounds
            QQC.ScrollBar.vertical: QQC.ScrollBar {
                id: bar
                objectName: "noteMenuBar"
                policy: QQC.ScrollBar.AsNeeded
            }

            Column {
                id: column
                x: 4
                // Always leaves room for the scroll bar, so that nothing moves as an event opens.
                width: flick.width - x - 6 - bar.implicitWidth

                Text {
                    objectName: "noteMenuTitle"
                    width: parent.width
                    height: 24
                    readonly property string app: menu.values.other ? "Other applications" : menu.values.name || (menu.source ? menu.source.app : "")
                    id: title
                    text: menu.entryInfo ? menu.entryInfo.name : app
                    textFormat: Text.PlainText
                    color: palette.windowText
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Flow {
                    visible: menu.sources.length > 1
                    width: parent.width
                    bottomPadding: 6
                    spacing: 6
                    Repeater {
                        model: menu.sources.length
                        delegate: Rectangle {
                            id: chip
                            required property int index
                            readonly property bool current: index === menu.at
                            objectName: "noteMenuSource" + index
                            width: Math.min(chipText.implicitWidth + 18, column.width)
                            height: 24
                            radius: 12
                            color: current ? palette.accent : palette.base
                            Text {
                                id: chipText
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 18)
                                text: menu.sources[chip.index] ? menu.sources[chip.index].app : ""
                                textFormat: Text.PlainText
                                color: chip.current ? "white" : palette.windowText
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: menu.pick(chip.index)
                            }
                        }
                    }
                }
                Text {
                    objectName: "noteMenuHint"
                    visible: text !== ""
                    width: parent.width
                    bottomPadding: 6
                    text: menu.entryInfo ? "For every notification of this kind from " + title.app + "."
                        : menu.values.other ? "Shared by every app KDE can't identify."
                        : menu.values.known === false ? "KDE has no settings for this app yet. They'll be here after its next notification."
                        : menu.entry !== "" ? (menu.events.length > 0 ? "KDE doesn't know which kind of notification this is, so these apply to the whole app."
                                                                      : "KDE has no settings for just this kind of notification, so these apply to the whole app.")
                        : menu.events.length === 0 ? "This app has no separate settings for each kind of notification." : ""
                    color: palette.placeholderText
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                }

                EventOptions {
                    objectName: "noteMenuEntry"
                    visible: menu.entryInfo !== null
                    width: parent.width
                    info: menu.entryInfo || ({})
                }
                Rectangle {
                    objectName: "noteMenuApp"
                    visible: menu.entryInfo !== null
                    x: -6
                    width: parent.width + 12
                    height: 30
                    radius: 8
                    color: appArea.containsMouse ? palette.button : "transparent"
                    Text {
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 32
                        text: "All settings for " + title.app
                        textFormat: Text.PlainText
                        color: palette.windowText
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    Kirigami.Icon {
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14
                        height: 14
                        source: "arrow-right"
                        color: palette.windowText
                        isMask: true
                    }
                    MouseArea {
                        id: appArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: menu.showApp()
                    }
                }

                Column {
                    objectName: "noteMenuOptions"
                    visible: menu.values.known === true && menu.entryInfo === null
                    width: parent.width
                    Option {
                        objectName: "notePopups"
                        label: "Show popups"
                        checked: menu.values.popups === true
                        onToggled: on => menu.set("popups", on)
                    }
                    Option {
                        objectName: "noteDnd"
                        label: "Show in do not disturb mode"
                        indent: 16
                        enabled: menu.values.popups === true
                        checked: menu.values.dnd === true
                        onToggled: on => menu.set("dnd", on)
                    }
                    Option {
                        objectName: "noteHistory"
                        label: "Show in history"
                        checked: menu.values.history === true
                        onToggled: on => menu.set("history", on)
                    }
                    Option {
                        objectName: "noteBadges"
                        visible: menu.values.hasBadges === true
                        label: "Show notification badges"
                        checked: menu.values.badges === true
                        onToggled: on => menu.set("badges", on)
                    }
                }

                Text {
                    objectName: "noteMenuEvents"
                    visible: menu.events.length > 0 && menu.entryInfo === null
                    topPadding: 10
                    bottomPadding: 4
                    text: "EVENTS"
                    color: palette.placeholderText
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.6
                }
                // By number: the list is a new one after each change, and its rows must stay to be clicked.
                Repeater {
                    model: menu.entryInfo === null ? menu.events.length : 0
                    delegate: Column {
                        id: event
                        required property int index
                        readonly property var info: menu.events[index] || ({})
                        readonly property bool open: menu.openEvent !== "" && menu.openEvent === info.id
                        objectName: "noteEvent" + index
                        width: column.width

                        Rectangle {
                            objectName: "noteEventHead" + event.index
                            x: -6
                            width: parent.width + 12
                            height: 30
                            radius: 8
                            color: headArea.containsMouse ? palette.button : "transparent"
                            Text {
                                objectName: "noteEventName"
                                x: 6
                                anchors.verticalCenter: parent.verticalCenter
                                width: marks.x - 14
                                text: event.info.name || ""
                                textFormat: Text.PlainText
                                color: palette.windowText
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            Row {
                                id: marks
                                anchors.right: parent.right
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                Repeater {
                                    model: [{ icon: "notifications", on: event.info.popup === true },
                                            { icon: "audio-speakers-symbolic", on: event.info.sound === true },
                                            { icon: event.open ? "arrow-down" : "arrow-right", on: true }]
                                    delegate: Kirigami.Icon {
                                        required property var modelData
                                        width: 14
                                        height: 14
                                        source: modelData.icon
                                        opacity: modelData.on ? 1 : 0.2
                                        color: palette.windowText
                                        isMask: true
                                    }
                                }
                            }
                            MouseArea {
                                id: headArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    menu.choosing = false
                                    menu.openEvent = event.open ? "" : event.info.id
                                }
                            }
                        }
                        EventOptions {
                            visible: event.open
                            x: 12
                            width: parent.width - 12
                            info: event.info
                        }
                    }
                }
            }
        }
    }
}
