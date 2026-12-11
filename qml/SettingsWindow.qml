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
    // The island's own rules for notifications of one title from one app: a switch, or one removed.
    // Main.qml turns an app's switch on with its title's.
    signal noteRuleToggled(var note, string option, bool on)
    signal noteRuleRemoved(string key, string title)
    readonly property var noteRuleApps: L.noteRuleApps(L.parseNoteRules(prefs.host.noteRules))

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
    // Opens the page with this title.
    function showPage(title) { page = Math.max(0, pages.findIndex(p => p.label === title)) }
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
            collectText(pg, i, pg.title, "", words, out, seen)
        }
        return out.slice(0, 40)
    }
    // The page's and section's titles count as part of each setting in them.
    function collectText(item, pageIndex, pageTitle, section, words, out, seen) {
        if (item.isSection === true)
            section = item.title
        // Text fields hold what the user typed, not a setting's name.
        const editable = item.cursorPosition !== undefined
        if (!editable && typeof item.text === "string" && item.text.length > 1 && item.objectName !== "searchSkip") {
            const label = item.text.replace(/:$/, "").replace(/&/g, "")
            const hay = (label + " " + section + " " + pageTitle).toLowerCase()
            const key = pageIndex + "|" + label
            if (!seen[key] && label !== pageTitle && words.every(w => hay.includes(w))) {
                seen[key] = true
                out.push({ label: label, page: pageIndex, pageTitle: pageTitle, item: item,
                           where: pageTitle + (section && section !== label ? " › " + section : "") })
            }
        }
        for (let c = 0; c < item.children.length; ++c)
            collectText(item.children[c], pageIndex, pageTitle, section, words, out, seen)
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
    // In the order of the pages below, whose titles these are.
    readonly property var pages: [
            { label: "Appearance", icon: "preferences-desktop-theme-global" },
            { label: "Idle island", icon: "preferences-desktop-screensaver" },
            { label: "Panel", icon: "view-grid" },
            { label: "Music", icon: "applications-multimedia" },
            { label: "Alerts", icon: "preferences-desktop-notification" },
            { label: "Notification rules", icon: "preferences-desktop-notification-bell" },
            { label: "Calendar", icon: "view-calendar" },
            { label: "Weather", icon: "weather-few-clouds" },
            { label: "Clipboard and links", icon: "edit-paste" },
            { label: "General", icon: "preferences-system" }
    ]

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // One page per topic, so no single page turns into a long scroll.
        ColumnLayout {
            Layout.fillHeight: true
            // Always this wide, so the pages don't move over when the window narrows.
            Layout.minimumWidth: 190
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
                            text: modelData.where
                            elide: Text.ElideRight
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
            objectName: "settingsPages"
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: win.page

            // ── How the island looks ──
            Page {
                title: "Appearance"
                Section {
                    title: "Style"
                    QQC.ButtonGroup { id: lookGroup }
                    QQC.RadioButton {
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
                }
                Section {
                    title: "Colours"
                    Field {
                        label: "Theme"
                        QQC.ComboBox {
                            objectName: "themePicker"
                            textRole: "label"
                            valueRole: "key"
                            model: [{ key: "dark", label: "Dark" }, { key: "light", label: "Light" }, { key: "system", label: "Follow Plasma" }]
                            currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.style.theme))
                            onActivated: win.prefs.style.theme = currentValue
                        }
                    }
                    Field {
                        label: "Accent colour"
                        Flow {
                            Layout.fillWidth: true
                            Layout.maximumWidth: 460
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
                        ColorDialog {
                            id: accentDialog
                            title: "Choose an accent colour"
                            selectedColor: win.prefs.style.accent
                            onAccepted: win.prefs.style.accent = selectedColor.toString()
                        }
                    }
                    Field {
                        label: "Island colour"
                        Flow {
                            Layout.fillWidth: true
                            Layout.maximumWidth: 460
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
                    }
                }
                Section {
                    title: "Transparency"
                    Field {
                        label: "Opacity"
                        SliderRow {
                            objectName: "islandOpacity"
                            from: 20; to: 100; suffix: "%"
                            value: L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent)
                            onMoved: v => win.prefs.style.opacity = v
                        }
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
                    Field {
                        label: "Blur strength"
                        visible: win.blur !== null
                        enabled: win.blur !== null && win.blur.effect !== "" && win.prefs.style.translucent
                        SliderRow {
                            objectName: "blurStrength"
                            from: 1; to: 15; suffix: ""
                            value: win.blur ? win.blur.strength : 12
                            onMoved: v => win.blur.strength = v
                        }
                    }
                    Hint {
                        visible: win.blur !== null
                        text: win.blur && win.blur.effect === "" ? "No blur effect is running in KWin."
                            : "KWin has one blur strength for every window, so this changes the blur everywhere"
                              + (win.blur && win.blur.effect === "better_blur_dx" ? " (Better Blur DX's setting)." : ".")
                    }
                }
                Section {
                    title: "Size and shape"
                    Field {
                        label: "Height"
                        SliderRow {
                            from: 24; to: 48; suffix: " px"
                            value: win.prefs.shape.height
                            onMoved: v => win.prefs.shape.height = v
                        }
                    }
                    Field {
                        label: "Width when empty"
                        SliderRow {
                            objectName: "idleWidthSlider"
                            // Up to the open panel's width.
                            from: 100; to: 860; suffix: " px"
                            value: win.prefs.shape.idleWidth
                            onMoved: v => win.prefs.shape.idleWidth = v
                        }
                    }
                    Field {
                        label: "Corner roundness"
                        SliderRow {
                            from: 0; to: 20; suffix: " px"
                            value: win.prefs.shape.radius
                            onMoved: v => win.prefs.shape.radius = v
                        }
                    }
                    Field {
                        label: "Curves at the top (notch only)"
                        enabled: win.prefs.style.look === "notch"
                        SliderRow {
                            from: 0; to: 16; suffix: " px"
                            value: win.prefs.shape.ears
                            onMoved: v => win.prefs.shape.ears = v
                        }
                    }
                }
                Section {
                    title: "Line height"
                    QQC.CheckBox {
                        objectName: "lineHeightSystem"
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
                    Hint {
                        objectName: "lineHeightNote"
                        text: L.lineHeightNote(win.closedLine, win.prefs.shape.height) + " Music, timers and downloads use it too."
                    }
                }
            }

            // ── The closed island, while nothing's going on ──
            Page {
                title: "Idle island"
                Section {
                    title: "Show"
                    QQC.ButtonGroup { id: idleGroup }
                    Repeater {
                        model: [
                            { key: "glances", label: "Glances" },
                            { key: "animation", label: "My animation" },
                            { key: "nothing", label: "Nothing" }
                        ]
                        delegate: QQC.RadioButton {
                            required property var modelData
                            text: modelData.label
                            QQC.ButtonGroup.group: idleGroup
                            checked: win.prefs.idle.mode === modelData.key
                            onToggled: win.prefs.idle.mode = modelData.key
                        }
                    }
                    Field {
                        visible: win.prefs.idle.mode === "animation"
                        label: "Animation"
                        QQC.ComboBox {
                            id: artPicker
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
                            visible: !artPicker.current.startsWith("builtin:")
                            QQC.Label {
                                Layout.maximumWidth: 240
                                elide: Text.ElideMiddle
                                text: decodeURIComponent(artPicker.current.split("/").pop())
                            }
                            QQC.Button {
                                text: "Change…"
                                icon.name: "document-open"
                                onClicked: animationDialog.open()
                            }
                        }
                        QQC.CheckBox {
                            text: "Only play when the pointer is on the island"
                            checked: win.prefs.idle.animateOnHoverOnly
                            onToggled: win.prefs.idle.animateOnHoverOnly = checked
                        }
                        Hint { text: "Point at the island to see it play." }
                        FileDialog {
                            id: animationDialog
                            title: "Choose an animation"
                            nameFilters: ["Animations (*.gif *.webp)"]
                            onAccepted: win.prefs.idle.animation = selectedFile.toString()
                            onRejected: artPicker.currentIndex = artPicker.current.startsWith("builtin:") ? artPicker.indexOfValue(artPicker.current) : 4
                        }
                    }
                }
                Section {
                    title: "Glances"
                    // As on the island, from left to right.
                    ArrangeList {
                        objectName: "glancesArrange"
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
                    Hint {
                        objectName: "glancesHint"
                        text: "Drag a glance by its handle to move it, in its section or to another one."
                              + (win.glancePreview ? " The preview shows every glance that's on, as if each had something to show, until this window closes." : "")
                              + (win.prefs.idle.mode !== "glances" ? " Beside an animation, or on an empty island, only the music, timer and jobs pills show: those in the center go to the right end." : "")
                              + (!win.prefs.behaviour.activityPills ? " Music, the timer and jobs take the island's place instead, as Music, timer and jobs below says." : "")
                    }
                }
                Section {
                    title: "Glance Override Displays"
                    visible: win.prefs.idle.mode === "glances"
                    // These take the whole row's place, in this order: the first one wins.
                    Repeater {
                        model: [
                            { key: "activityChange", label: "When the Activity changes" },
                            { key: "desktopChange", label: "When the virtual desktop changes" },
                            { key: "events", label: "Events starting in 30 minutes or less" },
                            { key: "batteryLow", label: "Battery at 15% or less, on battery" },
                            { key: "deviceLow", label: "A Bluetooth device's battery at 15% or less" },
                            { key: "jobsOverride", label: "Downloads, copies and printing (in place of their pill)" },
                            { key: "volumes", label: "Volume of each output, when more than one plays" },
                            { key: "batteryCharging", label: "Battery charging" },
                            { key: "batteryPlugged", label: "Battery plugged in" },
                            { key: "todo", label: "Next task from the To-Do list" }
                        ]
                        delegate: QQC.CheckBox {
                            required property var modelData
                            objectName: "override-" + modelData.key
                            text: modelData.label
                            checked: win.prefs.idle[modelData.key]
                            onToggled: win.prefs.idle[modelData.key] = checked
                        }
                    }
                    Hint { text: "Each takes the place of the glances while it applies. When more than one does, the first in this list is shown." }
                }
                Section {
                    title: "Keep centred"
                    QQC.ButtonGroup { id: centeringGroup }
                    Repeater {
                        model: L.CENTERING
                        delegate: QQC.RadioButton {
                            required property var modelData
                            objectName: "centering-" + modelData.key
                            text: modelData.label
                            QQC.ButtonGroup.group: centeringGroup
                            checked: win.prefs.idle.centered === modelData.key
                            onToggled: win.prefs.idle.centered = modelData.key
                        }
                    }
                    Hint {
                        objectName: "centeringHint"
                        text: (L.CENTERING.find(c => c.key === win.prefs.idle.centered) || L.CENTERING[0]).hint
                    }
                }
                Section {
                    title: "Music, timer and jobs"
                    QQC.CheckBox {
                        objectName: "activityPillsSwitch"
                        text: "Show them as small pills"
                        checked: win.prefs.behaviour.activityPills
                        onToggled: win.prefs.behaviour.activityPills = checked
                    }
                    Hint {
                        text: "When enabled, Music, Timers, and Jobs will appear as small icons on the idle island. "
                              + "When disabled, they will replace the idle island with a dedicated music, timer, or job island."
                    }
                    Field {
                        label: "Island width while activity is present"
                        enabled: !win.prefs.behaviour.activityPills
                        SliderRow {
                            from: 160; to: 420; suffix: " px"
                            value: win.prefs.shape.compactWidth
                            onMoved: v => win.prefs.shape.compactWidth = v
                        }
                    }
                    Field {
                        label: "Switch between music and the timer every X"
                        enabled: !win.prefs.behaviour.activityPills
                        SliderRow {
                            objectName: "cycleSlider"
                            from: 3; to: 30; suffix: " s"
                            value: win.prefs.behaviour.cycleSeconds
                            onMoved: v => win.prefs.behaviour.cycleSeconds = v
                        }
                    }
                    Field {
                        label: "After a swipe, stay on that one for"
                        enabled: !win.prefs.behaviour.activityPills
                        SliderRow {
                            from: 5; to: 60; suffix: " s"
                            value: win.prefs.behaviour.swipeHoldSeconds
                            onMoved: v => win.prefs.behaviour.swipeHoldSeconds = v
                        }
                    }
                }
                Section {
                    title: "Scrolling"
                    QQC.CheckBox {
                        objectName: "idleScroll"
                        text: "Scroll on the idle island to change the volume"
                        checked: win.prefs.behaviour.idleScroll
                        onToggled: win.prefs.behaviour.idleScroll = checked
                    }
                    QQC.CheckBox {
                        objectName: "hideOverride"
                        text: "Hide override: scroll up on one to hide it"
                        checked: win.prefs.behaviour.hideOverride
                        onToggled: win.prefs.behaviour.hideOverride = checked
                    }
                    Hint {
                        text: "Scrolling up on an override sends it up out of view and brings the glances down in its place; scrolling down brings it back. Another override shows as usual. While an override shows, scrolling does this instead of changing the volume."
                    }
                }
            }

            // ── The open panel ──
            Page {
                title: "Panel"
                Section {
                    title: "Opening and closing"
                    Field {
                        label: "Open the panel"
                        QQC.ButtonGroup { id: openGroup }
                        QQC.RadioButton {
                            text: "When you click the island"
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
                    }
                    Field {
                        label: "Close the panel"
                        QQC.ButtonGroup { id: closeGroup }
                        QQC.RadioButton {
                            objectName: "closeOnLeave"
                            text: "When the pointer leaves it"
                            QQC.ButtonGroup.group: closeGroup
                            checked: !win.prefs.behaviour.closeOnFocusLost
                            onToggled: win.prefs.behaviour.closeOnFocusLost = false
                        }
                        QQC.RadioButton {
                            objectName: "closeOnFocusLost"
                            text: "When you click or switch elsewhere"
                            QQC.ButtonGroup.group: closeGroup
                            checked: win.prefs.behaviour.closeOnFocusLost
                            onToggled: win.prefs.behaviour.closeOnFocusLost = true
                        }
                    }
                }
                Section {
                    title: "Top of the Open Panel"
                    QQC.CheckBox {
                        text: "Show the time"
                        checked: win.prefs.panel.time
                        onToggled: win.prefs.panel.time = checked
                    }
                    QQC.CheckBox {
                        text: "Show the date"
                        checked: win.prefs.panel.date
                        onToggled: win.prefs.panel.date = checked
                    }
                }
                Section {
                    title: "Pages"
                    ArrangeList {
                        objectName: "pagesArrange"
                        groups: L.PAGE_GROUPS
                        items: L.PAGES
                        placement: L.pageLayout(win.prefs.panel.pages)
                        checkedKeys: L.PAGES.map(p => p.key).filter(k => !win.pagesOff.includes(k))
                        onArranged: p => win.prefs.panel.pages = JSON.stringify(p)
                        onToggled: (key, on) => win.prefs.panel.pagesOff = win.toggled(win.pagesOff, key, !on)
                    }
                    Hint {
                        text: "Drag a page by its handle to move it. The last " + L.RECENT_PAGES + " from \"" + L.PAGE_GROUPS.find(g => g.key === "menu").title + "\" used will be visible as well."
                    }
                }
                Section {
                    title: "Quick buttons"
                    ArrangeList {
                        objectName: "buttonsArrange"
                        groups: [{ key: "buttons", title: "From left to right" }]
                        items: L.QUICK_BUTTONS
                        placement: ({ buttons: L.quickOrder(win.prefs.quickButtons.order) })
                        checkedKeys: L.QUICK_BUTTONS.map(b => b.key).filter(k => !win.hiddenButtons.includes(k))
                        onArranged: p => win.prefs.quickButtons.order = JSON.stringify(p)
                        onToggled: (key, on) => win.prefs.quickButtons.hidden = win.toggled(win.hiddenButtons, key, !on)
                    }
                }
            }

            // ── Music, wherever it shows ──
            Page {
                title: "Music"
                Section {
                    title: "Paused music"
                    Field {
                        label: "Keep it on the island for"
                        SliderRow {
                            from: 1; to: 60; suffix: " min"
                            value: win.prefs.behaviour.pausedMinutes
                            onMoved: v => win.prefs.behaviour.pausedMinutes = v
                        }
                    }
                }
                Section {
                    title: "Covers"
                    QQC.CheckBox {
                        objectName: "coverLookup"
                        text: "Find missing covers"
                        checked: win.prefs.behaviour.coverLookup
                        onToggled: win.prefs.behaviour.coverLookup = checked
                    }
                    Hint {
                        text: "Looks the song up on iTunes (sending the artist and title to Apple), uses a YouTube video's thumbnail, or the website's icon."
                    }
                    QQC.CheckBox {
                        objectName: "coverTint"
                        text: "Tint the music controls with the cover's colour"
                        checked: win.prefs.style.coverTint
                        onToggled: win.prefs.style.coverTint = checked
                    }
                    QQC.CheckBox {
                        objectName: "liveBars"
                        text: "Level bars follow the sound"
                        checked: win.prefs.style.liveBars
                        onToggled: win.prefs.style.liveBars = checked
                    }
                }
                Section {
                    title: "Lyrics"
                    QQC.CheckBox {
                        objectName: "lyricsSwitch"
                        text: "Show lyrics in the Music tab"
                        checked: win.prefs.behaviour.lyrics
                        onToggled: win.prefs.behaviour.lyrics = checked
                    }
                    QQC.CheckBox {
                        objectName: "pillLyricsSwitch"
                        text: "Show the line being sung in place of the title on the island"
                        enabled: win.prefs.behaviour.lyrics && !win.prefs.behaviour.activityPills
                        checked: win.prefs.behaviour.pillLyrics
                        onToggled: win.prefs.behaviour.pillLyrics = checked
                    }
                    Hint {
                        text: "The song is sent to the sources below while its lyrics are shown."
                              + (win.prefs.behaviour.activityPills ? " The line on the island needs music to take its place, not a pill (Idle island → Music, timer and jobs)." : "")
                    }
                    Field {
                        label: "Sources"
                        enabled: win.prefs.behaviour.lyrics
                        Repeater {
                            model: L.lyricSources
                            delegate: QQC.CheckBox {
                                required property var modelData
                                objectName: "lyricSource_" + modelData.key
                                text: modelData.label + " (" + modelData.note + ")"
                                checked: !win.lyricSourcesOff.includes(modelData.key)
                                onToggled: win.prefs.behaviour.lyricSourcesOff = win.toggled(win.lyricSourcesOff, modelData.key, !checked)
                            }
                        }
                    }
                }
            }

            // ── Notifications and the island's own pop-ups ──
            Page {
                title: "Alerts"
                // Who hosts notifications. It takes more than a setting, so a script does it, in
                // a terminal that says what it will change and asks first.
                Section {
                    title: "Notifications"
                    QQC.Label {
                        objectName: "hostStatus"
                        Layout.fillWidth: true
                        Layout.maximumWidth: 460
                        text: L.hostText(win.hosted, win.hostState)
                        color: L.hostTrouble(win.hosted, win.hostState) ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
                        wrapMode: Text.Wrap
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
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
                    Hint {
                        text: win.hosted ? "KDE's settings decide which notifications show and are kept, and for how long they stay up."
                                         : "Hosting them adds replies, files and formatted text, and shows up to three side by side. A terminal opens, says what will change and asks first. Every change is recorded, with how to undo it."
                    }
                    QQC.Label {
                        id: hostNote
                        visible: false
                        Layout.fillWidth: true
                        Layout.maximumWidth: 460
                        text: "This needs a terminal (General → Terminal) and the source folder the island was built in."
                        wrapMode: Text.Wrap
                        color: Kirigami.Theme.negativeTextColor
                    }
                }
                Section {
                    title: "Show on the island"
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
                            objectName: "show-" + modelData.key
                            // As the host, it's the only one to show them.
                            visible: !(modelData.key === "notifications" && win.hosted)
                            text: modelData.label
                            checked: win.prefs.show[modelData.key]
                            onToggled: win.prefs.show[modelData.key] = checked
                        }
                    }
                }
                // What still comes in front of a full-screen game or film.
                Section {
                    title: "Over full-screen apps"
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
                            objectName: "fullScreen-" + modelData.key
                            visible: !(modelData.key === "allNotifications" && win.hosted)
                            text: modelData.label
                            checked: win.prefs.fullScreen[modelData.key]
                            onToggled: win.prefs.fullScreen[modelData.key] = checked
                        }
                    }
                    Field {
                        objectName: "urgentApps"
                        visible: !win.hosted
                        label: "Urgent apps, whose notifications show too"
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
                }
                Section {
                    title: "History"
                    QQC.CheckBox {
                        objectName: "historySave"
                        text: "Save notifications"
                        checked: win.prefs.history.save
                        onToggled: win.prefs.history.save = checked
                    }
                    Field {
                        label: "Keep them for"
                        enabled: win.prefs.history.save
                        QQC.ComboBox {
                            objectName: "historyDays"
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
                    }
                    // Switching a kind or an app off only stops new ones; what is saved stays.
                    Field {
                        label: "Save them from"
                        visible: !win.hosted
                        Repeater {
                            model: [
                                { key: "system", label: "System" },
                                { key: "apps", label: "Apps" },
                                { key: "others", label: "Others" }
                            ]
                            delegate: ColumnLayout {
                                id: kind
                                required property var modelData
                                visible: !win.hosted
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
            }

            // ── The island's own rules for titles, made with a notification's gear ──
            Page {
                title: "Notification rules"
                Section {
                    title: "How they work"
                    Hint {
                        text: "Rules for notifications with one title from one app, kept by the island on top of KDE's settings for the app. "
                              + "Make one with the gear on a notification, on its popup or in the history. A title only gets what its app allows: "
                              + "turning one of its switches on here turns its app's on too."
                    }
                    Hint {
                        objectName: "noteRulesNotHosted"
                        visible: !win.hosted
                        text: "The island doesn't host notifications just now, so these aren't followed (Alerts → Notifications)."
                    }
                    QQC.Label {
                        objectName: "noteRulesNone"
                        visible: win.noteRuleApps.length === 0
                        text: "None yet."
                        opacity: 0.7
                    }
                }
                // A table, by app: the app above its titles, each with a switch for each rule.
                Section {
                    title: "Rules"
                    visible: win.noteRuleApps.length > 0
                    RuleRow {
                        objectName: "noteRulesHead"
                        head: true
                    }
                    Repeater {
                        model: win.noteRuleApps
                        delegate: ColumnLayout {
                            id: ruleApp
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.topMargin: Kirigami.Units.smallSpacing
                            spacing: 2
                            RowLayout {
                                objectName: "noteRuleApp-" + ruleApp.modelData.key
                                spacing: Kirigami.Units.smallSpacing
                                Kirigami.Icon {
                                    implicitWidth: Kirigami.Units.iconSizes.small
                                    implicitHeight: Kirigami.Units.iconSizes.small
                                    source: ruleApp.modelData.key.startsWith("@other:") ? "applications-other" : L.iconSource(ruleApp.modelData.icon)
                                    fallback: "preferences-desktop-notification"
                                }
                                QQC.Label {
                                    text: ruleApp.modelData.name
                                    textFormat: Text.PlainText
                                    font.weight: Font.DemiBold
                                }
                            }
                            Repeater {
                                model: ruleApp.modelData.titles
                                delegate: RuleRow {
                                    required property var modelData
                                    app: ruleApp.modelData
                                    rule: modelData
                                }
                            }
                        }
                    }
                }
            }

            Page {
                title: "Calendar"
                Section {
                    title: "Holidays and festivals"
                    Field {
                        label: "Country"
                        QQC.ComboBox {
                            objectName: "holidayCountry"
                            textRole: "label"
                            valueRole: "key"
                            readonly property string autoKey: L.holidayCountry("auto", Qt.locale().name)
                            model: [{ key: "auto", label: "Automatic" + (autoKey ? " (" + L.holidayLabel(autoKey) + ")" : "") }, { key: "", label: "None" }]
                                   .concat(L.HOLIDAY_COUNTRIES.map(c => ({ key: c.key, label: c.label })))
                            currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.calendar.holidays))
                            onActivated: win.prefs.calendar.holidays = currentValue
                        }
                    }
                    QQC.CheckBox {
                        objectName: "observances"
                        text: "Include festivals and religious days"
                        enabled: L.holidayCountry(win.prefs.calendar.holidays, Qt.locale().name) !== ""
                        checked: win.prefs.calendar.observances
                        onToggled: win.prefs.calendar.observances = checked
                    }
                }
                Section {
                    title: "Calendars"
                    // One child for the whole list: rows added later would otherwise land at the end of the section.
                    ColumnLayout {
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
                    Field {
                        label: "Add a calendar"
                        RowLayout {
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
                        Hint { text: "Google Calendar → Settings → your calendar → Integrate calendar → Secret address in iCal format." }
                    }
                    Field {
                        label: "Check for changes every"
                        SliderRow {
                            from: 5; to: 120; suffix: " min"
                            value: win.prefs.calendar.refreshMinutes
                            onMoved: v => win.prefs.calendar.refreshMinutes = v
                        }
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
                Section {
                    title: "Location"
                    QQC.ButtonGroup { id: placeGroup }
                    QQC.RadioButton {
                        id: autoPlace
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
                }
                Section {
                    title: "Temperature"
                    QQC.ButtonGroup { id: unitGroup }
                    QQC.RadioButton {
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

            // ── What the Clipboard and Quick links pages hold ──
            Page {
                title: "Clipboard and links"
                Section {
                    title: "Clipboard history"
                    QQC.ButtonGroup { id: clipboardGroup }
                    QQC.RadioButton {
                        objectName: "clipboardPlasma"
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
                    Hint {
                        objectName: "clipboardMissing"
                        visible: win.prefs.behaviour.plasmaClipboard && win.plasmaClipboard !== null && !win.plasmaClipboard.available
                        text: "Plasma's history wasn't found, so the island saves its own for now."
                    }
                }
                Section {
                    title: "Quick links"
                    Hint { text: "They open from the island: ⋯ → Quick links." }
                    // One child for the whole list: rows added later would otherwise land at the end of the section.
                    ColumnLayout {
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
                    Field {
                        label: "Add a link"
                        QQC.TextField {
                            id: linkAddress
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
                    }
                }
            }

            Page {
                title: "General"
                Section {
                    title: "Startup"
                    QQC.Switch {
                        objectName: "startAtLogin"
                        text: "Start at login"
                        // Nothing else would show notifications while it hosts them, so a service always starts it.
                        enabled: win.appConfig !== null && !win.hosted
                        checked: win.hosted || (win.appConfig ? win.appConfig.autostart : false)
                        onToggled: if (win.appConfig) win.appConfig.autostart = checked
                    }
                    Hint {
                        visible: win.hosted
                        text: "Always on while the island hosts notifications."
                    }
                }
                Section {
                    title: "Hiding"
                    QQC.CheckBox {
                        objectName: "dodgeWindows"
                        text: "Hide the island when a window is behind it"
                        checked: win.prefs.behaviour.dodgeWindows
                        onToggled: win.prefs.behaviour.dodgeWindows = checked
                    }
                    QQC.CheckBox {
                        objectName: "miniWhenHidden"
                        Layout.leftMargin: Kirigami.Units.gridUnit
                        text: "Show the ultra-compact layout instead"
                        enabled: win.prefs.behaviour.dodgeWindows
                        checked: win.prefs.behaviour.miniWhenHidden
                        onToggled: win.prefs.behaviour.miniWhenHidden = checked
                    }
                    Field {
                        Layout.leftMargin: Kirigami.Units.gridUnit * 2
                        label: "In it, show"
                        enabled: win.prefs.behaviour.dodgeWindows && win.prefs.behaviour.miniWhenHidden
                        QQC.ComboBox {
                            id: miniPicker
                            objectName: "miniShows"
                            readonly property string current: win.prefs.behaviour.miniShows || "time"
                            textRole: "label"
                            valueRole: "key"
                            model: [
                                { key: "time", label: "The time" },
                                { key: "builtin:aurora", label: "Aurora" },
                                { key: "builtin:wave", label: "Wave" },
                                { key: "builtin:fireflies", label: "Fireflies" },
                                { key: "builtin:cat", label: "Cat" },
                                { key: "file", label: "My own GIF or WebP…" }
                            ]
                            currentIndex: current === "time" || current.startsWith("builtin:") ? Math.max(0, indexOfValue(current)) : 5
                            onActivated: {
                                if (currentValue === "file")
                                    miniAnimationDialog.open()
                                else
                                    win.prefs.behaviour.miniShows = currentValue
                            }
                        }
                        QQC.Label {
                            visible: miniPicker.currentIndex === 5
                            Layout.maximumWidth: 240
                            elide: Text.ElideMiddle
                            text: decodeURIComponent(miniPicker.current.split("/").pop())
                        }
                        FileDialog {
                            id: miniAnimationDialog
                            title: "Choose an animation for the small island"
                            nameFilters: ["Animations (*.gif *.webp)"]
                            onAccepted: win.prefs.behaviour.miniShows = selectedFile.toString()
                            onRejected: miniPicker.currentIndex = Qt.binding(() => miniPicker.current === "time" || miniPicker.current.startsWith("builtin:")
                                                                                   ? Math.max(0, miniPicker.indexOfValue(miniPicker.current)) : 5)
                        }
                    }
                    Field {
                        Layout.leftMargin: Kirigami.Units.gridUnit * 2
                        label: "Approach proximity"
                        enabled: win.prefs.behaviour.dodgeWindows && win.prefs.behaviour.miniWhenHidden
                        SliderRow {
                            objectName: "miniApproach"
                            from: 0; to: 300; step: 5; suffix: " px"
                            value: win.prefs.behaviour.miniApproach
                            // Return Proximity is never less: it goes up with it, or along with
                            // it either way while they're linked.
                            onMoved: v => {
                                win.prefs.behaviour.miniApproach = v
                                if (win.prefs.behaviour.miniLinked || win.prefs.behaviour.miniRetreat < v)
                                    win.prefs.behaviour.miniRetreat = v
                            }
                        }
                    }
                    Field {
                        Layout.leftMargin: Kirigami.Units.gridUnit * 2
                        label: "Return Proximity"
                        enabled: win.prefs.behaviour.dodgeWindows && win.prefs.behaviour.miniWhenHidden
                        SliderRow {
                            objectName: "miniRetreat"
                            from: 0; to: 300; step: 5; suffix: " px"
                            value: Math.max(win.prefs.behaviour.miniRetreat, win.prefs.behaviour.miniApproach)
                            // Linked, it moves Approach Proximity too, down as well as up.
                            least: win.prefs.behaviour.miniLinked ? from : win.prefs.behaviour.miniApproach
                            onMoved: v => {
                                win.prefs.behaviour.miniRetreat = v
                                if (win.prefs.behaviour.miniLinked)
                                    win.prefs.behaviour.miniApproach = v
                            }
                        }
                        QQC.ToolButton {
                            objectName: "miniLinked"
                            checkable: true
                            checked: win.prefs.behaviour.miniLinked
                            icon.name: checked ? "link" : "remove-link"
                            display: QQC.AbstractButton.IconOnly
                            text: checked ? "Unlink from Approach Proximity" : "Link to Approach Proximity"
                            QQC.ToolTip.visible: hovered
                            QQC.ToolTip.text: checked ? "Linked: the two move together. Click to set them apart."
                                                      : "Link: keep Return Proximity the same as Approach Proximity"
                            QQC.ToolTip.delay: 500
                            onToggled: {
                                win.prefs.behaviour.miniLinked = checked
                                if (checked)
                                    win.prefs.behaviour.miniRetreat = win.prefs.behaviour.miniApproach
                            }
                        }
                    }
                    Hint {
                        Layout.leftMargin: Kirigami.Units.gridUnit
                        enabled: win.prefs.behaviour.dodgeWindows
                        text: "The island shrinks to just the time, or an animation, and the mic and camera dots while they're in use. When the pointer comes within the approach proximity of it, it goes up off the screen, so you can click what's behind it; it comes back once the pointer is further away than the return distance, never less than the approach. Waiting at the edge above it grows it back into the island. It doesn't show over full-screen apps."
                    }
                    QQC.CheckBox {
                        objectName: "fullScreenEdge"
                        text: "Over full-screen apps, bring the island out from the edge too"
                        checked: win.prefs.behaviour.fullScreenEdge
                        onToggled: win.prefs.behaviour.fullScreenEdge = checked
                    }
                    Field {
                        label: "Bring it out with the pointer at the top edge for"
                        enabled: win.prefs.behaviour.dodgeWindows || win.prefs.behaviour.fullScreenEdge
                        SliderRow {
                            objectName: "revealDelay"
                            from: 0; to: 3000; step: 100; suffix: " ms"
                            value: win.prefs.behaviour.revealDelay
                            onMoved: v => win.prefs.behaviour.revealDelay = v
                        }
                    }
                }
                Section {
                    title: "Terminal"
                    QQC.ComboBox {
                        objectName: "terminalPicker"
                        textRole: "label"
                        valueRole: "key"
                        model: L.terminalChoices(win.installedTerminals, win.prefs.behaviour.terminal)
                        currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.behaviour.terminal))
                        onActivated: win.prefs.behaviour.terminal = currentValue
                    }
                    Hint {
                        objectName: "terminalNote"
                        text: L.terminalText(win.installedTerminals, win.prefs.behaviour.terminal)
                    }
                }
                Section {
                    title: "Dynamic Island updates"
                    QQC.Button {
                        id: islandUpdate
                        objectName: "islandUpdate"
                        readonly property string step: win.updater ? win.updater.state : ""
                        readonly property bool ready: step === "available" && win.updater.blocked === ""
                        enabled: win.updater !== null && win.updater.supported && step !== "checking"
                        text: step === "checking" ? "Checking…" : ready ? "Update now" : "Check for updates"
                        icon.name: ready ? "system-software-update" : "view-refresh"
                        onClicked: ready ? win.updater.update(win.prefs.behaviour.terminal) : win.updater.check()
                    }
                    Hint {
                        objectName: "islandUpdateStatus"
                        visible: text !== ""
                        text: win.updater ? L.islandUpdateText(win.updater.supported, win.updater.state, win.updater.changes, win.updater.blocked, win.updater.version) : ""
                        textFormat: Text.PlainText
                    }
                }
                Section {
                    title: "Source code"
                    Kirigami.UrlButton {
                        objectName: "repoLink"
                        url: L.REPO_URL
                        text: L.REPO_URL.replace(/^https:\/\//, "")
                    }
                    Hint { text: "Where updates come from, what's changed, and where to report a problem." }
                }
                Section {
                    title: "Troubleshooting"
                    QQC.CheckBox {
                        objectName: "debugLog"
                        text: "Log what the island does"
                        checked: win.prefs.behaviour.debugLog
                        onToggled: win.prefs.behaviour.debugLog = checked
                    }
                    Hint {
                        text: "Writes your scrolls on the island, each change in what it does, and where every element on it is at each animation's start and end and every frame in between, to its log, to help track down a problem. Read it with journalctl --user -u dynamic-island; the lines start with island-debug. It writes a lot: leave it off otherwise."
                    }
                }
                Section {
                    title: "Getting started"
                    QQC.Button {
                        objectName: "tourAgain"
                        text: "Show the tour again"
                        icon.name: "help-hint"
                        onClicked: win.tourRequested()
                    }
                }
                Section {
                    title: "Reset and quit"
                    QQC.Button {
                        text: "Reset to defaults"
                        icon.name: "edit-reset"
                        onClicked: win.prefs.reset()
                    }
                    Hint { text: "Your calendars and animation file are kept." }
                    QQC.Button {
                        objectName: "quitIsland"
                        // Its service would start it again, and nothing else would show notifications.
                        enabled: !win.hosted
                        text: "Quit Dynamic Island"
                        icon.name: "application-exit"
                        onClicked: win.quitRequested()
                    }
                    Hint {
                        objectName: "quitNote"
                        text: win.hosted ? "It can't quit while it hosts notifications. Let Plasma host them first (Alerts)."
                                         : "To open it again, use the app menu."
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

    // A page: its title, then its sections, top to bottom and lined up on the left.
    component Page: QQC.ScrollView {
        id: pageView
        property string title
        default property alias content: column.data
        contentWidth: availableWidth
        contentHeight: column.implicitHeight + Kirigami.Units.largeSpacing * 3
        ColumnLayout {
            id: column
            width: pageView.availableWidth
            spacing: Kirigami.Units.largeSpacing * 2
            Kirigami.Heading {
                Layout.topMargin: Kirigami.Units.largeSpacing * 2
                Layout.leftMargin: Kirigami.Units.largeSpacing * 3
                text: pageView.title
                level: 2
            }
        }
    }

    // A titled group of settings, set in from its title.
    component Section: ColumnLayout {
        id: section
        readonly property bool isSection: true
        property string title
        default property alias content: body.data
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing * 3
        Layout.rightMargin: Kirigami.Units.largeSpacing * 3
        spacing: Kirigami.Units.smallSpacing
        QQC.Label {
            Layout.fillWidth: true
            text: section.title
            font.weight: Font.DemiBold
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.1
            wrapMode: Text.Wrap
        }
        ColumnLayout {
            id: body
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit
            spacing: Kirigami.Units.smallSpacing
        }
    }

    // A setting with its name above it.
    component Field: ColumnLayout {
        id: field
        property string label
        default property alias content: fieldBody.data
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        spacing: 2
        QQC.Label {
            visible: field.label !== ""
            Layout.fillWidth: true
            text: field.label
            wrapMode: Text.Wrap
        }
        ColumnLayout {
            id: fieldBody
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
        }
    }

    // Small print under a setting.
    component Hint: QQC.Label {
        Layout.fillWidth: true
        Layout.maximumWidth: 460
        wrapMode: Text.Wrap
        opacity: 0.7
        font: Kirigami.Theme.smallFont
    }

    // A row of the notification rules' table, under its app, or with head the column names: the
    // title, a switch for each rule, and a button to remove it.
    component RuleRow: RowLayout {
        id: ruleRow
        property bool head: false
        property var app: null
        property var rule: null
        Layout.fillWidth: true
        // Set in under the app's name.
        Layout.leftMargin: Kirigami.Units.iconSizes.small + Kirigami.Units.smallSpacing
        spacing: 6
        QQC.Label {
            Layout.fillWidth: true
            Layout.minimumWidth: 60
            Layout.preferredWidth: 160
            text: ruleRow.head ? "Title" : ruleRow.rule.title || "(no title)"
            textFormat: Text.PlainText
            font: ruleRow.head ? Kirigami.Theme.smallFont : Kirigami.Theme.defaultFont
            opacity: ruleRow.head ? 0.7 : 1
            elide: Text.ElideRight
        }
        Repeater {
            model: L.NOTE_RULES
            delegate: Item {
                id: cell
                required property var modelData
                Layout.preferredWidth: 46
                Layout.preferredHeight: Math.max(name.implicitHeight, 22)
                QQC.Label {
                    id: name
                    visible: ruleRow.head
                    width: parent.width
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: cell.modelData.short
                    font: Kirigami.Theme.smallFont
                    opacity: 0.7
                    wrapMode: Text.Wrap
                }
                AccentSwitch {
                    visible: !ruleRow.head
                    anchors.centerIn: parent
                    objectName: ruleRow.head ? "" : "noteRule-" + ruleRow.rule.title + "-" + cell.modelData.key
                    checked: !ruleRow.head && ruleRow.rule[cell.modelData.key]
                    onSwitched: on => win.noteRuleToggled({ desktopEntry: ruleRow.app.desktopEntry, service: ruleRow.app.service, app: ruleRow.app.name,
                                                            appIcon: ruleRow.app.icon, title: ruleRow.rule.title }, cell.modelData.key, on)
                    QQC.ToolTip.text: cell.modelData.label
                    QQC.ToolTip.visible: hovered
                    QQC.ToolTip.delay: 500
                }
            }
        }
        Item {
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            QQC.ToolButton {
                objectName: ruleRow.head ? "" : "noteRuleRemove"
                visible: !ruleRow.head
                anchors.fill: parent
                icon.name: "edit-delete-remove"
                text: "Remove"
                display: QQC.AbstractButton.IconOnly
                QQC.ToolTip.text: "Remove this rule: the title goes back to following its app"
                QQC.ToolTip.visible: hovered
                onClicked: win.noteRuleRemoved(ruleRow.app.key, ruleRow.rule.title)
            }
        }
    }

    // A switch in the island's accent colour, as in its notification menus.
    component AccentSwitch: Rectangle {
        id: accentSwitch
        property bool checked: false
        readonly property bool hovered: switchArea.containsMouse
        signal switched(bool on)
        implicitWidth: 30
        implicitHeight: 16
        width: 30
        height: 16
        radius: 8
        color: checked ? win.prefs.style.accent : Kirigami.Theme.disabledTextColor
        Behavior on color { ColorAnimation { duration: 120 } }
        Rectangle {
            x: accentSwitch.checked ? parent.width - width - 2 : 2
            y: 2
            width: 12
            height: 12
            radius: 6
            color: "white"
            Behavior on x { NumberAnimation { duration: 120 } }
        }
        MouseArea {
            id: switchArea
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: accentSwitch.switched(!accentSwitch.checked)
        }
    }

    component SliderRow: RowLayout {
        id: row
        property int from
        property int to
        property int value
        property int step: 1
        property string suffix
        // The lowest it can be moved to, when that's more than from: the handle stops there.
        property int least: from
        signal moved(int v)
        QQC.Slider {
            Layout.preferredWidth: 200
            from: row.from
            to: row.to
            stepSize: row.step
            snapMode: row.step > 1 ? QQC.Slider.SnapAlways : QQC.Slider.NoSnap
            value: row.value
            onMoved: {
                row.moved(Math.max(row.least, Math.round(value / row.step) * row.step))
                // Back to what it was set to, should that differ from where it was dragged.
                value = Qt.binding(() => row.value)
            }
        }
        QQC.Label {
            text: row.value + row.suffix
            Layout.minimumWidth: 60
        }
    }
}
