import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import QtQuick.Dialogs
import QtCore
import org.kde.kirigami as Kirigami
import "logic.js" as L

QQC.ApplicationWindow {
    id: win

    required property var prefs
    property var calendar: null
    // The AppConfig singleton; passed in so the window also loads without the C++ module (tests).
    property var appConfig: null
    // IslandUpdater, to update the island itself. Passed in, like appConfig.
    property var updater: null
    // Terminals, for the ones to choose from. Passed in, like appConfig.
    property var terminals: null
    readonly property var installedTerminals: terminals ? terminals.installed : []
    // HostService, and what Main.qml makes of it. Passed in, like appConfig.
    property var hostService: null
    property string hostState: "off"
    readonly property bool hosted: prefs.host.enabled
    // BlurSettings: KWin's blur strength. Passed in, like appConfig, so tests load without it.
    property var blur: null
    // PlasmaClipboard, to say when Plasma's clipboard history isn't there. Passed in, like appConfig.
    property var plasmaClipboard: null
    signal tourRequested()
    signal quitRequested()

    title: "Dynamic Island settings"
    width: 760
    height: 600
    minimumWidth: 620
    minimumHeight: 400
    // The island is a layer-shell surface, which can't parent a normal window.
    transientParent: null

    FontMetrics {
        id: systemMetrics
        font: Qt.application.font
    }
    // The closed island's line height, as Island.qml works it out.
    readonly property real closedLine: L.closedLine(prefs.idle.lineHeight, systemMetrics.height, prefs.shape.height)
    readonly property var calendarUrls: L.toList(prefs.calendar.icsUrls)
    readonly property var disabledUrls: L.toList(prefs.calendar.disabled)
    readonly property var hiddenButtons: L.toList(prefs.quickButtons.hidden)
    readonly property var pagesOff: L.toList(prefs.panel.pagesOff)
    readonly property var lyricSourcesOff: L.toList(prefs.behaviour.lyricSourcesOff)
    readonly property var links: L.parseLinks(prefs.tools.links)
    readonly property var knownApps: L.parseKnownApps(prefs.history.known)
    readonly property var offApps: L.toList(prefs.history.off)
    readonly property var urgentApps: L.toList(prefs.fullScreen.urgent)

    function saveLinks(list) { prefs.tools.links = JSON.stringify(list) }
    function moved(list, from, to) {
        const out = list.slice()
        out.splice(to, 0, out.splice(from, 1)[0])
        return out
    }

    function toggled(list, item, on) {
        const rest = list.filter(x => x !== item)
        return on ? rest.concat([item]) : rest
    }

    property int page: 0
    // The island shows every glance that's on while this is ticked, until the window closes.
    property bool glancePreview: false
    onVisibleChanged: if (!visible) glancePreview = false

    // Search: matches the text of every label, switch, check box and button on the pages.
    property string query: ""
    // Filled when the query changes, not as a binding: the labels' text isn't bindable from here.
    property var results: []
    onQueryChanged: results = query.trim().length >= 2 ? searchFor(query) : []
    function searchFor(q) {
        const words = q.toLowerCase().trim().split(/\s+/)
        const out = []
        const seen = {}
        for (let i = 0; i < stack.children.length; ++i) {
            const pg = stack.children[i]
            collectText(pg, i, pg.title, words, out, seen)
        }
        return out.slice(0, 40)
    }
    function collectText(item, pageIndex, pageTitle, words, out, seen) {
        // Text fields hold what the user typed, not a setting's name.
        const editable = item.cursorPosition !== undefined
        if (!editable && typeof item.text === "string" && item.text.length > 1 && item.objectName !== "searchSkip") {
            const label = item.text.replace(/:$/, "").replace(/&/g, "")
            const hay = (label + " " + pageTitle).toLowerCase()
            const key = pageIndex + "|" + label
            if (!seen[key] && label !== pageTitle && words.every(w => hay.includes(w))) {
                seen[key] = true
                out.push({ label: label, page: pageIndex, pageTitle: pageTitle, item: item })
            }
        }
        for (let c = 0; c < item.children.length; ++c)
            collectText(item.children[c], pageIndex, pageTitle, words, out, seen)
    }
    // Opens a result's page, scrolls it into view and flashes it.
    function reveal(r) {
        query = ""
        page = r.page
        const pg = stack.children[r.page]
        Qt.callLater(() => {
            const flick = pg.contentItem
            const p = r.item.mapToItem(flick.contentItem, 0, 0)
            flick.contentY = Math.max(0, Math.min(p.y - 40, flick.contentHeight - flick.height))
            const q = r.item.mapToItem(win.contentItem, 0, 0)
            flash.x = q.x - 6
            flash.y = q.y - 4
            flash.width = r.item.width + 12
            flash.height = r.item.height + 8
            flash.target = r.item
            flashAnim.restart()
        })
    }
    readonly property var pages: [
            { label: "Look", icon: "preferences-desktop-theme-global" },
            { label: "Behaviour", icon: "preferences-system-windows-behavior" },
            { label: "Alerts", icon: "preferences-desktop-notification" },
            { label: "When idle", icon: "preferences-desktop-screensaver" },
            { label: "Calendar", icon: "view-calendar" },
            { label: "Weather", icon: "weather-few-clouds" },
            { label: "Pages and buttons", icon: "view-grid" },
            { label: "Quick links", icon: "link" },
            { label: "General", icon: "preferences-system" }
    ]

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // One page per topic, so no single page turns into a long scroll.
        ColumnLayout {
            Layout.fillHeight: true
            Layout.preferredWidth: 190
            Layout.maximumWidth: 190
            spacing: 0
        Kirigami.SearchField {
            id: search
            objectName: "settingsSearch"
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            placeholderText: "Search settings"
            text: win.query
            onTextChanged: win.query = text
            Keys.onReturnPressed: if (win.results.length) win.reveal(win.results[0])
            Keys.onEscapePressed: win.query = ""
        }
        QQC.Label {
            objectName: "searchEmpty"
            visible: win.query.trim().length >= 2 && win.results.length === 0
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            text: "Nothing matches."
            opacity: 0.7
            wrapMode: Text.WordWrap
        }
        QQC.ScrollView {
            visible: win.results.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            ListView {
                objectName: "searchResults"
                model: win.results
                delegate: QQC.ItemDelegate {
                    required property var modelData
                    required property int index
                    objectName: "searchResult" + index
                    width: ListView.view.width
                    contentItem: Column {
                        QQC.Label {
                            width: parent.width
                            text: modelData.label
                            elide: Text.ElideRight
                        }
                        QQC.Label {
                            width: parent.width
                            text: modelData.pageTitle
                            font: Kirigami.Theme.smallFont
                            opacity: 0.7
                        }
                    }
                    onClicked: win.reveal(modelData)
                }
            }
        }
        QQC.ScrollView {
            visible: win.query.trim().length < 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            ListView {
                topMargin: Kirigami.Units.smallSpacing
                model: win.pages
                delegate: QQC.ItemDelegate {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    text: modelData.label
                    icon.name: modelData.icon
                    highlighted: win.page === index
                    onClicked: win.page = index
                }
            }
        }
        }
        Kirigami.Separator { Layout.fillHeight: true }
        StackLayout {
            id: stack
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: win.page
            Page {
                title: "Look"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ButtonGroup { id: lookGroup }
                    QQC.RadioButton {
                        Kirigami.FormData.label: "Style:"
                        text: "Notch, joined to the top edge"
                        QQC.ButtonGroup.group: lookGroup
                        checked: win.prefs.style.look === "notch"
                        onToggled: win.prefs.style.look = "notch"
                    }
                    QQC.RadioButton {
                        text: "Pill, floating below the edge"
                        QQC.ButtonGroup.group: lookGroup
                        checked: win.prefs.style.look === "pill"
                        onToggled: win.prefs.style.look = "pill"
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Accent colour:"
                        spacing: 8
                        Repeater {
                            model: ["#0a84ff", "#5e5ce6", "#bf5af2", "#ff375f", "#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#64d2ff", "#8e8e93"]
                            delegate: Rectangle {
                                required property string modelData
                                readonly property bool current: win.prefs.style.accent.toLowerCase() === modelData
                                width: 26
                                height: 26
                                radius: 13
                                color: modelData
                                border.width: current ? 3 : 0
                                border.color: Kirigami.Theme.textColor
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.prefs.style.accent = parent.modelData
                                }
                            }
                        }
                        QQC.Button {
                            text: "Custom…"
                            icon.name: "color-picker"
                            onClicked: accentDialog.open()
                        }
                    }
                    QQC.CheckBox {
                        objectName: "coverTint"
                        text: "Tint music controls with the cover's colour"
                        checked: win.prefs.style.coverTint
                        onToggled: win.prefs.style.coverTint = checked
                    }
                    QQC.ComboBox {
                        objectName: "themePicker"
                        Kirigami.FormData.label: "Colours:"
                        textRole: "label"
                        valueRole: "key"
                        model: [{ key: "dark", label: "Dark" }, { key: "light", label: "Light" }, { key: "system", label: "Follow Plasma" }]
                        currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.style.theme))
                        onActivated: win.prefs.style.theme = currentValue
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Island colour:"
                        spacing: 8
                        Repeater {
                            model: ["", "#000000", "#1c1c1e", "#0b1f33", "#1e1033", "#0f2a1d", "#2a1512", "#f2f2f7", "#fff4dc"]
                            delegate: Rectangle {
                                required property string modelData
                                required property int index
                                objectName: "islandColor" + index
                                readonly property bool current: (win.prefs.style.color || "").toLowerCase() === modelData
                                width: 26
                                height: 26
                                radius: 13
                                // The first one is the theme's own colour, shown half dark, half light.
                                color: modelData || "#000000"
                                border.width: current ? 3 : 1
                                border.color: current ? Kirigami.Theme.highlightColor : Kirigami.Theme.disabledTextColor
                                Rectangle {
                                    visible: parent.modelData === ""
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.rightMargin: parent.border.width
                                    width: parent.width / 2 - parent.border.width
                                    height: parent.height - 2 * parent.border.width
                                    radius: height / 2
                                    color: "#f2f2f7"
                                }
                                QQC.ToolTip.visible: swatchArea.containsMouse
                                QQC.ToolTip.text: modelData === "" ? "The theme's colour" : modelData
                                MouseArea {
                                    id: swatchArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.prefs.style.color = parent.modelData
                                }
                            }
                        }
                        QQC.Button {
                            objectName: "islandColorCustom"
                            text: "Custom…"
                            icon.name: "color-picker"
                            onClicked: islandColorDialog.open()
                        }
                    }
                    ColorDialog {
                        id: islandColorDialog
                        title: "Choose the island's colour"
                        selectedColor: win.prefs.style.color || "#000000"
                        onAccepted: win.prefs.style.color = selectedColor.toString().slice(0, 7)
                    }
                    SliderRow {
                        objectName: "islandOpacity"
                        Kirigami.FormData.label: "Opacity:"
                        from: 20; to: 100; suffix: "%"
                        value: L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent)
                        onMoved: v => win.prefs.style.opacity = v
                    }
                    QQC.CheckBox {
                        objectName: "translucent"
                        text: "Blur what shows through"
                        enabled: L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent) < 100
                        checked: win.prefs.style.translucent
                        onToggled: {
                            // Old configs have no opacity yet; keep the one they see instead of letting it follow this box.
                            if (win.prefs.style.opacity < 0)
                                win.prefs.style.opacity = L.islandOpacity(-1, win.prefs.style.translucent)
                            win.prefs.style.translucent = checked
                        }
                    }
                    SliderRow {
                        objectName: "blurStrength"
                        Kirigami.FormData.label: "Blur strength:"
                        visible: win.blur !== null
                        enabled: win.blur !== null && win.blur.effect !== "" && win.prefs.style.translucent
                        from: 1; to: 15; suffix: ""
                        value: win.blur ? win.blur.strength : 12
                        onMoved: v => win.blur.strength = v
                    }
                    QQC.Label {
                        visible: win.blur !== null
                        Layout.maximumWidth: 380
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                        text: win.blur && win.blur.effect === "" ? "No blur effect is running in KWin."
                            : "KWin has one blur strength for every window, so this changes the blur everywhere"
                              + (win.blur && win.blur.effect === "better_blur_dx" ? " (Better Blur DX's setting)." : ".")
                    }
                    QQC.CheckBox {
                        objectName: "liveBars"
                        text: "Level bars follow the sound"
                        checked: win.prefs.style.liveBars
                        onToggled: win.prefs.style.liveBars = checked
                    }
                    ColorDialog {
                        id: accentDialog
                        title: "Choose an accent colour"
                        selectedColor: win.prefs.style.accent
                        onAccepted: win.prefs.style.accent = selectedColor.toString()
                    }
                    Item { Kirigami.FormData.isSection: true }
                    SliderRow {
                        Kirigami.FormData.label: "Height:"
                        from: 24; to: 48; suffix: " px"
                        value: win.prefs.shape.height
                        onMoved: v => win.prefs.shape.height = v
                    }
                    SliderRow {
                        objectName: "idleWidthSlider"
                        Kirigami.FormData.label: "Width when empty:"
                        // Up to the open panel's width.
                        from: 100; to: 860; suffix: " px"
                        value: win.prefs.shape.idleWidth
                        onMoved: v => win.prefs.shape.idleWidth = v
                    }
                    SliderRow {
                        enabled: !win.prefs.behaviour.activityPills
                        Kirigami.FormData.label: "Width with music or timer:"
                        from: 160; to: 420; suffix: " px"
                        value: win.prefs.shape.compactWidth
                        onMoved: v => win.prefs.shape.compactWidth = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Corner roundness:"
                        from: 0; to: 20; suffix: " px"
                        value: win.prefs.shape.radius
                        onMoved: v => win.prefs.shape.radius = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Curves at the top:"
                        enabled: win.prefs.style.look === "notch"
                        from: 0; to: 16; suffix: " px"
                        value: win.prefs.shape.ears
                        onMoved: v => win.prefs.shape.ears = v
                    }
                    Item { Kirigami.FormData.isSection: true }
                    QQC.CheckBox {
                        Kirigami.FormData.label: "Top of the open panel:"
                        text: "Time"
                        checked: win.prefs.panel.time
                        onToggled: win.prefs.panel.time = checked
                    }
                    QQC.CheckBox {
                        text: "Date"
                        checked: win.prefs.panel.date
                        onToggled: win.prefs.panel.date = checked
                    }
                }
            }
            Page {
                title: "Behaviour"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.CheckBox {
                        objectName: "activityPillsSwitch"
                        Kirigami.FormData.label: "Music, timer and jobs:"
                        text: "Show as small pills on the idle island"
                        checked: win.prefs.behaviour.activityPills
                        onToggled: win.prefs.behaviour.activityPills = checked
                    }
                    QQC.Label {
                        Layout.maximumWidth: 420
                        text: "Point at one to see more. Settings → When idle chooses which of them have one. When this is off, they take the idle island's place in turn, and music shows its title and lyrics there."
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    SliderRow {
                        objectName: "cycleSlider"
                        enabled: !win.prefs.behaviour.activityPills
                        Kirigami.FormData.label: "Switch music and timer every:"
                        from: 3; to: 30; suffix: " s"
                        value: win.prefs.behaviour.cycleSeconds
                        onMoved: v => win.prefs.behaviour.cycleSeconds = v
                    }
                    SliderRow {
                        enabled: !win.prefs.behaviour.activityPills
                        Kirigami.FormData.label: "After a swipe, hold for:"
                        from: 5; to: 60; suffix: " s"
                        value: win.prefs.behaviour.swipeHoldSeconds
                        onMoved: v => win.prefs.behaviour.swipeHoldSeconds = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Keep paused music for:"
                        from: 1; to: 60; suffix: " min"
                        value: win.prefs.behaviour.pausedMinutes
                        onMoved: v => win.prefs.behaviour.pausedMinutes = v
                    }
                    QQC.CheckBox {
                        Kirigami.FormData.label: "Missing song covers:"
                        text: "Look up on iTunes (sends the artist and title to Apple), use a YouTube video's thumbnail, or the website's icon"
                        checked: win.prefs.behaviour.coverLookup
                        onToggled: win.prefs.behaviour.coverLookup = checked
                    }
                    QQC.CheckBox {
                        objectName: "lyricsSwitch"
                        Kirigami.FormData.label: "Lyrics:"
                        text: "Show lyrics in the Music tab (sends the song to the sources below when shown)"
                        checked: win.prefs.behaviour.lyrics
                        onToggled: win.prefs.behaviour.lyrics = checked
                    }
                    QQC.CheckBox {
                        objectName: "pillLyricsSwitch"
                        text: "Show the line being sung in place of the title on the pill"
                        enabled: win.prefs.behaviour.lyrics && !win.prefs.behaviour.activityPills
                        checked: win.prefs.behaviour.pillLyrics
                        onToggled: win.prefs.behaviour.pillLyrics = checked
                    }
                    Repeater {
                        model: L.lyricSources
                        delegate: QQC.CheckBox {
                            required property var modelData
                            required property int index
                            objectName: "lyricSource_" + modelData.key
                            Kirigami.FormData.label: index === 0 ? "Lyrics sources:" : ""
                            text: modelData.label + " (" + modelData.note + ")"
                            enabled: win.prefs.behaviour.lyrics
                            checked: !win.lyricSourcesOff.includes(modelData.key)
                            onToggled: win.prefs.behaviour.lyricSourcesOff = win.toggled(win.lyricSourcesOff, modelData.key, !checked)
                        }
                    }
                    QQC.ButtonGroup { id: openGroup }
                    QQC.RadioButton {
                        Kirigami.FormData.label: "Open the panel:"
                        text: "On click"
                        QQC.ButtonGroup.group: openGroup
                        checked: !win.prefs.behaviour.openOnHover
                        onToggled: win.prefs.behaviour.openOnHover = false
                    }
                    QQC.RadioButton {
                        text: "When the pointer rests on it"
                        QQC.ButtonGroup.group: openGroup
                        checked: win.prefs.behaviour.openOnHover
                        onToggled: win.prefs.behaviour.openOnHover = true
                    }
                    QQC.ButtonGroup { id: closeGroup }
                    QQC.RadioButton {
                        objectName: "closeOnLeave"
                        Kirigami.FormData.label: "Close the panel:"
                        text: "When the pointer leaves it"
                        QQC.ButtonGroup.group: closeGroup
                        checked: !win.prefs.behaviour.closeOnFocusLost
                        onToggled: win.prefs.behaviour.closeOnFocusLost = false
                    }
                    QQC.RadioButton {
                        objectName: "closeOnFocusLost"
                        text: "When it loses focus (you click or switch elsewhere)"
                        QQC.ButtonGroup.group: closeGroup
                        checked: win.prefs.behaviour.closeOnFocusLost
                        onToggled: win.prefs.behaviour.closeOnFocusLost = true
                    }
                    QQC.CheckBox {
                        objectName: "dodgeWindows"
                        Kirigami.FormData.label: "Hide the island:"
                        text: "When a window is behind it"
                        checked: win.prefs.behaviour.dodgeWindows
                        onToggled: win.prefs.behaviour.dodgeWindows = checked
                    }
                    SliderRow {
                        objectName: "revealDelay"
                        Kirigami.FormData.label: "Show it with the pointer at the edge for:"
                        enabled: win.prefs.behaviour.dodgeWindows
                        from: 0; to: 3000; step: 100; suffix: " ms"
                        value: win.prefs.behaviour.revealDelay
                        onMoved: v => win.prefs.behaviour.revealDelay = v
                    }
                    QQC.CheckBox {
                        objectName: "idleScroll"
                        Kirigami.FormData.label: "Scrolling on the idle island:"
                        text: "Changes the volume"
                        checked: win.prefs.behaviour.idleScroll
                        onToggled: win.prefs.behaviour.idleScroll = checked
                    }
                    QQC.ButtonGroup { id: clipboardGroup }
                    QQC.RadioButton {
                        objectName: "clipboardPlasma"
                        Kirigami.FormData.label: "Clipboard history:"
                        text: "Use Plasma's, without saving a second copy"
                        QQC.ButtonGroup.group: clipboardGroup
                        checked: win.prefs.behaviour.plasmaClipboard
                        onToggled: win.prefs.behaviour.plasmaClipboard = true
                    }
                    QQC.RadioButton {
                        objectName: "clipboardOwn"
                        text: "Save the island's own (pin and delete items here)"
                        QQC.ButtonGroup.group: clipboardGroup
                        checked: !win.prefs.behaviour.plasmaClipboard
                        onToggled: win.prefs.behaviour.plasmaClipboard = false
                    }
                    QQC.Label {
                        objectName: "clipboardMissing"
                        visible: win.prefs.behaviour.plasmaClipboard && win.plasmaClipboard !== null && !win.plasmaClipboard.available
                        text: "Plasma's history wasn't found, so the island saves its own for now."
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    QQC.ComboBox {
                        objectName: "terminalPicker"
                        Kirigami.FormData.label: "Terminal:"
                        textRole: "label"
                        valueRole: "key"
                        model: L.terminalChoices(win.installedTerminals, win.prefs.behaviour.terminal)
                        currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.behaviour.terminal))
                        onActivated: win.prefs.behaviour.terminal = currentValue
                    }
                    QQC.Label {
                        objectName: "terminalNote"
                        Layout.maximumWidth: 420
                        text: L.terminalText(win.installedTerminals, win.prefs.behaviour.terminal)
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
            Page {
                title: "Alerts"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    // Who hosts notifications. It takes more than a setting, so a script does it, in
                    // a terminal that says what it will change and asks first.
                    QQC.Label {
                        objectName: "hostStatus"
                        Kirigami.FormData.label: "Notifications:"
                        Layout.maximumWidth: 420
                        text: L.hostText(win.hosted, win.hostState)
                        color: L.hostTrouble(win.hosted, win.hostState) ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
                        wrapMode: Text.Wrap
                    }
                    RowLayout {
                        QQC.Button {
                            objectName: "hostSwitch"
                            enabled: win.hostService !== null
                            text: win.hosted ? "Let Plasma host them…" : "Let the island host them…"
                            icon.name: "utilities-terminal"
                            onClicked: hostNote.visible = !win.hostService.openSwitch(!win.hosted, win.prefs.behaviour.terminal)
                        }
                        QQC.Button {
                            objectName: "hostKdeSettings"
                            enabled: win.hostService !== null
                            text: "KDE's notification settings…"
                            icon.name: "preferences-desktop-notification-bell"
                            onClicked: win.hostService.openKdeSettings()
                        }
                    }
                    QQC.Label {
                        Layout.maximumWidth: 420
                        text: win.hosted ? "KDE's settings decide which notifications show and are kept, and for how long they stay up."
                                         : "Hosting them adds replies, files and formatted text, and shows up to three side by side. A terminal opens, says what will change and asks first. Every change is recorded, with how to undo it."
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    QQC.Label {
                        id: hostNote
                        visible: false
                        Layout.maximumWidth: 420
                        text: "This needs a terminal (Settings → Behaviour) and the source folder the island was built in."
                        wrapMode: Text.Wrap
                        color: Kirigami.Theme.negativeTextColor
                    }
                    Item { Kirigami.FormData.isSection: true }
                    Repeater {
                        model: [
                            { key: "levels", label: "Volume and brightness (hides Plasma's box)" },
                            { key: "notifications", label: "Notifications (hides Plasma's popups)" },
                            { key: "privacy", label: "Microphone and camera in use" },
                            { key: "devices", label: "Bluetooth devices connecting" },
                            { key: "meetings", label: "Join button for meetings" },
                            { key: "power", label: "Charger plugged in or out" },
                            { key: "jobs", label: "Downloads and file copies" }
                        ]
                        delegate: QQC.CheckBox {
                            required property var modelData
                            required property int index
                            objectName: "show-" + modelData.key
                            // As the host, it's the only one to show them.
                            visible: !(modelData.key === "notifications" && win.hosted)
                            Kirigami.FormData.label: index === 0 ? "Show:" : ""
                            text: modelData.label
                            checked: win.prefs.show[modelData.key]
                            onToggled: win.prefs.show[modelData.key] = checked
                        }
                    }

                    // What still comes in front of a full-screen game or film.
                    Item { Kirigami.FormData.isSection: true }
                    Repeater {
                        model: [
                            { key: "levels", label: "Volume and brightness" },
                            { key: "jobs", label: "Downloads and file copies" },
                            { key: "privacy", label: "Microphone and camera in use" },
                            { key: "devices", label: "Bluetooth devices connecting" },
                            { key: "power", label: "Charger plugged in or out" },
                            { key: "allNotifications", label: "Show all notifications" }
                        ]
                        delegate: QQC.CheckBox {
                            required property var modelData
                            required property int index
                            objectName: "fullScreen-" + modelData.key
                            visible: !(modelData.key === "allNotifications" && win.hosted)
                            Kirigami.FormData.label: index === 0 ? "Over full-screen apps:" : ""
                            text: modelData.label
                            checked: win.prefs.fullScreen[modelData.key]
                            onToggled: win.prefs.fullScreen[modelData.key] = checked
                        }
                    }
                    ColumnLayout {
                        objectName: "urgentApps"
                        visible: !win.hosted
                        Kirigami.FormData.label: "Urgent apps:"
                        spacing: 0
                        QQC.Label {
                            visible: win.knownApps.length === 0
                            text: "Apps show up here once they send a notification."
                            opacity: 0.7
                        }
                        Repeater {
                            model: win.knownApps
                            delegate: RowLayout {
                                id: urgent
                                required property var modelData
                                QQC.CheckBox {
                                    id: urgentBox
                                    objectName: "urgentApp-" + urgent.modelData.key
                                    enabled: !win.prefs.fullScreen.allNotifications
                                    checked: win.urgentApps.includes(urgent.modelData.key)
                                    onToggled: win.prefs.fullScreen.urgent = win.toggled(win.urgentApps, urgent.modelData.key, checked)
                                }
                                Kirigami.Icon {
                                    enabled: urgentBox.enabled
                                    implicitWidth: Kirigami.Units.iconSizes.small
                                    implicitHeight: Kirigami.Units.iconSizes.small
                                    source: urgent.modelData.icon || "preferences-desktop-notification"
                                    fallback: "preferences-desktop-notification"
                                }
                                QQC.Label {
                                    enabled: urgentBox.enabled
                                    text: urgent.modelData.name
                                }
                            }
                        }
                    }

                    Item { Kirigami.FormData.isSection: true }
                    QQC.CheckBox {
                        objectName: "historySave"
                        Kirigami.FormData.label: "History:"
                        text: "Save notifications"
                        checked: win.prefs.history.save
                        onToggled: win.prefs.history.save = checked
                    }
                    QQC.ComboBox {
                        objectName: "historyDays"
                        Kirigami.FormData.label: "Keep them for:"
                        enabled: win.prefs.history.save
                        textRole: "label"
                        valueRole: "days"
                        readonly property var choices: [
                            { days: 1, label: "1 day" },
                            { days: 7, label: "7 days" },
                            { days: 30, label: "30 days" }
                        ]
                        model: choices
                        // indexOfValue() gives -1 before the model loads, so the index is found by hand.
                        currentIndex: Math.max(0, choices.findIndex(c => c.days === win.prefs.history.days))
                        onActivated: win.prefs.history.days = currentValue
                    }
                    // Switching a kind or an app off only stops new ones; what is saved stays.
                    Repeater {
                        model: [
                            { key: "system", label: "System" },
                            { key: "apps", label: "Apps" },
                            { key: "others", label: "Others" }
                        ]
                        delegate: ColumnLayout {
                            id: kind
                            required property var modelData
                            required property int index
                            visible: !win.hosted
                            Kirigami.FormData.label: index === 0 ? "Save from:" : ""
                            spacing: 0
                            QQC.CheckBox {
                                objectName: "historyKind-" + kind.modelData.key
                                text: kind.modelData.label
                                enabled: win.prefs.history.save
                                checked: win.prefs.history[kind.modelData.key]
                                onToggled: win.prefs.history[kind.modelData.key] = checked
                            }
                            Repeater {
                                model: win.knownApps.filter(a => a.kind === kind.modelData.key)
                                delegate: RowLayout {
                                    id: app
                                    required property var modelData
                                    Layout.leftMargin: Kirigami.Units.gridUnit * 1.5
                                    QQC.CheckBox {
                                        id: appBox
                                        objectName: "historyApp-" + app.modelData.key
                                        enabled: win.prefs.history.save && win.prefs.history[kind.modelData.key]
                                        checked: !win.offApps.includes(app.modelData.key)
                                        onToggled: win.prefs.history.off = win.toggled(win.offApps, app.modelData.key, !checked)
                                    }
                                    Kirigami.Icon {
                                        enabled: appBox.enabled
                                        implicitWidth: Kirigami.Units.iconSizes.small
                                        implicitHeight: Kirigami.Units.iconSizes.small
                                        source: app.modelData.icon || "preferences-desktop-notification"
                                        fallback: "preferences-desktop-notification"
                                    }
                                    QQC.Label {
                                        enabled: appBox.enabled
                                        text: app.modelData.name
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Page {
                title: "When idle"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ButtonGroup { id: idleGroup }
                    Repeater {
                        model: [
                            { key: "glances", label: "Glances" },
                            { key: "animation", label: "My animation" },
                            { key: "nothing", label: "Nothing" }
                        ]
                        delegate: QQC.RadioButton {
                            required property var modelData
                            required property int index
                            Kirigami.FormData.label: index === 0 ? "Show:" : ""
                            text: modelData.label
                            QQC.ButtonGroup.group: idleGroup
                            checked: win.prefs.idle.mode === modelData.key
                            onToggled: win.prefs.idle.mode = modelData.key
                        }
                    }
                    QQC.ButtonGroup { id: centeringGroup }
                    Repeater {
                        model: L.CENTERING
                        delegate: QQC.RadioButton {
                            required property var modelData
                            required property int index
                            objectName: "centering-" + modelData.key
                            Kirigami.FormData.label: index === 0 ? "Keep centred:" : ""
                            text: modelData.label
                            QQC.ButtonGroup.group: centeringGroup
                            checked: win.prefs.idle.centered === modelData.key
                            onToggled: win.prefs.idle.centered = modelData.key
                        }
                    }
                    QQC.Label {
                        objectName: "centeringHint"
                        Layout.maximumWidth: 420
                        text: (L.CENTERING.find(c => c.key === win.prefs.idle.centered) || L.CENTERING[0]).hint
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    Item {
                        visible: win.prefs.idle.mode === "animation"
                        Kirigami.FormData.isSection: true
                    }
                    QQC.ComboBox {
                        id: artPicker
                        visible: win.prefs.idle.mode === "animation"
                        Kirigami.FormData.label: "Animation:"
                        readonly property string current: win.prefs.idle.animation || "builtin:aurora"
                        textRole: "label"
                        valueRole: "key"
                        model: [
                            { key: "builtin:aurora", label: "Aurora" },
                            { key: "builtin:wave", label: "Wave" },
                            { key: "builtin:fireflies", label: "Fireflies" },
                            { key: "builtin:cat", label: "Cat" },
                            { key: "file", label: "My own GIF or WebP…" }
                        ]
                        currentIndex: current.startsWith("builtin:") ? Math.max(0, indexOfValue(current)) : 4
                        onActivated: {
                            if (currentValue === "file")
                                animationDialog.open()
                            else
                                win.prefs.idle.animation = currentValue
                        }
                    }
                    RowLayout {
                        visible: win.prefs.idle.mode === "animation" && !artPicker.current.startsWith("builtin:")
                        Kirigami.FormData.label: "File:"
                        QQC.Label {
                            Layout.maximumWidth: 200
                            elide: Text.ElideMiddle
                            text: decodeURIComponent(artPicker.current.split("/").pop())
                        }
                        QQC.Button {
                            text: "Change…"
                            icon.name: "document-open"
                            onClicked: animationDialog.open()
                        }
                    }
                    QQC.Label {
                        visible: win.prefs.idle.mode === "animation"
                        text: "Point at the island to see it play."
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "animation"
                        text: "Only play when the pointer is on the island"
                        checked: win.prefs.idle.animateOnHoverOnly
                        onToggled: win.prefs.idle.animateOnHoverOnly = checked
                    }
                    FileDialog {
                        id: animationDialog
                        title: "Choose an animation"
                        nameFilters: ["Animations (*.gif *.webp)"]
                        onAccepted: win.prefs.idle.animation = selectedFile.toString()
                        onRejected: artPicker.currentIndex = artPicker.current.startsWith("builtin:") ? artPicker.indexOfValue(artPicker.current) : 4
                    }
                    Item { Kirigami.FormData.isSection: true }
                    // As on the island, from left to right.
                    ArrangeList {
                        objectName: "glancesArrange"
                        Kirigami.FormData.label: "Glances:"
                        Kirigami.FormData.labelAlignment: Qt.AlignTop
                        groups: L.GLANCE_SECTIONS
                        items: L.GLANCES
                        placement: L.glanceLayout(win.prefs.idle.layout)
                        checkedKeys: L.GLANCES.filter(g => win.prefs.idle[g.pref]).map(g => g.key)
                        // The pills only while they're pills; beside an animation, only the pills.
                        disabledKeys: L.GLANCES.map(g => g.key).filter(k => L.PILLS.includes(k) ? !win.prefs.behaviour.activityPills
                                                                                                : win.prefs.idle.mode !== "glances")
                        onArranged: p => win.prefs.idle.layout = JSON.stringify(p)
                        onToggled: (key, on) => win.prefs.idle[L.GLANCES.find(g => g.key === key).pref] = on
                    }
                    QQC.CheckBox {
                        objectName: "glancePreview"
                        text: "Preview on the island"
                        checked: win.glancePreview
                        onToggled: win.glancePreview = checked
                    }
                    QQC.Label {
                        objectName: "glancesHint"
                        Layout.maximumWidth: 420
                        text: "Drag a glance by its handle to move it, in its section or to another one."
                              + (win.glancePreview ? " The preview shows every glance that's on, as if each had something to show, until this window closes." : "")
                              + (win.prefs.idle.mode !== "glances" ? " Beside an animation, or on an empty island, only the music, timer and jobs pills show: those in the center go to the right end." : "")
                              + (!win.prefs.behaviour.activityPills ? " Music, the timer and jobs take the island's place instead, as Settings → Behaviour says." : "")
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    Item {
                        visible: win.prefs.idle.mode === "glances"
                        Kirigami.FormData.isSection: true
                    }
                    // These take the whole row's place, in this order: the first one wins.
                    Repeater {
                        model: [
                            { key: "activityChange", label: "When the Activity changes" },
                            { key: "events", label: "Events starting in 30 minutes or less" },
                            { key: "batteryLow", label: "Battery at 15% or less, on battery" },
                            { key: "deviceLow", label: "A Bluetooth device's battery at 15% or less" },
                            { key: "volumes", label: "Volume of each output, when more than one is playing" },
                            { key: "batteryCharging", label: "Battery charging" },
                            { key: "batteryPlugged", label: "Battery plugged in" },
                            { key: "todo", label: "Next task from the To-Do list" }
                        ]
                        delegate: QQC.CheckBox {
                            required property var modelData
                            required property int index
                            objectName: "override-" + modelData.key
                            visible: win.prefs.idle.mode === "glances"
                            Kirigami.FormData.label: index === 0 ? "Glance Override Displays:" : ""
                            text: modelData.label
                            checked: win.prefs.idle[modelData.key]
                            onToggled: win.prefs.idle[modelData.key] = checked
                        }
                    }
                    QQC.Label {
                        visible: win.prefs.idle.mode === "glances"
                        Layout.maximumWidth: 420
                        text: "Each takes the place of the glances while it applies. When more than one does, the first in this list is shown."
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    Item { Kirigami.FormData.isSection: true }
                    QQC.CheckBox {
                        objectName: "lineHeightSystem"
                        Kirigami.FormData.label: "Line height:"
                        text: "Match the system (" + Math.round(systemMetrics.height) + " px)"
                        checked: win.prefs.idle.lineHeight === 0
                        // Starts from the size it already has.
                        onToggled: win.prefs.idle.lineHeight = checked ? 0 : Math.round(win.closedLine)
                    }
                    SliderRow {
                        objectName: "lineHeightSlider"
                        enabled: win.prefs.idle.lineHeight !== 0
                        from: L.LINE_MIN; to: L.lineMax(win.prefs.shape.height); suffix: " px"
                        value: Math.round(win.closedLine)
                        onMoved: v => win.prefs.idle.lineHeight = v
                    }
                    QQC.Label {
                        objectName: "lineHeightNote"
                        Layout.maximumWidth: 360
                        text: L.lineHeightNote(win.closedLine, win.prefs.shape.height) + " Music, timers and downloads use it too."
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
            Page {
                title: "Calendar"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ComboBox {
                        objectName: "holidayCountry"
                        Kirigami.FormData.label: "Holidays and festivals:"
                        textRole: "label"
                        valueRole: "key"
                        readonly property string autoKey: L.holidayCountry("auto", Qt.locale().name)
                        model: [{ key: "auto", label: "Automatic" + (autoKey ? " (" + L.holidayLabel(autoKey) + ")" : "") }, { key: "", label: "None" }]
                               .concat(L.HOLIDAY_COUNTRIES.map(c => ({ key: c.key, label: c.label })))
                        currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.calendar.holidays))
                        onActivated: win.prefs.calendar.holidays = currentValue
                    }
                    QQC.CheckBox {
                        objectName: "observances"
                        text: "Include festivals and religious days, not only public holidays"
                        enabled: L.holidayCountry(win.prefs.calendar.holidays, Qt.locale().name) !== ""
                        checked: win.prefs.calendar.observances
                        onToggled: win.prefs.calendar.observances = checked
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Check for changes every:"
                        from: 5; to: 120; suffix: " min"
                        value: win.prefs.calendar.refreshMinutes
                        onMoved: v => win.prefs.calendar.refreshMinutes = v
                    }
                    // One child for the whole list: rows added later would otherwise land at the end of the form.
                    ColumnLayout {
                        Kirigami.FormData.label: "Calendars:"
                        Kirigami.FormData.labelAlignment: Qt.AlignTop
                        QQC.Label {
                            visible: win.calendarUrls.length === 0
                            text: "None yet"
                            opacity: 0.7
                        }
                        Repeater {
                            model: win.calendarUrls
                            delegate: RowLayout {
                                required property string modelData
                                QQC.Switch {
                                    text: L.calendarLabel(modelData)
                                    checked: !win.disabledUrls.includes(modelData)
                                    onToggled: win.prefs.calendar.disabled = win.toggled(win.disabledUrls, modelData, !checked)
                                }
                                QQC.ToolButton {
                                    icon.name: "edit-delete-remove"
                                    text: "Remove"
                                    display: QQC.AbstractButton.IconOnly
                                    QQC.ToolTip.text: text
                                    QQC.ToolTip.visible: hovered
                                    onClicked: {
                                        win.prefs.calendar.icsUrls = win.calendarUrls.filter(u => u !== modelData)
                                        win.prefs.calendar.disabled = win.disabledUrls.filter(u => u !== modelData)
                                    }
                                }
                            }
                        }
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Add a calendar:"
                        QQC.TextField {
                            id: newUrl
                            Layout.preferredWidth: 240
                            // It's a secret link, so keep it off the screen.
                            echoMode: TextInput.Password
                            placeholderText: "Secret address in iCal format"
                            onAccepted: addButton.clicked()
                        }
                        QQC.Button {
                            id: addButton
                            text: "Add"
                            enabled: /^https?:\/\//.test(newUrl.text.trim()) && !win.calendarUrls.includes(newUrl.text.trim())
                            onClicked: {
                                win.prefs.calendar.icsUrls = win.calendarUrls.concat([newUrl.text.trim()])
                                newUrl.clear()
                            }
                        }
                    }
                    QQC.Label {
                        text: "Google Calendar → Settings → your calendar → Integrate calendar → Secret address in iCal format."
                        wrapMode: Text.Wrap
                        Layout.maximumWidth: 300
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    RowLayout {
                        visible: win.calendar !== null && win.calendarUrls.length > 0
                        QQC.Button {
                            text: "Refresh now"
                            icon.name: "view-refresh"
                            onClicked: win.calendar.refresh()
                        }
                        QQC.Label {
                            opacity: 0.7
                            text: !win.calendar || !win.calendar.loaded ? ""
                                : win.calendar.ok ? "Updated " + Qt.formatTime(win.calendar.lastSuccess, "HH:mm")
                                : "Couldn't reach the calendar"
                        }
                    }
                }
            }
            Page {
                title: "Weather"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ButtonGroup { id: placeGroup }
                    QQC.RadioButton {
                        id: autoPlace
                        Kirigami.FormData.label: "Location:"
                        text: "Find automatically"
                        QQC.ButtonGroup.group: placeGroup
                        checked: win.prefs.weather.city === ""
                        onToggled: win.prefs.weather.city = ""
                    }
                    QQC.RadioButton {
                        id: manualPlace
                        text: win.prefs.weather.city !== "" ? "Use " + win.prefs.weather.city : "Use a city I choose"
                        QQC.ButtonGroup.group: placeGroup
                        checked: win.prefs.weather.city !== ""
                    }
                    RowLayout {
                        visible: manualPlace.checked
                        QQC.TextField {
                            id: cityField
                            Layout.preferredWidth: 200
                            placeholderText: "City name"
                            onAccepted: findButton.clicked()
                        }
                        QQC.Button {
                            id: findButton
                            text: "Find"
                            enabled: cityField.text.trim() !== ""
                            onClicked: win.findCity(cityField.text.trim())
                        }
                    }
                    QQC.Label {
                        id: cityStatus
                        visible: manualPlace.checked && text !== ""
                        opacity: 0.7
                    }
                    QQC.ButtonGroup { id: unitGroup }
                    QQC.RadioButton {
                        Kirigami.FormData.label: "Temperature:"
                        text: "Celsius (°C)"
                        QQC.ButtonGroup.group: unitGroup
                        checked: !win.prefs.weather.fahrenheit
                        onToggled: win.prefs.weather.fahrenheit = false
                    }
                    QQC.RadioButton {
                        text: "Fahrenheit (°F)"
                        QQC.ButtonGroup.group: unitGroup
                        checked: win.prefs.weather.fahrenheit
                        onToggled: win.prefs.weather.fahrenheit = true
                    }
                }
            }
            Page {
                title: "Pages and buttons"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    ArrangeList {
                        objectName: "pagesArrange"
                        Kirigami.FormData.label: "Panel pages:"
                        Kirigami.FormData.labelAlignment: Qt.AlignTop
                        groups: L.PAGE_GROUPS
                        items: L.PAGES
                        placement: L.pageLayout(win.prefs.panel.pages)
                        checkedKeys: L.PAGES.map(p => p.key).filter(k => !win.pagesOff.includes(k))
                        onArranged: p => win.prefs.panel.pages = JSON.stringify(p)
                        onToggled: (key, on) => win.prefs.panel.pagesOff = win.toggled(win.pagesOff, key, !on)
                    }
                    QQC.Label {
                        Layout.maximumWidth: 420
                        text: "Drag a page by its handle to move it. After the bar's own pages come the " + L.RECENT_PAGES
                              + " from the menu you used last. Notifications are only there while they're saved (Settings → Alerts)."
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    Item { Kirigami.FormData.isSection: true }
                    ArrangeList {
                        objectName: "buttonsArrange"
                        Kirigami.FormData.label: "Quick buttons:"
                        Kirigami.FormData.labelAlignment: Qt.AlignTop
                        groups: [{ key: "buttons", title: "From left to right" }]
                        items: L.QUICK_BUTTONS
                        placement: ({ buttons: L.quickOrder(win.prefs.quickButtons.order) })
                        checkedKeys: L.QUICK_BUTTONS.map(b => b.key).filter(k => !win.hiddenButtons.includes(k))
                        onArranged: p => win.prefs.quickButtons.order = JSON.stringify(p)
                        onToggled: (key, on) => win.prefs.quickButtons.hidden = win.toggled(win.hiddenButtons, key, !on)
                    }
                }
            }
            Page {
                title: "Quick links"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    // One child for the whole list: rows added later would otherwise land at the end of the form.
                    ColumnLayout {
                        Kirigami.FormData.label: "Links:"
                        Kirigami.FormData.labelAlignment: Qt.AlignTop
                        QQC.Label {
                            visible: win.links.length === 0
                            text: "None yet"
                            opacity: 0.7
                        }
                        Repeater {
                            model: win.links
                            delegate: RowLayout {
                                required property var modelData
                                required property int index
                                QQC.Label {
                                    Layout.preferredWidth: 220
                                    elide: Text.ElideRight
                                    text: (modelData.name || L.linkName(modelData.url)) + "  ·  " + L.linkName(modelData.url)
                                }
                                QQC.ToolButton {
                                    icon.name: "go-up"
                                    text: "Move up"
                                    display: QQC.AbstractButton.IconOnly
                                    enabled: index > 0
                                    QQC.ToolTip.text: text
                                    QQC.ToolTip.visible: hovered
                                    onClicked: win.saveLinks(win.moved(win.links, index, index - 1))
                                }
                                QQC.ToolButton {
                                    icon.name: "edit-delete-remove"
                                    text: "Remove"
                                    display: QQC.AbstractButton.IconOnly
                                    QQC.ToolTip.text: text
                                    QQC.ToolTip.visible: hovered
                                    onClicked: win.saveLinks(win.links.filter((_, i) => i !== index))
                                }
                            }
                        }
                    }
                    QQC.TextField {
                        id: linkAddress
                        Kirigami.FormData.label: "Add a link:"
                        Layout.preferredWidth: 280
                        placeholderText: "Site or folder, e.g. ~/Documents"
                        onAccepted: addLink.clicked()
                    }
                    RowLayout {
                        QQC.TextField {
                            id: linkName
                            Layout.preferredWidth: 200
                            placeholderText: "Name (optional)"
                            onAccepted: addLink.clicked()
                        }
                        QQC.Button {
                            id: addLink
                            text: "Add"
                            icon.name: "list-add"
                            enabled: linkAddress.text.trim() !== ""
                            onClicked: {
                                const url = L.linkUrl(linkAddress.text, StandardPaths.writableLocation(StandardPaths.HomeLocation).toString())
                                win.saveLinks(win.links.concat([{ name: linkName.text.trim(), url: url }]))
                                linkAddress.clear()
                                linkName.clear()
                            }
                        }
                    }
                    QQC.Label {
                        text: "They open from the island: ⋯ → Quick links."
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
            Page {
                title: "General"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.Switch {
                        Kirigami.FormData.label: "Start at login:"
                        objectName: "startAtLogin"
                        // Nothing else would show notifications while it hosts them, so a service always starts it.
                        enabled: win.appConfig !== null && !win.hosted
                        checked: win.hosted || (win.appConfig ? win.appConfig.autostart : false)
                        onToggled: if (win.appConfig) win.appConfig.autostart = checked
                    }
                    QQC.Button {
                        id: islandUpdate
                        objectName: "islandUpdate"
                        readonly property string step: win.updater ? win.updater.state : ""
                        readonly property bool ready: step === "available" && win.updater.blocked === ""
                        Kirigami.FormData.label: "Dynamic Island updates:"
                        enabled: win.updater !== null && win.updater.supported && step !== "checking"
                        text: step === "checking" ? "Checking…" : ready ? "Update now" : "Check for updates"
                        icon.name: ready ? "system-software-update" : "view-refresh"
                        onClicked: ready ? win.updater.update(win.prefs.behaviour.terminal) : win.updater.check()
                    }
                    QQC.Label {
                        objectName: "islandUpdateStatus"
                        Layout.maximumWidth: 360
                        visible: text !== ""
                        text: win.updater ? L.islandUpdateText(win.updater.supported, win.updater.state, win.updater.changes, win.updater.blocked, win.updater.version) : ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    QQC.Button {
                        objectName: "tourAgain"
                        Kirigami.FormData.label: "Getting started:"
                        text: "Show the tour again"
                        icon.name: "help-hint"
                        onClicked: win.tourRequested()
                    }
                    QQC.Button {
                        text: "Reset to defaults"
                        icon.name: "edit-reset"
                        onClicked: win.prefs.reset()
                    }
                    QQC.Label {
                        text: "Your calendars and animation file are kept."
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    QQC.Button {
                        objectName: "quitIsland"
                        // Its service would start it again, and nothing else would show notifications.
                        enabled: !win.hosted
                        text: "Quit Dynamic Island"
                        icon.name: "application-exit"
                        onClicked: win.quitRequested()
                    }
                    QQC.Label {
                        objectName: "quitNote"
                        Layout.maximumWidth: 360
                        text: win.hosted ? "It can't quit while it hosts notifications. Let Plasma host them first (Alerts)."
                                         : "To open it again, use the app menu."
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
        }
    }

    function findCity(name) {
        cityStatus.text = "Looking…"
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            let hit = null
            try {
                const results = JSON.parse(xhr.responseText).results
                hit = results && results.length ? results[0] : null
            } catch (e) {}
            if (xhr.status !== 200 || !hit) {
                cityStatus.text = xhr.status === 200 ? "No city found with that name" : "Couldn't search right now"
                return
            }
            win.prefs.weather.latitude = hit.latitude
            win.prefs.weather.longitude = hit.longitude
            win.prefs.weather.city = hit.name
            cityStatus.text = "Using " + hit.name + (hit.country ? ", " + hit.country : "")
            cityField.clear()
        }
        xhr.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(name))
        xhr.send()
    }

    // The setting a search result led to, flashed for a moment.
    Rectangle {
        id: flash
        property var target: null
        parent: win.contentItem
        z: 100
        radius: 6
        color: "transparent"
        border.color: Kirigami.Theme.highlightColor
        border.width: 2
        opacity: 0
        SequentialAnimation {
            id: flashAnim
            NumberAnimation { target: flash; property: "opacity"; to: 1; duration: 120 }
            PauseAnimation { duration: 900 }
            NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 400 }
        }
    }

    component Page: QQC.ScrollView {
        id: pageView
        property string title
        default property alias content: column.data
        contentWidth: availableWidth
        ColumnLayout {
            id: column
            width: pageView.availableWidth
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Heading {
                Layout.topMargin: Kirigami.Units.largeSpacing * 2
                Layout.leftMargin: Kirigami.Units.largeSpacing * 3
                text: pageView.title
                level: 2
            }
        }
    }

    component SliderRow: RowLayout {
        id: row
        property int from
        property int to
        property int value
        property int step: 1
        property string suffix
        signal moved(int v)
        QQC.Slider {
            Layout.preferredWidth: 200
            from: row.from
            to: row.to
            stepSize: row.step
            snapMode: row.step > 1 ? QQC.Slider.SnapAlways : QQC.Slider.NoSnap
            value: row.value
            onMoved: row.moved(Math.round(value / row.step) * row.step)
        }
        QQC.Label {
            text: row.value + row.suffix
            Layout.minimumWidth: 60
        }
    }
}
