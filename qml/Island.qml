import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Shapes
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import "logic.js" as L
import "weather.js" as W

Item {
    id: island

    property var player: null
    // The position to show, counted on between the player's own updates.
    readonly property real livePosition: clock.value
    readonly property LivePosition songClock: clock
    LivePosition { id: clock; player: island.player; active: island.mode === "peek" || island.mode === "open" || island.wantsLyrics }
    // Players to pick from in the Music tab (PlayerSource.choices), and the pick.
    property var playerChoices: []
    signal playerPicked(var p)
    // The player's cover as PlayerSource holds it; player.artUrl itself can blink out.
    property string artUrl: ""
    // Of the website it's playing from (SiteIcons), for when there's no cover.
    property string siteIcon: ""
    // The cover's colour (CoverColor), when there is one; music controls use musicTint.
    // Theme: light or dark colours for everything inside, and a see-through fill KWin blurs behind.
    property bool lightTheme: false
    // A background colour of the user's own (transparent for the theme's), how opaque the island
    // is (0..1), and whether KWin blurs what shows through.
    property color customColor: "transparent"
    property real fillOpacity: 1
    property bool blurBehind: false
    readonly property bool translucent: fillOpacity < 0.999
    readonly property var theme: L.themeColors(lightTheme, customColor.a > 0 ? customColor : "")
    // Dark text on a custom colour counts as the light look (it gets the faint edge too).
    readonly property bool lightLook: customColor.a > 0 ? theme.light === true : lightTheme
    palette.window: theme.window
    palette.windowText: theme.windowText
    palette.text: theme.text
    palette.placeholderText: theme.placeholderText
    palette.mid: theme.mid
    palette.base: theme.base
    palette.alternateBase: theme.alternateBase
    palette.button: theme.button
    palette.dark: theme.dark
    palette.brightText: theme.brightText
    // What the window's blur should cover: the island's shape while it's visible.
    readonly property real blurRadius: notch.r
    // The speakers' level (0..1) for the bars, or -1; wantsLevel says when it's needed.
    property real audioLevel: -1
    readonly property bool wantsLevel: playing && (activityPills ? mode === "idle" && goingOn.includes("music") : mode === "compact" && activity === "music")
    // The current lyric line takes the title's place on the pill. wantsLyrics says when lyrics
    // are worth asking for; LyricsSource does the asking (and only then).
    property bool pillLyrics: true
    readonly property bool wantsLyrics: pillLyrics && playing && mode === "compact" && activity === "music"
    readonly property bool showsLyricLine: wantsLyrics && lyrics !== null && lyrics.state === "synced"
    readonly property string pillLyric: showsLyricLine ? L.lyricTextAt(lyrics.lines, clock.value / 1000) : ""
    // The line's own width, so the pill can grow to fit it rather than scroll it.
    TextMetrics {
        id: lyricMetrics
        font.pointSize: island.textPoints
        font.weight: Font.DemiBold
        text: island.pillLyric
    }
    // The width the compact pill needs for the line, and the most it may take on the screen.
    // 8 before the cover, 8 either side of the words and 10 at the edge, besides the cover and the bars.
    readonly property real compactEnds: 34 + chipHeight + musicBars.width
    readonly property int compactPillWidth: {
        if (!showsLyricLine)
            return compactWidth
        const room = Math.ceil(lyricMetrics.advanceWidth + compactEnds) + 4
        if (room <= compactWidth)
            return compactWidth
        // A line that needs a wider pill gets a little air on either side of it.
        const most = Math.max(compactWidth, Math.min(parent ? parent.width : 900, 900) - 20 - indicatorWidth)
        return Math.min(room + 24, most)
    }
    property bool coverTinted: false
    property color coverTint: "transparent"
    readonly property color musicTint: coverTinted ? coverTint : palette.accent
    Behavior on coverTint { ColorAnimation { duration: 400 } }
    // The timer the island shows: of several, the one that ends first (TimersModel.soonest).
    property var timer: null
    // TimersModel: how many there are, and the list on hover; null with only `timer`.
    property var timers: null
    readonly property int timerCount: timers ? timers.count : (timerActive ? 1 : 0)
    readonly property int timerRows: Math.min(timerCount, 4)
    property var weather: null
    property var calendar: null
    property var sound: null
    property var clipboard: null
    property var notes: null
    property var todos: null
    property var lyrics: null
    // Holiday calendar (CalendarSource) for the panel's calendar and Up next.
    property var holidays: null
    property bool observances: true
    // Ticks a task off from the idle pill.
    signal todoDone(string id)
    // NotificationHistory for the Notifications tab, and its new count for the tab's badge.
    property var history: null
    property int newNotifications: 0
    // The amber chip only joins the glances: an animation or an empty pill stays as it is.
    // At the very right end of the idle island, right of its right section: the mic, camera and shelf.
    readonly property real chipsWidth: indicatorWidth
    signal notificationsLeft()
    // While the island hosts notifications (see HomePanel).
    property var liveNotes: ({})
    property string noteSession: ""
    property var noteSettings: null
    // The island's own rules for titles, and a switch in a saved notification's gear menu.
    property var noteRules: ({})
    signal noteAppRuleToggled(var row, string option, bool on)
    signal noteTitleRuleToggled(var row, string option, bool on)
    signal noteSoundRequested(string service, string event)
    signal noteConfigured(var row)
    signal noteActivated(string hostId)
    signal noteActionClicked(string hostId, string key)
    signal noteReplied(string hostId, string text)
    signal noteClosed(string hostId)
    // What the helper widget can do with jobs, by their id, and a click on one of its buttons.
    property var jobControls: ({})
    signal jobControlled(string id, string action)
    // The panel's pages (HomePanel): in the bar or the ⋯ menu, those off, and the ones used last.
    property var pageLayout: L.pageLayout("")
    property var pagesOff: L.PAGES_OFF
    property var recentPages: []
    // A page of the ⋯ menu was opened: recent is the ones used last now, most recent first.
    signal pagesUsed(var recent)
    // The page the panel opens on, unless one is asked for: the first in the bar.
    readonly property string firstPage: {
        const tabs = L.panelTabs(pageLayout, pagesOff, recentPages, history && history.settings && history.settings.save ? [] : ["notifications"])
        return tabs.bar.concat(tabs.recent)[0] || "home"
    }
    // The clipboard and notes tabs need typing; the rest of the time the island never takes the keyboard.
    readonly property bool wantsKeyboard: open && panelLoader.item !== null && (panelLoader.item.wantsKeyboard || takesKeyboard)
    property bool systemControls: true
    property bool open: false
    readonly property bool hovered: hover.hovered
    // Not named `state`: Item already has a `state` property.
    readonly property bool timerActive: timer !== null && (timer.running || timer.paused)
    // Music, the timer and jobs take over the closed pill in turn. With activityPills, the idle one
    // stays, and each is a small pill at its right end; pointing at one for peekDelay opens its peek.
    property bool activityPills: false
    // Which of those pills there are; one left out has no pill and no peek.
    property var pills: ({ music: true, timer: true, jobs: true })
    property int peekDelay: 400
    // A small pill isn't in the way, so paused music keeps its own for as long as it keeps its player.
    readonly property var goingOn: activityPills ? L.activities(player !== null && pills.music !== false, timerActive && pills.timer !== false,
                                                                jobs.count > 0 && (pills.jobs !== false || glances.jobsOverride === true))
                                                 : L.activities(playing, timerActive, jobs.count > 0)
    onGoingOnChanged: if (!goingOn.includes(peeking)) peeking = ""
    // The pill the pointer's on, and the one whose peek is open until the pointer leaves the island.
    property string pointedAt: ""
    property Item pointedItem: null
    property string peeking: ""
    onPeekingChanged: if (peeking === "") peekReach = 0
    // How far from the middle of the screen that pill reaches. Its peek does too, with some to spare:
    // if the pointer was outside it, it would close as soon as it opened, over and over.
    property real peekReach: 0
    function pointAt(name, on, item) {
        if (on) {
            pointedItem = item
            pointedAt = name
        } else if (pointedAt === name) {
            pointedAt = ""
            pointedItem = null
        }
    }
    onPointedAtChanged: pointedAt !== "" ? peekTimer.restart() : peekTimer.stop()
    Timer {
        id: peekTimer
        interval: island.peekDelay
        onTriggered: {
            if (island.mode !== "idle" || !island.goingOn.includes(island.pointedAt) || !island.pointedItem)
                return
            const from = island.pointedItem.mapToItem(island, 0, 0).x - (island.width / 2 - island.shift)
            island.peekReach = Math.ceil(Math.max(Math.abs(from), Math.abs(from + island.pointedItem.width))) + 12
            island.peeking = island.pointedAt
        }
    }
    // The jobs override's wider view, their list: as a pill's peek, reaching as far as the override.
    function openJobsList() {
        if (!goingOn.includes("jobs"))
            return
        const from = glanceRow.mapToItem(island, 0, 0).x - (width / 2 - shift)
        peekReach = Math.ceil(Math.max(Math.abs(from), Math.abs(from + glanceRow.width))) + 12
        peeking = "jobs"
    }
    // Settings' preview of the glances: every one that's on, on the idle island, whatever is going on.
    property bool previewGlances: false
    readonly property var activities: previewGlances ? []
                                    : !activityPills ? goingOn
                                    : hovered && goingOn.includes(peeking) ? [peeking] : []
    property int current: 0
    readonly property string activity: activities.length > 0 ? activities[current % activities.length] : ""
    property int cycleInterval: 6000
    property int swipeHold: 15000
    property int idleWidth: 180
    property int compactWidth: 260
    property int barHeight: 32
    // The line height on the closed pill, in px; 0 for the system font's.
    property int wantedLine: 0
    FontMetrics {
        id: systemMetrics
        font: Qt.application.font
    }
    FontInfo {
        id: systemInfo
        font: Qt.application.font
    }
    readonly property real lineHeight: L.closedLine(wantedLine, systemMetrics.height, barHeight)
    // The system's text size exactly, unless another line height is set. Fonts sized in pixels have no point size.
    readonly property real textScale: lineHeight / systemMetrics.height
    readonly property real textPoints: (Qt.application.font.pointSize > 0 ? Qt.application.font.pointSize : systemInfo.pointSize) * textScale
    // Everything beside the text is this high. fit() is for what's smaller but still centred, and
    // px() for widths, which were drawn for a 16 px line of 12 px text.
    readonly property int chipHeight: L.closedChip(lineHeight, barHeight)
    readonly property real closedScale: Math.max(chipHeight / 16, systemInfo.pixelSize * textScale / 12)
    function fit(size) { return L.closedFit(size * chipHeight / 16, barHeight) }
    function px(size) { return Math.round(size * closedScale) }
    TextMetrics {
        id: digitMetrics
        font.pointSize: island.textPoints
        font.weight: Font.DemiBold
        text: "0"
    }
    readonly property int digitHeight: Math.round(digitMetrics.tightBoundingRect.height)
    // From the top of the icons and buttons down to the text's baseline. A line has more room above
    // its digits than below, so centring the line would leave them low: this centres the digits
    // themselves, on whole pixels. An odd pixel goes below.
    readonly property int textBaseline: Math.floor((chipHeight + digitHeight) / 2)
    // Text on the closed pill. Its parent has to be centred in the pill. Placed from the top, as
    // Qt rounds the middle of an odd height up, which would put the text a pixel low.
    component PillText: Text {
        anchors.baseline: parent ? parent.top : undefined
        anchors.baselineOffset: (parent ? parent.height - island.chipHeight : 0) / 2 + island.textBaseline
        font.pointSize: island.textPoints
    }
    // A number of updates. Clicking it, or the icon before it, opens their list.
    component UpdateCount: Item {
        id: updateCount
        property string name
        property int count: 0
        // Yellow, glowing: the island's own new version is among them.
        property bool glow: false
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: updateCountText.implicitWidth
        height: island.chipHeight
        MultiEffect {
            objectName: updateCount.name + "Glow"
            visible: updateCount.glow && GraphicsInfo.api !== GraphicsInfo.Software
            source: updateCountText
            anchors.fill: updateCountText
            shadowEnabled: true
            shadowColor: L.SELF_UPDATE_COLOR
            shadowBlur: 0.8
            shadowScale: 1.1
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
        }
        PillText {
            id: updateCountText
            objectName: updateCount.name
            text: updateCount.count || (island.previewGlances ? "0" : "")
            color: updateCount.glow ? L.SELF_UPDATE_COLOR : palette.windowText
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        MouseArea {
            objectName: updateCount.name + "Area"
            anchors.fill: parent
            anchors.margins: -8
            anchors.leftMargin: -island.px(28)
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                island.requestedTab = "updates"
                island.open = true
            }
        }
    }
    property int cornerRadius: 12
    property int earSize: 8
    // Floating capsule instead of a notch joined to the top edge.
    property bool pill: false
    // Follows the notch/pill morph, so the gap from the screen edge opens with it.
    readonly property real pillAmount: notch.p
    property bool openOnHover: false
    // Whether scrolling on the idle pill changes the volume.
    property bool idleScroll: true
    // Hide while a window is behind the closed pill. Windows (rects) and edgeX, how far along the
    // screen edge the pointer is or -1, are in the parent's coordinates (DodgeWatcher). Waiting at
    // the edge above the hidden pill brings it out; it hides again once the pointer has left.
    property bool dodge: false
    // Over a full-screen app, the edge above it brings it out too (Settings → General → Hiding).
    property bool fullScreenEdge: false
    // While a window hides it, it shrinks to the ultra-compact layout (mini) instead of folding away.
    property bool miniWhenHidden: false
    // What it shows: "time", or an animation as for the idle island ("builtin:cat", or a file URL).
    property string miniShows: "time"
    readonly property bool miniAnimated: miniShows !== "" && miniShows !== "time"
    property var windowsBehind: []
    property real edgeX: -1
    // Where the pointer is near the top, in the parent's coordinates (DodgeWatcher), or (-1, -1).
    property point pointer: Qt.point(-1, -1)
    property int revealDelay: 300
    property bool revealed: false
    // Notifications take the closed pill's place while they're up. What else it shows, such as the
    // volume, goes below them, this far down.
    property bool displaced: false
    property real lowered: 0
    // Where the closed pill is when it isn't hidden.
    readonly property rect restingRect: {
        const w = !activityPills && activities.length > 0 ? sizes.compact.w : sizes.idle.w
        // From the parent's middle, where Main.qml centres it: its own x wavers while it changes size.
        const middle = parent ? parent.width / 2 : x + width / 2
        const shifted = w === sizes.idle.w && (activityPills || activities.length === 0) ? idleShiftNow : 0
        return Qt.rect(Math.round(middle + shifted - w / 2), y - lowered, w, barHeight)
    }
    // A full-screen app hides it in its own way, without the edge.
    readonly property bool dodging: dodge && !coveredByFullScreen && L.windowBehind(windowsBehind, restingRect)
    // What waiting at the edge brings it out from: "window" (one behind it), "fullScreen" (an app,
    // when that's on), "notifications" (their popups, which have its place) or "" when the edge
    // does nothing. Each time it changes, it starts hidden again.
    readonly property string hiddenBy: coveredByFullScreen ? (fullScreenEdge ? "fullScreen" : "") : dodging ? "window" : displaced ? "notifications" : ""
    onHiddenByChanged: revealed = false
    readonly property bool pointerAtEdge: edgeX >= restingRect.x && edgeX <= restingRect.x + restingRect.width
    // Main.qml draws the glow: it's outside the hidden pill. From the ultra-compact layout, the
    // island grows out when the wait is over.
    readonly property bool edgeGlow: hiddenBy !== "" && (away || offTop) && pointerAtEdge
    // A window is behind it, and it's keeping out of the way.
    readonly property bool hiddenByWindow: dodging && !revealed && !lingering && !showingSwitch && !jobFlash
    // The ultra-compact layout: just the time, and the mic and camera dots while they're in use, as
    // small as that allows, in place of folding away behind a window. It takes no clicks (inputRect),
    // so they go to the window behind it. Never over a full-screen app. Like the idle island, it goes
    // up off the screen while notifications' popups have its place (offTop).
    readonly property bool mini: miniWhenHidden && hiddenByWindow && closedMode && !previewGlances
    // Folded away, or in the ultra-compact layout.
    readonly property bool away: tucked || mini
    // As the ultra-compact layout, it goes up off the screen while the pointer is over it, so what's
    // behind it can be seen and clicked. Not at the edge, which brings the island out instead, nor while the pointer
    // only passes over it on the way there.
    // Within miniApproach of it counts.
    property real miniApproach: 20
    readonly property bool miniPointedAt: mini && !pointerAtEdge && L.pointIn(pointer, Qt.rect(x, y, width, height), miniApproach)
    // Once it has gone up, it stays away while the pointer is anywhere in a wider zone around it:
    // miniRetreat further out in every direction, and never less than what sent it up, or it
    // would come straight back and go again. It comes back when the pointer leaves the
    // zone, or touches the screen edge, which brings the island out after the wait too. KWin's
    // script (dodge.js, POINTER_BAND) follows the pointer deep enough for it.
    property real miniRetreat: 60
    readonly property real miniZoneMargin: Math.max(miniRetreat, miniApproach)
    readonly property rect miniZone: Qt.rect(x - miniZoneMargin, y - miniZoneMargin, width + 2 * miniZoneMargin, height + 2 * miniZoneMargin)
    readonly property bool miniInZone: mini && !pointerAtEdge && L.pointIn(pointer, miniZone, 0)
    property bool miniFaded: false
    onMiniInZoneChanged: if (!miniInZone) miniFaded = false
    Timer {
        interval: 150
        running: island.miniPointedAt && !island.miniFaded
        onTriggered: island.miniFaded = true
    }
    // Going from it to the idle island, its time moves to the idle time's place as the island grows,
    // instead of fading out and in again there. timeMove goes from 0 to 1 on the way; timeFrom is
    // where it started, in the island's parent.
    property Item idleTime: null
    // Which of the idle island's sections the time is in, or "".
    readonly property string timeSection: ["left", "center", "right"].find(k => shownGlances[k].includes("time")) || ""
    property real timeMove: 1
    readonly property bool timeMoving: timeMove < 1
    onTimeMovingChanged: if (!timeMoving) changeOverCheck()
    // Into the ultra-compact layout, or out of it.
    property bool timeShrinking: false
    property point timeFrom: Qt.point(0, 0)
    // Where the time is in its row, which goes along with it.
    property point timeInRow: Qt.point(0, 0)
    // The sides keep to their side of the time while it moves, and while the small layout shows
    // (the idle island fades out after the time has arrived).
    readonly property bool timeLocked: timeMoving || shownMini
    // Where the moving time is, in the island, and where the sides stop beside what goes along with
    // it. They fade out on the way there (TimeSide), so half of something never reads as part of the time.
    readonly property real flyerX: flyerParentX - x
    readonly property real timeEdgeLeft: timeSection === "center" ? centerClip.x + glanceRow.x : flyerX
    readonly property real timeEdgeRight: timeSection === "center" ? centerClip.x + glanceRow.x + glanceRow.width : flyerX + timeFlyer.width
    // ── Changing over to or from an override ──
    // Every override comes and goes the same way, from or to the glances, the micro island or
    // another override: what's there goes up out of view while the island changes straight to its
    // new size; once it has gone and the island is 80% of the way there, the new content comes
    // down from the top. What goes up is a picture of it (changeGhost), taken just before: the
    // island itself already shows the new content, held out of view above until then. The glances
    // to the micro island and back move the time instead (onMiniChanged), as does a desktop switch
    // with the pager among the glances, which is no override.
    property var shownGlance: ({ kind: "none" })
    property bool shownMini: false
    // An override, or a flash of the Activity or desktop: anything but the glances themselves.
    function overriding(g) {
        return glancesShown && !!g && g.kind !== "clock" && g.kind !== "none"
    }
    function glanceKey(g) {
        return overriding(g) ? g.kind + (g.kind === "todo" ? ":" + g.id : "") : "glances"
    }
    readonly property bool overridingNow: overriding(shownGlance)
    // How long what goes takes to go up; and the micro island's time to shrink and fade away.
    property int changeOutTime: 220
    property int timeShrinkTime: 120
    // "settle" while it waits to know what should show, everything as it is; "capture" while the
    // picture of what's there is taken, "out" while it goes up and the island changes size, "in"
    // while the new content comes down; "intoMini" from an override into the micro island.
    property string changePhase: ""
    // "idle" or "mini": the layout that goes, and the one that comes.
    property string leaving: ""
    property string arriving: ""
    // The picture's way up, and the new content's way down, 0 to 1.
    property real contentOut: 0
    property real contentIn: 1
    // Where the island was when the picture was taken, in its parent: the picture stays there on
    // the screen as the island changes size around it.
    property real ghostFromX: 0
    // How far one of the two layouts is moved. What goes is out of view above, its picture going
    // up in its place; what comes waits there, then comes down. Nothing on the island ever shows
    // itself moving up.
    function riseOf(layer) {
        if (changePhase === "" || changePhase === "capture" || changePhase === "settle")
            return 0
        // Into the micro island: its time comes down from the top; the override is its picture's.
        if (changePhase === "intoMini")
            return layer === "mini" ? -barHeight * (1 - contentIn) : -barHeight
        // Out of it: the override in place, drawn as its two sides (outOfMiniLeft and Right).
        if (changePhase === "outOfMini")
            return layer === "mini" ? -barHeight : 0
        if (layer === arriving)
            return changePhase === "in" ? -barHeight * (1 - contentIn) : -barHeight
        return layer === leaving ? -barHeight : 0
    }
    function showNow() {
        shownGlance = wantedGlance
        shownMini = mini
    }
    onWantedGlanceChanged: changeOverCheck()
    Component.onCompleted: showNow()
    // What it takes to show what's wanted: "none" (it's what shows), "now" (with no change-over:
    // nothing is involved, or nothing shows), or "changeOver".
    function changeNeeded() {
        if (mini === shownMini && glanceKey(wantedGlance) === glanceKey(shownGlance))
            return "none"
        const involved = overriding(wantedGlance) || overriding(shownGlance)
        if (!involved || mode !== "idle" || tucked || offTop || height < 0.5 || (mini && shownMini))
            return "now"
        return "changeOver"
    }
    function changeOverCheck() {
        // On the way, what's latest is taken up as it goes out, and checked again at the end;
        // while the time moves to or from the micro island, once it's there.
        if (changePhase !== "" || timeMoving)
            return
        const needed = changeNeeded()
        if (needed === "none")
            shownGlance = wantedGlance
        else if (needed === "now")
            showNow()
        else {
            // A moment's wait first, everything as it is (debounce): what should show may still be
            // changing, as with a desktop switch that brings the island out and the Activity's
            // flash just after. Then what's wanted by then.
            settleFirst()
        }
    }
    // Waiting, the pointer counts as on the island where it is now, until it has settled again.
    function settleFirst() {
        holdHover()
        changePhase = "settle"
        settlePause.restart()
    }
    // Done: on to what's wanted by now, straight into the next wait if that's another change-over,
    // so it's never settled in between.
    function finishChangeOver() {
        leaving = ""
        arriving = ""
        const needed = changeNeeded()
        if (needed === "changeOver" && !timeMoving) {
            settleFirst()
            return
        }
        changePhase = ""
        if (needed === "none")
            shownGlance = wantedGlance
        else if (needed === "now" && !timeMoving)
            showNow()
    }
    property int settleTime: 100
    Timer {
        id: settlePause
        interval: island.settleTime
        onTriggered: {
            if (island.changePhase !== "settle")
                return
            island.changePhase = ""
            const needed = island.changeNeeded()
            if (needed === "none")
                island.shownGlance = island.wantedGlance
            else if (needed === "now")
                island.showNow()
            else
                island.beginChangeOver()
        }
    }
    // ── New notifications, moving rather than going and coming ──
    // Changing over between two things that both show it, the new notifications' chip doesn't go
    // up with what's there and come down with what comes: a copy of it moves from where it was to
    // where it is now, as the time does to and from the micro island.
    property Item historyChipItem: null
    property bool chipHidden: false
    property bool chipFlying: false
    property point chipFrom: Qt.point(0, 0)
    property real chipTargetX: 0
    property real chipFlight: 0
    // Which part of the island it keeps to where it's going (0 its left edge, 0.5 its middle, 1 its
    // right edge), and how far from that.
    property real chipAnchor: 1
    property real chipOffset: 0
    // Whether it shows with g, in the micro island or not.
    function chipShowsFor(g, inMini) {
        return glancesShown && !inMini && newNotifications > 0 && glances.notifications !== false
               && !!g && g.kind !== "activity" && g.kind !== "desktopSwitch"
    }
    function startChipFlight() {
        if (!historyChipItem || !historyChipItem.visible || !chipShowsFor(shownGlance, shownMini) || !chipShowsFor(wantedGlance, mini))
            return
        chipFrom = historyChipItem.mapToItem(parent, 0, 0)
        chipTargetX = chipFrom.x
        chipFlight = 0
        chipHidden = true
        chipFlying = true
    }
    NumberAnimation {
        id: chipMover
        target: island
        property: "chipFlight"
        from: 0
        to: 1
        duration: 350
        easing.type: Easing.OutCubic
        onFinished: {
            island.chipFlying = false
            island.chipHidden = false
        }
    }
    // Where it's going, followed as the island changes size around it.
    FrameAnimation {
        running: island.chipFlying && island.changePhase !== "settle" && island.changePhase !== "capture"
        onTriggered: island.chipTargetX = island.x + island.width * island.chipAnchor + island.chipOffset
    }

    function beginChangeOver() {
        leaving = shownMini ? "mini" : "idle"
        arriving = mini ? "mini" : "idle"
        // Before the picture: the chip isn't in it if it moves on its own.
        startChipFlight()
        const layer = leaving === "mini" ? miniSlide : idleSlide
        ghostFrom = layer
        changeGhost.width = layer.width
        changeGhost.height = layer.height
        ghostFromX = x
        changePhase = "capture"
        const taking = ++ghostTake
        const grabbed = layer.grabToImage(result => {
            if (taking !== island.ghostTake)
                return
            // Kept, or the picture's address stops working.
            island.ghostGrab = result
            changeGhost.source = result.url
            island.changeOut()
        })
        // Without a picture, it goes on a moment later all the same.
        if (!grabbed)
            changeOut()
        else
            captureWait.restart()
    }
    // The layout the picture is of, and the picture itself.
    property Item ghostFrom: null
    property var ghostGrab: null
    property int ghostTake: 0
    Timer {
        id: captureWait
        interval: 100
        onTriggered: island.changeOut()
    }
    function changeOut() {
        if (changePhase !== "capture")
            return
        captureWait.stop()
        holdHover()
        contentOut = 0
        contentIn = 0
        arriving = mini ? "mini" : "idle"
        openFrom = Qt.size(width, height)
        // An override going into the micro island goes as the idle island's sides do: its time
        // comes down from the top in the middle, and what was on either side of it closes in with
        // the island's edges and goes behind it (intoMini).
        const intoMini = leaving === "idle" && mini && overriding(shownGlance)
        // And out of it to an override, as the idle island's sides come out: the override comes out
        // from behind the time with the island's edges, and the time, which no override shows,
        // shrinks and fades away where it is (outOfMini).
        const outOfMini = leaving === "mini" && !mini && overriding(wantedGlance)
        if (outOfMini) {
            ghostTimeLeft = miniRow.x
            ghostTimeRight = miniRow.x + miniRow.width
        }
        // From here on, the new content, and with it the new size: laid out now, so it heads
        // straight there, not first to where the old rows would put it.
        showNow()
        relayoutRows()
        if (chipFlying) {
            // Where it's going, from the edge (or the middle) of the island its section keeps to:
            // that's followed as the island changes size, not the rows, which can still shift.
            chipAnchor = notificationsAt === "left" ? 0 : notificationsAt === "right" ? 1 : 0.5
            chipOffset = historyChipItem ? historyChipItem.mapToItem(island, 0, 0).x - width * chipAnchor : chipFrom.x - x
            chipTargetX = x + width * chipAnchor + chipOffset
            chipMover.restart()
        }
        if (intoMini) {
            changePhase = "intoMini"
            timeComingDown.restart()
            return
        }
        if (outOfMini) {
            holeClosing = 0
            changePhase = "outOfMini"
            goingUp.restart()
            return
        }
        changePhase = "out"
        goingUp.restart()
    }
    // Out of the micro island: where its time was, in the island now (it stays where it was on the
    // screen), which the override's two sides show either side of; once the time has gone up, the
    // gap closes from both sides.
    property real ghostTimeLeft: 0
    property real ghostTimeRight: 0
    property real holeClosing: 0
    readonly property real holeMiddle: (ghostFromX - x) + (ghostTimeLeft + ghostTimeRight) / 2
    readonly property real holeLeft: holeMiddle - ((ghostTimeRight - ghostTimeLeft) / 2) * (1 - holeClosing)
    readonly property real holeRight: holeMiddle + ((ghostTimeRight - ghostTimeLeft) / 2) * (1 - holeClosing)
    NumberAnimation {
        id: holeCloser
        target: island
        property: "holeClosing"
        from: 0
        to: 1
        duration: 160
        easing.type: Easing.OutCubic
        onFinished: island.outOfMiniDone()
    }
    function outOfMiniDone() {
        if (changePhase === "outOfMini" && holeClosing >= 1 && sizeSettled)
            finishChangeOver()
    }
    NumberAnimation {
        id: timeComingDown
        target: island
        property: "contentIn"
        from: 0
        to: 1
        duration: 260
        easing.type: Easing.OutCubic
        onFinished: island.intoMiniDone()
    }
    // Done once the time is down and the island is the micro island's size.
    function intoMiniDone() {
        if (changePhase === "intoMini" && !timeComingDown.running && sizeSettled)
            finishChangeOver()
    }
    // Where the micro island's content is in the island, which what was on either side closes in on.
    readonly property real miniLeftEdge: miniRow.x
    readonly property real miniRightEdge: miniRow.x + miniRow.width
    NumberAnimation {
        id: goingUp
        target: island
        property: "contentOut"
        from: 0
        to: 1
        // Out of the micro island, the time shrinks and fades quickly, most of it at once.
        duration: island.changePhase === "outOfMini" ? island.timeShrinkTime : island.changeOutTime
        easing.type: island.changePhase === "outOfMini" ? Easing.OutCubic : Easing.InCubic
        onFinished: {
            if (island.changePhase === "outOfMini")
                holeCloser.restart()
            else
                island.comeDownWhenReady()
        }
    }
    // Its size settled: no longer changing, past the spring's overshoot too.
    readonly property bool sizeSettled: !widthAnimation.running && !heightAnimation.running
                                        && Math.abs(width - size.w) < 0.5 && Math.abs(height - size.h) < 0.5
    // The size it changes from, and how far it has come to its new size: 0 to 1, past 1 in the
    // spring's overshoot.
    property size openFrom: Qt.size(0, 0)
    readonly property real openProgress: {
        const dw = size.w - openFrom.width, dh = size.h - openFrom.height
        const pw = Math.abs(dw) < 0.5 ? 1 : (width - openFrom.width) / dw
        const ph = Math.abs(dh) < 0.5 ? 1 : (height - openFrom.height) / dh
        return Math.min(pw, ph)
    }
    // A moment later, not while the size is being worked out: coming down changes the phase.
    onSizeSettledChanged: {
        if (changePhase === "out")
            Qt.callLater(comeDownWhenReady)
        else if (changePhase === "intoMini")
            Qt.callLater(intoMiniDone)
        else if (changePhase === "outOfMini")
            Qt.callLater(outOfMiniDone)
    }
    onOpenProgressChanged: if (changePhase === "out") Qt.callLater(comeDownWhenReady)
    function comeDownWhenReady() {
        if (changePhase === "out" && contentOut >= 1 && (openProgress >= 0.8 || sizeSettled) && !dropIn.running)
            dropIn.start()
    }
    function relayoutRows() {
        for (const row of [leftSection, centerSection, rightSection, todoRow, leftRow, glanceRow, rightRow])
            row.forceLayout()
    }
    SequentialAnimation {
        id: dropIn
        ScriptAction { script: island.changePhase = "in" }
        NumberAnimation { target: island; property: "contentIn"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
        ScriptAction { script: island.finishChangeOver() }
    }

    onMiniChanged: {
        if (mini)
            bringOverrideBack()
        // With an override showing, or about to, the micro island's switch is a change-over (above),
        // not the time moving: into it from one that shows, out of it to one that will.
        if (changePhase !== "" || (mini ? overriding(shownGlance) : overriding(wantedGlance))) {
            changeOverCheck()
            return
        }
        // Turning back on the way, it goes back from where it is.
        const from = timeMoving ? Qt.point(flyerParentX, flyerParentY) : null
        timeMover.stop()
        timeMove = 1
        // Where the time is, measured before the layout changes: once it's the micro island's, the
        // idle time's row keeps to the moving time, wherever that last was.
        if (mode !== "idle" || timeSection === "" || !idleTime || !parent || (mini && !from && height < barHeight / 2)) {
            // Not from the idle island as it was showing, such as from folded away: no moving time.
            shownMini = mini
            return
        }
        timeFrom = from ? from : mini ? idleTime.mapToItem(parent, 0, 0) : miniTime.mapToItem(parent, 0, 0)
        timeInRow = idleTime.mapToItem(timeSection === "left" ? leftRow : timeSection === "right" ? rightRow : glanceRow, 0, 0)
        flyerParentX = timeFrom.x
        flyerParentY = timeFrom.y
        timeShrinking = mini
        shownMini = mini
        timeMover.restart()
    }
    NumberAnimation {
        id: timeMover
        target: island
        property: "timeMove"
        from: 0
        to: 1
        duration: 350
        easing.type: Easing.OutCubic
    }
    // In one straight, eased line from where it was to where it lands, whatever the island does on
    // the way: its width springs past the idle size and back, and its content slides in.
    onTimeMoveChanged: {
        // timeMove itself: timeMoving may not have caught up yet.
        if (timeMove >= 1 || !idleTime)
            return
        const to = timeShrinking ? miniTimeLanding() : idleTimeLanding()
        flyerParentX = timeFrom.x + (to.x - timeFrom.x) * timeMove
        flyerParentY = timeFrom.y + (to.y - timeFrom.y) * timeMove
    }
    // Where the idle time will be once the island has grown, in its parent: where it sits in its
    // row, and where that row goes at the idle island's size, as the rows below place themselves.
    function idleTimeLanding() {
        const w = sizes.idle.w
        // From the parent's middle, where Main.qml centres it: its own x wavers as it grows.
        const left = Math.round((parent ? centreOf(parent.width) : x + width / 2 - shift) + idleShift - centreOf(w))
        const section = timeSection || "center"
        const row = section === "left" ? leftRow : section === "right" ? rightRow : glanceRow
        const rowX = section === "left" ? 12
                   : section === "right" ? w - 12 - chipsWidth - rightRow.implicitWidth
                   : (centring !== "island" ? w / 2 - idleShift - middleWidth / 2 : L.middleX(w, middleWidth, idleEnds.left, idleEnds.right))
                     + (middleWidth - glanceRow.implicitWidth) / 2
        const inRow = idleTime.mapToItem(row, 0, 0)
        return Qt.point(left + rowX + inRow.x, y + (barHeight - chipHeight) / 2 + inRow.y)
    }
    // The same for the ultra-compact layout's time, once the island has shrunk.
    function miniTimeLanding() {
        const w = sizes.mini.w
        const left = Math.round((parent ? centreOf(parent.width) : x + width / 2 - shift) - centreOf(w))
        const inRow = miniTime.mapToItem(miniRow, 0, 0)
        return Qt.point(left + Math.round(centreOf(w) - centreOf(miniRow.implicitWidth)) + inRow.x, y + miniPad.top + inRow.y)
    }
    // Where anchors take the middle of something w wide to be; what they centre on it then goes on a
    // whole pixel (alignWhenCentered).
    function centreOf(w) {
        return Math.trunc(w) % 2 ? (w + 1) / 2 : w / 2
    }
    // Its time, kept current while it shows.
    property string miniClock: L.clockText(new Date())
    Timer {
        interval: 2000
        repeat: true
        running: island.mini
        triggeredOnStart: true
        onTriggered: island.miniClock = L.clockText(new Date())
    }
    // Switching to a desktop or Activity with a window behind the pill hides it a moment later than
    // usual. Only a pill that's showing stays: a switch doesn't bring a hidden one out.
    property int switchLinger: 300
    property bool lingering: false
    function desktopSwitched() {
        switchTimer.restart()
        lingering = !away
        if (lingerTimer.running)
            lingerTimer.restart()
    }
    onDodgingChanged: {
        if (dodging)
            return
        revealed = false
        // One switch can pass through a desktop with nothing behind the pill.
        lingering = switchTimer.running && !coveredByFullScreen
    }
    // Long enough for the new desktop's windows to be reported.
    Timer {
        id: switchTimer
        interval: 500
        onTriggered: if (!island.dodging) island.lingering = false
    }
    Timer {
        id: lingerTimer
        interval: island.switchLinger
        running: island.lingering && island.dodging
        onTriggered: island.lingering = false
    }
    Timer {
        interval: island.revealDelay
        running: island.edgeGlow
        onTriggered: island.revealed = true
    }
    Timer {
        interval: 600
        running: island.revealed && !island.hovered && !island.pointerAtEdge && island.closedMode && island.settled
        onTriggered: island.revealed = false
    }
    // Close the panel when it loses the keyboard focus (Main.qml watches for that) instead of when
    // the pointer leaves. It takes the focus as it opens, or there would be none to lose.
    property bool closeOnFocusLost: false
    readonly property bool takesKeyboard: openedByKeyboard || closeOnFocusLost
    property var quickHidden: []
    property var quickOrder: L.QUICK_BUTTONS.map(b => b.key)
    // Running jobs as JobsModel.summary gives them: { shown, count, percent }.
    property var jobs: ({ shown: [], count: 0, percent: 0 })
    // At most 4 rows when pointed at; past that, 3 rows and a "+N more" row.
    readonly property int jobRows: Math.min(jobs.count, 4)
    property bool panelTime: true
    property bool panelDate: true
    property var now: () => new Date()
    property int battery: -1
    property bool charging: false
    // For the battery ring's tooltip.
    property string batteryState: ""
    property int batteryMinutes: -1
    property var batteries: []
    // "glances", "animation" or "nothing".
    property string idleMode: "glances"
    property var glances: ({ events: true, battery: true, time: true, weather: true, updates: false, todo: true, deviceLow: true })
    // KDE's current Activity (ActivityWatcher.activity); `activity` above is what the pill itself is showing.
    property var kdeActivity: ({})
    // Every Activity's name (ActivityWatcher.names). Just after a switch, the island keeps room for
    // the longest, so it's the same size whichever Activity it shows.
    property var activityNames: []
    // After a switch to another Activity, for this long, the activityChange glance shows it.
    property int activityFlashTime: 1000
    property bool activityFlash: false
    property string lastActivityId: ""
    onKdeActivityChanged: {
        const id = kdeActivity && kdeActivity.id ? kdeActivity.id : ""
        // Not when the watcher first finds it, or finds it again after being off.
        if (id && lastActivityId && id !== lastActivityId) {
            activityFlash = true
            activityFlashTimer.restart()
        }
        lastActivityId = id
    }
    Timer {
        id: activityFlashTimer
        interval: island.activityFlashTime
        onTriggered: island.activityFlash = false
    }
    // The same moment after a switch to another virtual desktop, when that's on (glances.desktopChange):
    // the idle island itself, out from behind a window too, when the pager is one of its glances,
    // or else the desktops alone in its middle (L.idleGlance).
    // A new download, copy or print job, as an override: hidden behind a window, the island comes
    // out with it for a moment (jobFlashTime, longer with the pointer on it), then goes back.
    property int jobFlashTime: 4000
    property bool jobFlash: false
    property var jobsSeen: []
    readonly property var jobIds: (jobs && jobs.shown ? jobs.shown : []).map(j => String(j.id))
    onJobIdsChanged: {
        const fresh = jobIds.some(id => !jobsSeen.includes(id))
        jobsSeen = jobIds
        if (fresh && glancesShown && glances.jobsOverride === true && dodging && !revealed) {
            jobFlash = true
            jobFlashTimer.restart()
        }
    }
    Timer {
        id: jobFlashTimer
        interval: island.jobFlashTime
        onTriggered: {
            // Not from under the pointer: a moment after it leaves.
            if (island.hovered) {
                interval = 600
                restart()
                return
            }
            interval = Qt.binding(() => island.jobFlashTime)
            island.jobFlash = false
        }
    }
    property bool desktopFlash: false
    readonly property string currentDesktop: (pagerDesktops.find(d => d.current) || {}).id || ""
    property string lastDesktopId: ""
    readonly property bool showingSwitch: desktopFlash && glancesShown && glances.desktops === true && pagerDesktops.length > 1
    onCurrentDesktopChanged: {
        // Not when the watcher first finds them.
        if (currentDesktop && lastDesktopId && currentDesktop !== lastDesktopId && glances.desktopChange === true) {
            desktopFlash = true
            desktopFlashTimer.restart()
        }
        lastDesktopId = currentDesktop
    }
    Timer {
        id: desktopFlashTimer
        interval: island.activityFlashTime
        onTriggered: island.desktopFlash = false
    }
    signal activitySwitcherRequested()
    // KWin's virtual desktops (DesktopWatcher.desktops), and a click on one in the pager.
    property var desktops: []
    signal desktopPicked(string id)
    readonly property var pagerDesktops: L.pagerDesktops(desktops)
    // What the pager shows: in a preview, a few with fewer than two.
    readonly property var shownDesktops: previewGlances && pagerDesktops.length < 2
        ? [1, 2, 3].map(n => ({ id: "", number: n, current: n === 1 })) : pagerDesktops
    // The outputs with something playing (SoundSource.busyOutputs), at most four on the pill.
    property var busyOutputs: []
    readonly property var volumeOutputs: busyOutputs.slice(0, 4)
    TextMetrics {
        id: activityMetrics
        font.pointSize: island.textPoints
        font.weight: Font.DemiBold
        text: island.kdeActivity.name || ""
    }
    // A long Activity name is cut short instead of stretching the pill.
    readonly property int activityNameWidth: Math.min(Math.ceil(activityMetrics.advanceWidth) + 2, px(110))
    // The same for the moment after a switch, as wide as the longest name of them all needs.
    FontMetrics {
        id: activityFont
        font.pointSize: island.textPoints
        font.weight: Font.DemiBold
    }
    readonly property int activityFlashNameWidth: Math.min(Math.max(Math.ceil(activityMetrics.advanceWidth),
                                                                    ...activityNames.map(n => Math.ceil(activityFont.advanceWidth(n)))) + 2, px(110))
    // Official packages waiting for an update; -1 while unknown. updatePackages lists them.
    property int updates: -1
    property var updatePackages: []
    // The same for AUR packages, and whether there's a helper (paru or yay) to update them with.
    property int aurUpdates: -1
    property var aurPackages: []
    property bool aurHelper: false
    // Connected Bluetooth devices (BluetoothWatcher.devices).
    property var btDevices: []
    // BluetoothWatcher, for the panel's Bluetooth button; null without it.
    property var bluetooth: null
    signal upgradeRequested()
    signal aurUpgradeRequested()
    // IslandUpdater: a new version of the island counts in the AUR's glance, which glows yellow
    // then, and has its section on the Updates page.
    property var updater: null
    readonly property bool selfUpdate: updater !== null && updater.state === "available"
    signal islandUpgradeRequested()
    // A file URL, or "builtin:<name>" for one of IdleArt's animations.
    property string idleAnimation: "builtin:aurora"
    property bool animateOnHoverOnly: true
    // Nobody is using the computer, so nobody is watching the animation.
    property bool userIdle: false
    property int glanceTick: 0
    readonly property var glanceInput: {
        // Read only so refreshGlance() re-evaluates this binding.
        glanceTick
        const next = calendar && calendar.upNext ? calendar.upNext(1) : []
        return {
            now: now(), show: glances, preview: previewGlances, event: next.length ? next[0] : null,
            battery: battery, charging: charging, batteryState: batteryState, batteryMinutes: batteryMinutes,
            activityChanged: activityFlash, desktopChanged: desktopFlash,
            temperature: weather ? weather.temperature : NaN, updates: updates, aurUpdates: aurUpdates, selfUpdate: selfUpdate, devices: btDevices,
            todo: todos && todos.nextOpen && todos.nextOpen.id ? todos.nextOpen : null,
            activity: kdeActivity, desktops: pagerDesktops, volumes: volumeOutputs, jobs: jobs
        }
    }
    readonly property var glance: L.idleGlance(glanceInput)
    // The glances under an override, for while it's scrolled away (overrideAway).
    readonly property var glanceUnder: L.idleGlance(Object.assign({}, glanceInput, { under: true }))
    // Scrolling up on an override puts it away, and down brings it back, when that's on (Settings →
    // Idle island → Scrolling). A different override, or none, starts over.
    property bool hideOverrideScroll: false
    property bool overrideAway: false
    readonly property string glanceNowKey: glanceKey(glance)
    onGlanceNowKeyChanged: overrideAway = false
    // Only for as long as the island shows: hidden (the micro island, folded away or gone up for
    // notifications), it's back to whichever override applies. A moment later, not while hiding
    // is still being worked out: whether it hides depends on its width, which this changes. Going
    // to the micro island from the glances, the time moves there as usual; the override is taken
    // up once it has.
    function bringOverrideBack() {
        Qt.callLater(() => {
            if (island.away || island.offTop)
                island.overrideAway = false
        })
    }
    onTuckedChanged: if (tucked) bringOverrideBack()
    onOffTopChanged: if (offTop) bringOverrideBack()
    // What the idle island should show: the glance, or with the override put away, what's under it.
    readonly property var wantedGlance: overrideAway && overriding(glance) ? glanceUnder : glance
    function scrollOverride(up) {
        if (up !== overrideAway)
            overrideAway = up
    }
    function refreshGlance() { glanceTick++ }
    signal settingsRequested()
    // Bring the app forward (its window showing the site, for a browser), starting it if it isn't open.
    signal notificationClicked(string desktopEntry, string origin)
    // First-run tour: a card per step of L.TOUR, until finished or skipped.
    property bool tourActive: false
    property int tourStep: 0
    signal tourFinished()
    function startTour() {
        open = false
        menuOpen = false
        tourStep = 0
        tourActive = true
    }
    function nextTourStep() {
        if (tourStep + 1 < L.TOUR.length) {
            tourStep++
        } else {
            tourActive = false
            tourFinished()
        }
    }
    function skipTour() {
        tourActive = false
        tourFinished()
    }

    // Right-click menu. Its timer rows start the timer here; the rest go out as menuAction(key).
    property bool menuOpen: false
    property bool dnd: false
    readonly property var menuRows: L.pillMenu({ dnd: dnd })
    signal menuAction(string key)
    // For `--trace`: a press on the pill, and the panel finished building.
    signal pressedForTrace()
    signal panelReady()
    function pickMenu(key, minutes) {
        menuOpen = false
        if (key === "timers") {
            if (timers)
                timers.start(minutes)
            else if (timer)
                timer.start(minutes)
            return
        }
        menuAction(key)
    }
    // One of a notification's own actions: a button on its alert, or "default" for a click on it.
    signal notificationAction(int serverId, string key, string desktopEntry, string origin)
    // Scrolling up or down over the closed pill: steps of 5% speaker volume, positive is louder.
    signal volumeStep(int steps)
    signal linkRequested(string url)

    // A short alert (volume, notification, device, charger, colour) that takes over the closed pill.
    property var alert: null
    function showAlert(a, ms) {
        sliverWidth = L.alertSize(a.kind, barHeight, cornerRadius, a).w * 0.4
        stopAlertTime()
        alertTotal = ms
        alertMs = ms
        alertLeft = 1
        alert = a
        if (!alertHeld)
            runAlertTime()
    }
    // The share of a notification's time that's left, 1 to 0: the line along its top.
    property real alertLeft: 0
    property int alertTotal: 1
    // What was left in ms when the time last started running, and when that was.
    property int alertMs: 0
    property double alertSince: 0
    // A notification waits while the pointer is on it, then goes on from there.
    readonly property bool alertHeld: hovered && alert !== null && alert.kind === "notification"
    function runAlertTime() {
        alertSince = Date.now()
        alertTimer.interval = alertMs
        alertTimer.restart()
        if (alert.kind !== "notification")
            return
        alertLine.from = alertMs / alertTotal
        alertLine.duration = alertMs
        alertLine.restart()
    }
    function stopAlertTime() {
        // Held to what it was if the clock gets set meanwhile.
        if (alertTimer.running)
            alertMs = Math.max(1, Math.min(alertMs, alertMs - (Date.now() - alertSince)))
        alertTimer.stop()
        alertLine.stop()
    }
    onAlertHeldChanged: {
        if (alertHeld) {
            stopAlertTime()
            alertLeft = alertMs / alertTotal
        } else if (alert !== null) {
            runAlertTime()
        }
    }
    onAlertChanged: if (alert === null) stopAlertTime()
    // Opened with Meta+N: the pointer is usually elsewhere, so hover-out only closes it once
    // the pointer has been on the panel (touched).
    property bool openedByKeyboard: false
    property bool touched: false
    // Opens straight to a tab from a shortcut (clipboard history), or closes when it's showing.
    function openTabFromKeyboard(tab) {
        if (open && panelLoader.item && panelLoader.item.tab === tab) {
            open = false
            return
        }
        openedByKeyboard = true
        requestedTab = tab
        if (open && panelLoader.item)
            panelLoader.item.tab = tab
        open = true
        if (panelLoader.item)
            panelLoader.item.focusTab()
    }
    function toggleFromKeyboard() {
        if (open) {
            open = false
            return
        }
        openedByKeyboard = true
        open = true
    }
    onHoveredChanged: {
        if (open && hovered)
            touched = true
        if (!hovered)
            peeking = ""
    }
    onOpenChanged: {
        if (!open) {
            openedByKeyboard = false
            touched = false
        }
        if (open) {
            peeking = ""
            alert = null
            menuOpen = false
        } else {
            requestedTab = ""
            if (flyer.visible)
                landCover()
        }
    }
    Timer {
        id: alertTimer
        onTriggered: island.alert = null
    }
    // Only draws the time: the timer closes the alert, on time even if drawing falls behind.
    NumberAnimation {
        id: alertLine
        target: island
        property: "alertLeft"
        to: 0
    }

    property var micApps: []
    property var cameraApps: []
    // File URLs dropped on the island, held until dragged out or removed.
    property var shelf: []
    property var links: []
    property var colors: []
    signal colorPickRequested()
    signal copyRequested(string text)
    property string requestedTab: ""
    function addToShelf(urls) {
        shelf = shelf.concat(urls.filter(u => !shelf.includes(u)))
        requestedTab = "shelf"
        open = true
        if (panelLoader.item)
            panelLoader.item.tab = "shelf"
    }
    readonly property bool showIndicators: micApps.length > 0 || cameraApps.length > 0 || shelf.length > 0
    readonly property real indicatorWidth: showIndicators ? indicators.implicitWidth + 10 : 0
    // Around the ultra-compact layout's time: as little as still looks like the island. As the
    // notch, the screen edge is its top, so the time goes right up to it.
    readonly property var miniPad: {
        // Snug: to the sides, a quarter of its height, which still keeps the time clear of its round ends.
        const y = Math.max(1, Math.round(chipHeight / 12))
        return { x: Math.round((chipHeight + 2 * y) / 4), top: pill ? y : 0, bottom: y }
    }
    readonly property bool cyclePaused: swipePause.running
    property int wheelAccum: 0
    property bool swipeUsed: false
    // With activityPills there's only ever the peek, never the closed pill of one, not even for a
    // moment as the pointer leaves.
    readonly property string mode: L.islandState(activities.length > 0, hovered || activityPills, open, alert !== null, menuOpen, tourActive)
    readonly property bool playing: player !== null && player.playbackStatus === L.Status.Playing

    // Between what's at the ends of the idle pill and what's in its middle.
    readonly property int endGap: px(14)
    // The glances' sections as Settings has them (L.glanceLayout), and where each one goes just now.
    property var glanceLayout: L.glanceLayout("")
    readonly property bool glancesShown: idleMode === "glances" || previewGlances
    readonly property var placedGlances: L.placedGlances(glanceLayout, glancesShown)
    // What's there whatever the glance: the pills while theirs is going on, and new notifications
    // with the glances.
    readonly property bool jobsOverride: glancesShown && glances.jobsOverride === true
    readonly property var liveGlances: (activityPills ? goingOn.filter(k => k !== "jobs" || !jobsOverride) : []).concat(glancesShown && newNotifications > 0 && glances.notifications !== false ? ["notifications"] : [])
    // What shows in each section, in order: those, and the rest on the clock glance.
    // Each one that's on, for a preview.
    readonly property var enabledGlances: L.GLANCES.map(g => g.key).filter(k => L.PILLS.includes(k) ? activityPills && pills[k] !== false
                                                                               : k === "notifications" ? glances.notifications !== false : !!glances[k])
    readonly property var shownGlances: previewGlances ? L.previewGlances(placedGlances, enabledGlances)
                                                       : L.shownGlances(placedGlances, todoShown ? glanceUnder : shownGlance, liveGlances, glancesShown)
    // The next task: over the glances, which keep their places and so the idle island's size and
    // centre, but don't show, all but new notifications (todoRow).
    readonly property bool todoShown: glancesShown && shownGlance.kind === "todo"
    // What the glances themselves show: under a task, what they would without it.
    readonly property var layoutGlance: todoShown ? glanceUnder : shownGlance
    // An override glance in the middle, which everything but the pills gives way to.
    readonly property bool showsOverride: glancesShown && !["clock", "none", "activity", "desktopSwitch", "todo"].includes(shownGlance.kind)
    // Laid out as an override, not as the glances: any but the next task.
    readonly property bool overrideLayout: overridingNow && !todoShown
    // New notifications, which stay beside the next task: their glance, and which section it's in.
    property Item notificationsSlot: null
    readonly property string notificationsAt: ["left", "center", "right"].find(k => shownGlances[k].includes("notifications")) || ""
    readonly property real todoStart: notificationsAt === "left" && notificationsSlot
                                      ? leftClip.x + leftRow.x + leftSection.x + notificationsSlot.x + notificationsSlot.width + px(7) : 12
    readonly property real todoEnd: notificationsAt === "right" && notificationsSlot
                                    ? rightClip.x + rightRow.x + rightSection.x + notificationsSlot.x - px(7) : width - 12 - chipsWidth
    // Just after switching Activity: the desktops at the left, if there's more than one, and the Activity at the right.
    readonly property bool showsActivityFlash: glancesShown && shownGlance.kind === "activity"
    // Just after switching virtual desktop, without the pager among the glances: the desktops alone, in the middle.
    readonly property bool showsDesktopSwitch: glancesShown && shownGlance.kind === "desktopSwitch"
    // An override glance's usual width, ends included.
    readonly property real idleBase: !showsOverride ? idleWidth
                    : shownGlance.kind === "event" ? Math.max(idleWidth, px(shownGlance.link ? 290 : 230))
                    : shownGlance.kind === "jobs" ? Math.max(idleWidth, px(250))
                    : shownGlance.kind === "deviceLow" ? Math.max(idleWidth, px(230))
                    : shownGlance.kind === "batteryLow" ? Math.max(idleWidth, px(150))
                    : shownGlance.kind === "batteryCharging" ? Math.max(idleWidth, px(230))
                    : shownGlance.kind === "batteryPlugged" ? Math.max(idleWidth, px(180))
                    // Each output's room, the gaps between them and the ends.
                    : shownGlance.kind === "volumes" ? Math.max(idleWidth, 24 + shownGlance.count * Math.ceil(L.VOLUME_WIDTH * closedScale)
                                                                           + (shownGlance.count - 1) * Math.ceil(L.VOLUME_GAP * closedScale))
                    : idleWidth
    // The least an override leaves the island.
    readonly property real idleFloor: idleWidth
    // What's in the middle: an override glance (with the center section's pills after it), the
    // center section, or the room an animation (or an empty island) usually has.
    readonly property real middleWidth: !glancesShown ? idleWidth - 24
                                      : showsOverride ? idleBase - 24 + (centerSection.implicitWidth > 0 ? px(7) + centerSection.implicitWidth : 0)
                                      : glanceRow.implicitWidth
    // How far the middle stays from each end. Not whether the rows are visible: that's also off
    // while the pill changes to something else, which would change its width on the way.
    readonly property var idleEnds: L.idleEnds(leftRow.implicitWidth, rightRow.implicitWidth, chipsWidth, endGap)
    // What stays in the middle of the screen while it's idle (L.CENTERING): the island, what's in
    // its middle, or both. Without the room for the others on the screen, it's the island.
    property string centered: "island"
    readonly property string centring: centered !== "island" && parent && 2 * (Math.max(idleSides.left, idleSides.right) + earSize) <= parent.width ? centered : "island"
    readonly property var idleSides: L.idleSides(idleWidth, middleWidth, idleEnds.left, idleEnds.right)
    readonly property real idleShift: centring === "middle" ? (idleSides.right - idleSides.left) / 2 : 0
    // The idle island's centre, from the last time its glances showed: overrides keep to it.
    property real idleCenterShift: 0
    Binding {
        target: island
        property: "idleCenterShift"
        value: island.idleShift
        when: !island.overrideLayout && island.glancesShown && island.changePhase === ""
        restoreMode: Binding.RestoreNone
    }
    readonly property real idleShiftNow: overrideLayout ? idleCenterShift : idleShift
    // How far right of the middle of the screen its own middle is (Main.qml puts it there). It
    // changes just as the width does, so that only the edges that should move do.
    property real shift: (mode === "idle" || (mode === "menu" && menuKeepsIdle)) && !shownMini ? idleShiftNow : 0
    Behavior on shift { NumberAnimation { id: shiftAnimation; duration: island.tucked ? 260 : 350; easing.type: island.tucked ? Easing.InCubic : Easing.OutBack; easing.overshoot: 1.2 } }
    // The middle of the screen, in the island's coordinates. Main.qml works it out from where the
    // island is, as that's rounded to whole pixels: what's kept there would shake as the width changes.
    property real screenMiddle: width / 2 - shift
    // Where the middle starts. In the middle of the screen, or of the island as far as the ends
    // leave room; an override glance or an animation is in the middle of the room between them.
    // An override in the middle is in the island's own middle; the Activity's flash keeps to its ends.
    readonly property bool overrideInMiddle: overrideLayout && !showsActivityFlash
    readonly property real idleMiddleX: overrideInMiddle ? (width - middleWidth) / 2
                                      : overrideLayout ? idleEnds.left + (width - idleEnds.left - idleEnds.right - middleWidth) / 2
                                      : centring !== "island" ? screenMiddle - middleWidth / 2
                                      : !glancesShown ? idleEnds.left + (width - idleEnds.left - idleEnds.right - middleWidth) / 2
                                      : L.middleX(width, middleWidth, idleEnds.left, idleEnds.right)
    // An override is as wide as it needs, the same both sides of the idle island's centre
    // (idleShiftNow); the glances keep what Keep centred asks.
    // An override in the middle leaves as much room at each end as the fuller end needs, so it's in
    // the island's middle and clear of what stays at either end, such as new notifications.
    readonly property real idleW: overrideInMiddle ? Math.max(idleFloor, Math.ceil(middleWidth + 2 * Math.max(idleEnds.left, idleEnds.right)))
                                : overrideLayout ? Math.max(idleFloor, L.idleRoom(middleWidth, idleEnds, endGap, leftRow.implicitWidth > 0 && rightRow.implicitWidth > 0))
                                : centring === "middle" ? idleSides.left + idleSides.right
                                : centring === "both" ? 2 * Math.max(idleSides.left, idleSides.right)
                                : Math.max(idleWidth, L.idleRoom(middleWidth, idleEnds, endGap, leftRow.implicitWidth > 0 && rightRow.implicitWidth > 0))
    // The right-click menu keeps the idle island's width, and where it is, unless that's narrower
    // than the menu needs.
    readonly property real menuLeastWidth: 290
    readonly property bool menuKeepsIdle: idleW >= menuLeastWidth
    readonly property var sizes: ({
        idle: { w: idleW, h: barHeight, r: cornerRadius },
        compact: { w: compactPillWidth + indicatorWidth, h: barHeight, r: cornerRadius },
        // As little room around the time as still looks like the island, with its corners.
        mini: { w: Math.ceil(miniRow.implicitWidth) + 2 * miniPad.x, h: chipHeight + miniPad.top + miniPad.bottom,
                r: Math.min(cornerRadius, (chipHeight + miniPad.top + miniPad.bottom) / 2) },
        // Music is wider for its previous / play-pause / next buttons.
        peek: { w: Math.max(2 * peekReach, activity === "jobs" ? (Object.keys(jobControls).length > 0 ? 420 : 360) : activity === "music" ? 390 : 330),
                h: activity === "jobs" ? 22 + jobRows * 42 : activity === "timer" && timerCount > 1 ? 22 + timerRows * 42 : 60, r: 20 },
        // 14 + 18: panelLoader's top and bottom margins.
        tour: { w: 420, h: 116, r: 26 },
        menu: { w: Math.max(menuLeastWidth, idleW), h: 16 + menuRows.length * 36, r: 22 },
        open: { w: 860, h: panelLoader.item && panelLoader.item.fitHeight > 0 ? panelLoader.item.fitHeight + 14 + 18 : 420, r: 30 }
    })
    // Behind a full-screen app the pill folds into a sliver at the top edge; an alert grows out of
    // it, and so does the island itself when waiting at the edge brings it out (fullScreenEdge).
    property bool coveredByFullScreen: false
    property real sliverWidth: 120
    readonly property bool closedMode: mode === "idle" || mode === "compact" || mode === "peek"
    // A preview brings it out.
    readonly property bool tucked: ((coveredByFullScreen && !(fullScreenEdge && revealed)) || (hiddenByWindow && !miniWhenHidden))
                                   && closedMode && !previewGlances
    // Notifications' popups have its place: it goes up off the screen as it is, and comes back down
    // when they've gone, or when waiting at the edge brings it out over them.
    readonly property bool offTop: displaced && closedMode && !revealed && !previewGlances
    // So does the micro island while the pointer is on it (miniFaded), out of the way of what's behind.
    property real lift: offTop || miniFaded ? 1 : 0
    Behavior on lift { NumberAnimation { id: liftAnimation; duration: 260; easing.type: Easing.InOutCubic } }
    // How far up it is, as drawn: past the screen's top edge when it's all the way up.
    readonly property real liftY: lift * (y + height + 8)
    transform: Translate { y: -island.liftY }
    // Brought out at the edge over the notifications' popups, in their place: Main.qml puts it in front of them.
    readonly property bool overNotifications: displaced && revealed && closedMode
    // A closing alert can be gone before the mode changes; the size is worked out again when it does.
    readonly property var size: mode === "alert" ? (alert !== null ? L.alertSize(alert.kind, barHeight, cornerRadius, alert) : sizes.idle)
                              : tucked ? { w: sliverWidth, h: 0, r: 6 }
                              : shownMini ? sizes.mini
                              : sizes[mode]
    // In front of the full-screen app while it has something to show, until it has folded away,
    // and while the edge glows to bring it out.
    readonly property bool wantsFront: coveredByFullScreen && (open || alert !== null || height > 0.5 || edgeGlow)
    // Where the island is drawn in its parent, and its outline there, for the blur behind it (InputRegion).
    readonly property rect shapeRect: Qt.rect(x, y - liftY, width, height)
    readonly property var outline: ({ rect: shapeRect, radius: notch.r, ear: notch.ear, topR: notch.topR })
    // Where it takes clicks; the window's input region must track position too, not just size.
    // None as the ultra-compact layout (a mask can't be empty, so a pixel at its corner, as folded away).
    readonly property rect inputRect: mini ? Qt.rect(x, y - liftY, 0, 0) : holdingHover ? united(shapeRect, hoverHeld) : shapeRect
    // While it changes over, the pointer still counts as on it where it was before it compacted,
    // until it has settled: it takes clicks there (inputRect), its hover reaches there (hover), and
    // it doesn't close under the pointer. Changing over again on the way keeps what it first was.
    property rect hoverHeld: Qt.rect(0, 0, 0, 0)
    property bool holdingHover: false
    readonly property bool settled: changePhase === "" && Math.abs(width - size.w) < 0.5 && Math.abs(height - size.h) < 0.5
    onSettledChanged: if (settled) holdingHover = false
    function holdHover() {
        if (!holdingHover)
            hoverHeld = shapeRect
        holdingHover = true
    }
    function united(a, b) {
        const left = Math.min(a.x, b.x), top = Math.min(a.y, b.y)
        return Qt.rect(left, top, Math.max(a.x + a.width, b.x + b.width) - left, Math.max(a.y + a.height, b.y + b.height) - top)
    }
    // What's open in the panel that can reach past its edge, such as the pages' menu, in the same
    // coordinates: Main.qml has clicks there go to it as well.
    readonly property var inputExtra: {
        const p = panelLoader.item
        const r = open && p && p.floatingRect ? p.floatingRect : Qt.rect(0, 0, 0, 0)
        if (r.width <= 0 || r.height <= 0 || !parent)
            return []
        // Follows the island as it moves or changes size.
        const at = p.mapToItem(parent, r.x, r.y + 0 * (x + y + width + height + liftY))
        return [Qt.rect(at.x, at.y, r.width, r.height)]
    }
    // Whether what's behind it is blurred (Main.qml), when that's on: not once it has faded.
    readonly property bool blurShows: height > 0.5 && !miniFaded

    width: size.w
    height: size.h
    // Tucked behind a full-screen app the pill is a zero-height sliver; its contents mustn't spill out.
    clip: tucked

    // Folding away uses no spring, so it never dips below the top edge. A pill growing or
    // shrinking for a lyric line settles quietly instead.
    Behavior on width {
        NumberAnimation {
            id: widthAnimation
            duration: island.showsLyricLine ? 240 : (island.tucked ? 260 : 350)
            easing.type: island.showsLyricLine ? Easing.OutCubic : (island.tucked ? Easing.InCubic : Easing.OutBack)
            easing.overshoot: 1.2
        }
    }
    Behavior on height {
        NumberAnimation {
            id: heightAnimation
            duration: island.tucked ? 260 : 350
            easing.type: island.tucked ? Easing.InCubic : Easing.OutBack
            easing.overshoot: 1.2
        }
    }

    // The position timer only runs while playing, so fetch once on open.
    // The mode before this one.
    property string modeWas: ""
    property string modeNow: ""
    // Opening the right-click menu from the idle island, and closing it again: the glances keep to
    // the island's bottom edge, so they go straight down as it grows to fit the menu while they fade
    // out, and come back up with it.
    readonly property bool menuShape: mode === "menu" || (mode === "idle" && modeWas === "menu" && height > barHeight + 0.5)
    onModeChanged: {
        modeWas = modeNow
        modeNow = mode
        if ((mode === "open" || mode === "peek") && player && player.updatePosition)
            player.updatePosition()
        // Whether the cover was on the pill just before the panel opened, for its flight in.
        if (mode !== "open" && mode !== "alert")
            musicWasShown = musicShown
    }

    function step(dir) {
        if (activities.length > 1)
            current = ((current + dir) % activities.length + activities.length) % activities.length
    }

    // For troubleshooting, when that's on (Settings → General → Troubleshooting): scrolls on the
    // island and the changes in what it does, with the time since it started, to its log
    // (journalctl --user -u dynamic-island), each line starting "island-debug".
    property bool debugLogging: false
    property real debugStart: Date.now()
    function debugLog(what) {
        if (!debugLogging)
            return
        console.log("island-debug t=" + (Date.now() - debugStart) + " " + what + " | phase=" + changePhase
                    + " away=" + overrideAway + " shown=" + shownGlance.kind + " glance=" + glance.kind + " mode=" + mode
                    + " revealed=" + revealed + " hovered=" + hovered + " hold=" + holdingHover + " settled=" + settled
                    + " mini=" + mini + " tucked=" + tucked + " hiddenBy=" + hiddenBy + " dodging=" + dodging + " edge=" + pointerAtEdge
                    + " w=" + Math.round(width) + " h=" + Math.round(height) + " x=" + Math.round(x)
                    + " input=" + Math.round(inputRect.x) + "," + Math.round(inputRect.y) + "," + Math.round(inputRect.width) + "x" + Math.round(inputRect.height))
    }
    // The island itself, and each named element of its idle and micro layouts (what's in an
    // override included) that's showing: where it is in the island, its size, and how much it
    // shows when that's not all of it. The moving time too, while it moves.
    function debugIsland() {
        return "island x=" + x.toFixed(1) + " y=" + (y - liftY).toFixed(1) + " w=" + width.toFixed(1) + " h=" + height.toFixed(1)
               + " shift=" + shift.toFixed(1) + " lift=" + lift.toFixed(2) + " target=" + Math.round(size.w) + "x" + Math.round(size.h)
               + " phase=" + changePhase + " out=" + contentOut.toFixed(2) + " in=" + contentIn.toFixed(2) + " open=" + openProgress.toFixed(2)
               + " shown=" + shownGlance.kind + " shownMini=" + shownMini + " timeMove=" + timeMove.toFixed(2)
    }
    // Every element that's visible on the island, named or not, but not what's in the open panel.
    // An unnamed one goes by its type and its text or icon, after the nearest named one around it.
    function debugLabel(item, around) {
        if (item.objectName)
            return item.objectName
        let type = String(item).split("(")[0].replace(/_QMLTYPE_\d+$/, "").replace(/^QQuick/, "")
        const text = item.text !== undefined && item.text !== null ? String(item.text) : ""
        if (text !== "")
            type += "'" + text.slice(0, 24) + "'"
        else if (item.source !== undefined && item.source !== null && String(item.source) !== "")
            type += "[" + String(item.source).split("/").pop().slice(0, 24) + "]"
        return (around ? around + ">" : "") + type
    }
    function debugElements() {
        const out = []
        const add = (item, around) => {
            let shows = 1
            for (let it = item; it && it !== island && it !== island.parent; it = it.parent)
                shows *= it.opacity
            const at = item.mapToItem(island, 0, 0)
            out.push(debugLabel(item, around) + "@" + at.x.toFixed(1) + "," + at.y.toFixed(1) + " " + item.width.toFixed(1) + "x" + item.height.toFixed(1)
                     + (shows < 0.999 ? " o=" + shows.toFixed(2) : ""))
        }
        const walk = (item, around) => {
            for (const child of item.children) {
                if (!child.visible || child === panelLoader.parent)
                    continue
                add(child, around)
                walk(child, child.objectName || around)
            }
        }
        walk(island, "")
        if (timeFlyer.visible)
            add(timeFlyer, "")
        return out.join("; ")
    }
    function debugSnapshot(what) {
        if (debugLogging)
            console.log("island-debug t=" + (Date.now() - debugStart) + " " + what + " | " + debugIsland() + " || " + debugElements())
    }
    function debugAnimation(name, running) {
        debugSnapshot("animation " + name + (running ? " start" : " end"))
    }
    // While any of them runs, a snapshot every frame.
    readonly property bool debugAnimating: widthAnimation.running || heightAnimation.running || shiftAnimation.running || liftAnimation.running
                                           || timeMover.running || changePhase !== "" || idleSlide.fading || miniSlide.fading
    FrameAnimation {
        running: island.debugLogging && island.debugAnimating
        onTriggered: island.debugSnapshot("frame")
    }
    Connections { target: widthAnimation; enabled: island.debugLogging; function onRunningChanged() { island.debugAnimation("width", widthAnimation.running) } }
    Connections { target: heightAnimation; enabled: island.debugLogging; function onRunningChanged() { island.debugAnimation("height", heightAnimation.running) } }
    Connections { target: shiftAnimation; enabled: island.debugLogging; function onRunningChanged() { island.debugAnimation("shift", shiftAnimation.running) } }
    Connections { target: liftAnimation; enabled: island.debugLogging; function onRunningChanged() { island.debugAnimation("lift", liftAnimation.running) } }
    Connections { target: timeMover; enabled: island.debugLogging; function onRunningChanged() { island.debugAnimation("timeMove", timeMover.running) } }
    Connections { target: goingUp; enabled: island.debugLogging; function onRunningChanged() { island.debugAnimation("goingUp", goingUp.running) } }
    Connections { target: dropIn; enabled: island.debugLogging; function onRunningChanged() { island.debugAnimation("comeDown", dropIn.running) } }
    Connections { target: idleSlide; enabled: island.debugLogging; function onFadingChanged() { island.debugAnimation("idleFade", idleSlide.fading) } }
    Connections { target: miniSlide; enabled: island.debugLogging; function onFadingChanged() { island.debugAnimation("miniFade", miniSlide.fading) } }
    Connections {
        target: island
        enabled: island.debugLogging
        function onRevealedChanged() { island.debugLog("revealed") }
        function onHoveredChanged() { island.debugLog("hovered") }
        function onChangePhaseChanged() { island.debugLog("phase") }
        function onMiniChanged() { island.debugLog("mini") }
        function onTuckedChanged() { island.debugLog("tucked") }
        function onHiddenByChanged() { island.debugLog("hiddenBy") }
        function onModeChanged() { island.debugLog("mode") }
        function onOverrideAwayChanged() { island.debugLog("away") }
        function onPointerAtEdgeChanged() { island.debugLog("edge") }
        function onSettledChanged() { island.debugLog("settled") }
        function onHoldingHoverChanged() { island.debugLog("hold") }
    }
    HoverHandler {
        id: hover
        // Reaching as far as the island was, while it changes over (hoverHeld).
        margin: island.holdingHover ? Math.max(0, island.x - island.hoverHeld.x, island.hoverHeld.x + island.hoverHeld.width - island.x - island.width,
                                               island.hoverHeld.y + island.hoverHeld.height - island.shapeRect.y - island.height) : 0
    }

    // Keeps the clock and "in N min" current; cheap enough not to align to the minute.
    Timer {
        interval: 15000
        repeat: true
        running: island.mode === "idle" && island.idleMode === "glances"
        onTriggered: island.refreshGlance()
    }
    Connections {
        target: island.calendar && island.calendar.changed ? island.calendar : null
        ignoreUnknownSignals: true
        function onChanged() { island.refreshGlance() }
    }

    Timer {
        interval: island.cycleInterval
        repeat: true
        running: island.activities.length > 1 && island.mode === "compact" && !island.cyclePaused
        onTriggered: island.step(1)
    }

    // A swipe holds the chosen activity on screen for a while before cycling resumes.
    Timer {
        id: swipePause
        interval: island.swipeHold
    }

    // A swipe ends once wheel events stop for a moment; until then it can step only once.
    Timer {
        id: swipeEnd
        interval: 250
        onTriggered: {
            island.swipeUsed = false
            island.wheelAccum = 0
        }
    }

    // Layer-shell surfaces get no clicks outside their input region, so the open
    // island closes when the pointer stays away for a moment instead.
    Timer {
        interval: 300
        running: island.openOnHover && island.hovered && !island.open && !island.menuOpen && island.mode !== "tour"
        onTriggered: island.open = true
    }

    // The menu closes once the pointer has left it for a moment.
    Timer {
        interval: 500
        running: island.menuOpen && !island.hovered
        onTriggered: island.menuOpen = false
    }

    Timer {
        id: closeTimer
        interval: 600
        // Stays open while typing a note or a search, even with the pointer elsewhere.
        running: island.open && !island.closeOnFocusLost && !island.hovered && !(panelLoader.item && panelLoader.item.typing)
                 && (!island.openedByKeyboard || island.touched)
        onTriggered: island.open = false
    }

    Timer {
        interval: 1000
        repeat: true
        // The music peek has a seek bar too.
        running: (island.mode === "open" || island.musicShown && island.mode === "peek") && island.playing
        onTriggered: island.player.updatePosition()
    }

    // Notch: flush with the screen top, with small curves into the panel. Pill: four rounded corners.
    // Switching shrinks the curves away first, then rounds the top corners.
    Shape {
        id: notch
        objectName: "islandShape"
        // 0 is notch, 1 is pill.
        property real p: island.pill ? 1 : 0
        Behavior on p { NumberAnimation { duration: 450; easing.type: Easing.InOutCubic } }
        property real notchR: island.size.r
        property real pillR: Math.min(island.size.h / 2, Math.max(island.size.r, island.barHeight / 2))
        Behavior on notchR { NumberAnimation { duration: 350 } }
        Behavior on pillR { NumberAnimation { duration: 350 } }
        readonly property real r: notchR + (pillR - notchR) * p
        readonly property real ear: island.earSize * Math.max(0, 1 - 2 * p)
        readonly property real topR: r * Math.max(0, 2 * p - 1)
        // Only one of the two is ever non-zero, so one arc serves both.
        readonly property real corner: ear + topR
        readonly property int turn: topR > 0 ? PathArc.Clockwise : PathArc.Counterclockwise
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            objectName: "islandFill"
            fillColor: Qt.rgba(island.palette.window.r, island.palette.window.g, island.palette.window.b, island.fillOpacity)
            // A thin edge in the cover's colour while the music turn shows; a faint one in the light theme.
            readonly property bool tintEdge: island.coverTinted && island.musicShown
            strokeWidth: tintEdge || island.lightLook ? 1 : -1
            strokeColor: tintEdge ? Qt.rgba(island.coverTint.r, island.coverTint.g, island.coverTint.b, 0.55) : Qt.rgba(0, 0, 0, 0.14)
            startX: notch.topR - notch.ear; startY: 0
            PathLine { x: island.width + notch.ear - notch.topR; y: 0 }
            PathArc { x: island.width; y: notch.corner; radiusX: notch.corner; radiusY: notch.corner; direction: notch.turn }
            PathLine { x: island.width; y: island.height - notch.r }
            PathArc { x: island.width - notch.r; y: island.height; radiusX: notch.r; radiusY: notch.r }
            PathLine { x: notch.r; y: island.height }
            PathArc { x: 0; y: island.height - notch.r; radiusX: notch.r; radiusY: notch.r }
            PathLine { x: 0; y: notch.corner }
            PathArc { x: notch.topR - notch.ear; y: 0; radiusX: notch.corner; radiusY: notch.corner; direction: notch.turn }
        }
    }

    readonly property bool musicShown: activity === "music" && player !== null && (mode === "compact" || mode === "peek")
    property real verticalAccum: 0
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onPressed: island.pressedForTrace()
        onClicked: mouse => {
            if (island.mode === "tour")
                return
            if (mouse.button === Qt.RightButton) {
                if (!island.open) {
                    island.menuOpen = !island.menuOpen
                }
                return
            }
            if (island.mode === "menu") {
                island.menuOpen = false
                return
            }
            if (mouse.button === Qt.MiddleButton) {
                if (island.player && !island.open)
                    island.player.PlayPause()
                return
            }
            if (island.mode === "alert" && island.alert.kind === "notification") {
                // The app's own default action opens the right chat or page; otherwise just the app.
                if (island.alert.hasDefault && island.alert.serverId > 0)
                    island.notificationAction(island.alert.serverId, "default", island.alert.desktopEntry || "", island.alert.origin || "")
                else
                    island.notificationClicked(island.alert.desktopEntry || "", island.alert.origin || "")
                island.alert = null
                return
            }
            if (island.mode === "alert" && island.alert.kind === "job") {
                if (island.alert.ok && island.alert.folder)
                    island.linkRequested(island.alert.folder)
                island.alert = null
                return
            }
            island.open = true
        }
        onWheel: wheel => {
            island.debugLog("wheel ay=" + wheel.angleDelta.y + " ax=" + wheel.angleDelta.x + " py=" + wheel.pixelDelta.y + " px=" + wheel.pixelDelta.x
                            + " inv=" + wheel.inverted + " at=" + Math.round(wheel.x) + "," + Math.round(wheel.y))
            if (island.open) {
                wheel.accepted = false
                return
            }
            // Up and down: the volume (on music, or the idle island when that's on), minutes on the
            // timer's turn, the jobs' list or an override put away. Sideways: switch turns.
            if (Math.abs(wheel.angleDelta.y) > Math.abs(wheel.angleDelta.x)) {
                const v = L.wheelSteps(island.verticalAccum, L.scrollAmount(wheel.angleDelta.y, wheel.inverted))
                island.verticalAccum = v.accum
                if (v.steps === 0)
                    return
                // Scrolling down on the jobs override opens their list, with pause and cancel.
                if (v.steps < 0 && island.mode === "idle" && !island.shownMini && island.changePhase === ""
                        && island.showsOverride && island.shownGlance.kind === "jobs" && !island.overrideAway) {
                    island.openJobsList()
                // An override, when scrolling puts it away: up puts it away, down brings it back.
                } else if (island.hideOverrideScroll && island.mode === "idle" && !island.shownMini && island.overriding(island.glance)) {
                    island.scrollOverride(v.steps > 0)
                } else if (island.activity === "timer" && island.timerActive && (island.mode === "compact" || island.mode === "peek")) {
                    const t = island.timer
                    const add = L.timerStepMinutes(t.paused ? t.pausedRemainingMs : t.remainingMs, v.steps)
                    if (add !== 0)
                        t.addMinutes(add)
                // The volume: on music's own view, and on the idle island (its overrides included) when
                // that's on. Nowhere else, such as the jobs' list.
                } else if (((island.mode === "compact" || island.mode === "peek") && island.activity === "music")
                           || (island.mode === "idle" && island.idleScroll)) {
                    island.volumeStep(v.steps)
                }
                return
            }
            swipeEnd.restart()
            if (island.swipeUsed)
                return
            const r = L.wheelSteps(island.wheelAccum, -wheel.angleDelta.x)
            island.wheelAccum = r.accum
            if (r.steps !== 0) {
                island.swipeUsed = true
                island.step(r.steps > 0 ? 1 : -1)
                swipePause.restart()
            }
        }
    }

    // The idle island: three sections of glances (L.GLANCES), each in the order Settings has
    // them, with an override glance or an animation in the middle instead. A section makes its
    // glances again only when that order changes, not as they come and go: a pill made again
    // would lose the pointer resting on it, and pointing at it would start over.
    Slide {
        id: idleSlide
        objectName: "idleSlide"
        shown: island.mode === "idle" && (!island.shownMini || island.timeMoving)
        // To and from the ultra-compact layout its sides come out from behind the time, and go back
        // behind it, in full view: no fading or sliding in. Changing over, it goes up and out, or
        // comes down in, in full view too. Nothing in it ever shows past the island's edges.
        slides: !island.shownMini && !island.timeMoving && !island.menuShape && island.changePhase === ""
        forced: island.mode === "idle" && (island.timeMoving || ((island.changePhase === "out" || island.changePhase === "in" || island.changePhase === "outOfMini") && island.arriving === "idle"))
        drop: island.menuShape ? (island.height - island.barHeight) / 2 : 0
        rise: island.riseOf("idle")
        fadeOut: island.menuShape ? 260 : 90
        clip: true

        // The left section, from the left end. Just after switching Activity, the desktops come after it.
        // While the time moves to or from the ultra-compact layout, each side stays at the island's
        // edge but only shows on its own side of the time: it slides out from behind the time, and
        // back in behind it, instead of across it.
        TimeSide {
            id: leftClip
            objectName: "glanceLeftClip"
            active: island.timeLocked && island.timeSection !== "left"
            timeAt: "right"
            width: active ? Math.max(0, island.timeEdgeLeft) : parent.width
            height: parent.height
            Row {
                id: leftRow
                objectName: "glanceLeft"
                height: island.chipHeight
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: island.px(7)
                Row {
                    id: leftSection
                    height: island.chipHeight
                    spacing: island.px(7)
                    Repeater {
                        model: island.placedGlances.left
                        delegate: GlanceSlot {}
                    }
                }
                Pager {
                    objectName: "flashPager"
                    names: "flashDesktopPill"
                    visible: island.showsActivityFlash && !!island.shownGlance.showDesktops
                }
            }
        }

        // The middle: an override glance, or the center section. Kept in the middle of the screen,
        // or of the island, or as near as the two ends leave room for.
        TimeSide {
            id: centerClip
            objectName: "glanceCenterClip"
            active: island.timeLocked && island.timeSection !== "center"
            timeAt: island.timeSection === "left" ? "left" : "right"
            x: active && island.timeSection === "left" ? Math.min(parent.width, island.timeEdgeRight) : 0
            width: !active ? parent.width : island.timeSection === "left" ? parent.width - x : Math.max(0, island.timeEdgeLeft)
            height: parent.height
            Row {
                id: glanceRow
                objectName: "glanceRow"
                height: island.chipHeight
                visible: island.glancesShown
                anchors.verticalCenter: parent.verticalCenter
                // With the time in it, it goes along with the moving time.
                x: (island.timeLocked && island.timeSection === "center" ? island.flyerX - island.timeInRow.x
                                                                         : island.idleMiddleX + (island.middleWidth - width) / 2) - centerClip.x
                spacing: island.px(7)
                readonly property string kind: island.showsOverride ? island.shownGlance.kind : ""
                readonly property color tint: kind === "event" ? palette.accent : kind === "batteryLow" || kind === "deviceLow" ? "#ff6b6b"
                                            : kind === "batteryCharging" ? "#4ade80" : palette.windowText

                Kirigami.Icon {
                    roundToIconSize: false
                    objectName: "glanceIcon"
                    visible: parent.kind !== "" && parent.kind !== "volumes"
                    anchors.verticalCenter: parent.verticalCenter
                    width: island.chipHeight
                    height: island.chipHeight
                    source: parent.kind === "event" ? "view-calendar" : island.shownGlance.icon || "battery-010"
                    color: parent.tint
                    isMask: true
                }
                PillText {
                    id: glanceTitleText
                    objectName: "glanceTitle"
                    visible: parent.kind !== "" && parent.kind !== "volumes"
                    width: Math.min(implicitWidth, island.idleBase - island.px(110) - (glanceJoin.wanted ? glanceJoin.width + parent.spacing : 0))
                    text: island.shownGlance.title || ""
                    color: parent.kind === "batteryLow" || parent.kind === "deviceLow" ? "#ff8a8a" : palette.windowText
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                    elide: Text.ElideRight
                }
                PillText {
                    objectName: "glanceDetail"
                    visible: parent.kind !== "" && parent.kind !== "volumes" && text !== ""
                    text: island.shownGlance.detail || ""
                    color: palette.placeholderText
                }
                Rectangle {
                    id: glanceJoin
                    objectName: "glanceJoin"
                    readonly property bool wanted: parent.kind === "event" && !!island.shownGlance.link && island.glances.meetings !== false
                    visible: wanted
                    anchors.verticalCenter: parent.verticalCenter
                    width: joinText.implicitWidth + 20
                    height: island.chipHeight
                    radius: height / 2
                    color: joinArea.containsMouse ? Qt.lighter(palette.accent, 1.15) : palette.accent
                    PillText {
                        id: joinText
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Join"
                        color: "#ffffff"
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: joinArea
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        onClicked: island.linkRequested(island.shownGlance.link)
                    }
                }
                // The volume of each output with something playing, while there's more than one.
                Row {
                    objectName: "glanceVolumes"
                    visible: parent.kind === "volumes"
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Math.ceil(L.VOLUME_GAP * island.closedScale)
                    Repeater {
                        model: island.volumeOutputs
                        delegate: Item {
                            id: outputVolume
                            required property var modelData
                            required property int index
                            readonly property bool muted: !!modelData && modelData.muted
                            objectName: "glanceVolume" + index
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.ceil(L.VOLUME_WIDTH * island.closedScale)
                            height: island.chipHeight
                            Kirigami.Icon {
                                roundToIconSize: false
                                objectName: "volumeIcon"
                                anchors.verticalCenter: parent.verticalCenter
                                width: island.chipHeight
                                height: island.chipHeight
                                source: outputVolume.muted ? "audio-volume-muted" : outputVolume.modelData && outputVolume.modelData.iconName || "audio-speakers"
                                fallback: "audio-speakers"
                                color: outputVolume.muted ? "#ff8a8a" : palette.windowText
                                isMask: true
                            }
                            PillText {
                                objectName: "volumeText"
                                x: island.px(20)
                                text: outputVolume.modelData ? Math.round(outputVolume.modelData.volume / 65536 * 100) + "%" : ""
                                color: outputVolume.muted ? palette.placeholderText : palette.windowText
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                            }
                            // Two outputs can share an icon, so pointing at one names it.
                            HoverHandler { id: volumeHover }
                            QQC.ToolTip.visible: volumeHover.hovered && !!modelData
                            QQC.ToolTip.text: modelData ? modelData.description : ""
                            QQC.ToolTip.delay: 300
                        }
                    }
                }
                // Just after a switch of virtual desktop, without the pager among the glances: the desktops alone.
                Pager {
                    objectName: "flashPagerMiddle"
                    names: "flashMiddleDesktopPill"
                    visible: island.showsDesktopSwitch
                }
                Row {
                    id: centerSection
                    objectName: "glanceCenter"
                    // Empty, it would leave a gap after an override.
                    visible: island.shownGlances.center.length > 0
                    height: island.chipHeight
                    spacing: island.px(7)
                    Repeater {
                        model: island.placedGlances.center
                        delegate: GlanceSlot {}
                    }
                }
            }
        }

        // The jobs override's progress, along the bottom edge, when there's a percentage.
        Rectangle {
            objectName: "jobsOverrideLine"
            visible: island.showsOverride && island.shownGlance.kind === "jobs" && island.shownGlance.percent >= 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.bottomMargin: 1
            height: 2
            radius: 1
            color: palette.button
            Rectangle {
                width: parent.width * Math.max(0, island.shownGlance.percent || 0) / 100
                height: parent.height
                radius: 1
                color: palette.accent
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
        }

        // The next task, from the left end: tick the circle to mark it done. As far as the right
        // end, or new notifications next to it; after them when they're at the left end.
        Row {
            id: todoRow
            objectName: "todoRow"
            visible: island.todoShown
            x: island.todoStart
            anchors.verticalCenter: parent.verticalCenter
            height: island.chipHeight
            spacing: island.px(7)
            Rectangle {
                objectName: "glanceTodoCheck"
                anchors.verticalCenter: parent.verticalCenter
                width: island.chipHeight
                height: island.chipHeight
                radius: width / 2
                color: todoCheckArea.containsMouse ? palette.accent : "transparent"
                border.color: palette.accent
                border.width: 1.5
                Text {
                    anchors.centerIn: parent
                    visible: todoCheckArea.containsMouse
                    text: "✓"
                    color: "#ffffff"
                    font.pixelSize: island.px(9)
                }
                MouseArea {
                    id: todoCheckArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: island.todoDone(island.shownGlance.id)
                }
            }
            PillText {
                objectName: "todoTitle"
                width: Math.max(0, Math.min(implicitWidth, island.todoEnd - island.todoStart - island.chipHeight - island.px(7)))
                text: island.todoShown ? island.shownGlance.title || "" : ""
                color: palette.windowText
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }

        // The right section, from the right end, left of the chips. Just after switching
        // Activity, the new one comes before it.
        TimeSide {
            id: rightClip
            objectName: "glanceRightClip"
            active: island.timeLocked && island.timeSection !== "right"
            timeAt: "left"
            x: active ? Math.min(parent.width, island.timeEdgeRight) : 0
            width: parent.width - x
            height: parent.height
            Row {
                id: rightRow
                objectName: "glanceRight"
                height: island.chipHeight
                anchors.right: parent.right
                anchors.rightMargin: 12 + island.chipsWidth
                anchors.verticalCenter: parent.verticalCenter
                spacing: island.px(7)
                Item {
                    objectName: "flashActivity"
                    visible: island.showsActivityFlash
                    height: island.chipHeight
                    // As wide for every Activity (the longest name's room), with the icon and name at
                    // its right end: what a shorter name leaves over is on their left.
                    width: island.chipHeight + island.px(7) + island.activityFlashNameWidth
                    Row {
                        anchors.right: parent.right
                        height: parent.height
                        spacing: island.px(7)
                        Kirigami.Icon {
                            roundToIconSize: false
                            objectName: "flashActivityIcon"
                            anchors.verticalCenter: parent.verticalCenter
                            width: island.chipHeight
                            height: island.chipHeight
                            source: island.kdeActivity.icon || "activities"
                            fallback: "activities"
                            color: palette.windowText
                        }
                        PillText {
                            objectName: "flashActivityName"
                            width: Math.min(Math.ceil(implicitWidth) + 2, island.activityFlashNameWidth)
                            text: island.shownGlance.title || ""
                            textFormat: Text.PlainText
                            color: palette.windowText
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -8
                                anchors.leftMargin: -island.px(27)
                                cursorShape: Qt.PointingHandCursor
                                onClicked: island.activitySwitcherRequested()
                            }
                        }
                    }
                }
                Row {
                    id: rightSection
                    height: island.chipHeight
                    spacing: island.px(7)
                    Repeater {
                        model: island.placedGlances.right
                        delegate: GlanceSlot {}
                    }
                }
            }
        }

        // In the middle, between what's at the two ends.
        IdleArt {
            objectName: "idleArt"
            visible: island.idleMode === "animation" && !island.previewGlances && island.idleAnimation.startsWith("builtin:")
            x: island.idleMiddleX - 2
            width: island.middleWidth + 4
            height: parent.height
            name: visible ? island.idleAnimation.slice(8) : ""
            playing: visible && !island.userIdle && (!island.animateOnHoverOnly || island.hovered)
        }

        AnimatedImage {
            objectName: "idleAnimation"
            visible: island.idleMode === "animation" && !island.previewGlances && !island.idleAnimation.startsWith("builtin:")
            x: island.idleMiddleX
            anchors.verticalCenter: parent.verticalCenter
            width: island.middleWidth
            height: island.height - 8
            fillMode: Image.PreserveAspectFit
            source: visible ? island.idleAnimation : ""
            // Playing all day keeps the GPU awake, so by default it only plays under the pointer.
            playing: visible && !island.userIdle && (!island.animateOnHoverOnly || island.hovered)
            asynchronous: true
        }

        // Each glance, for the section Settings puts it in to make (GlanceSlot).
        Item {

            Component {
                id: activityGlance
                Glance {
                    key: "activity"
                    // KDE's current Activity.
                    Kirigami.Icon {
                        roundToIconSize: false
                        objectName: "glanceActivityIcon"
                        anchors.verticalCenter: parent.verticalCenter
                        width: island.chipHeight
                        height: island.chipHeight
                        // Not a mask: people pick full-colour icons for their Activities too.
                        source: island.kdeActivity.icon || "activities"
                        fallback: "activities"
                        color: palette.windowText
                    }
                    PillText {
                        objectName: "glanceActivity"
                        width: island.activityNameWidth
                        text: island.kdeActivity.name || (island.previewGlances ? "Activity" : "")
                        textFormat: Text.PlainText
                        color: palette.windowText
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        // Opens KDE's Activity switcher; covers the icon before the name too.
                        MouseArea {
                            objectName: "glanceActivityArea"
                            anchors.fill: parent
                            anchors.margins: -8
                            anchors.leftMargin: -island.px(27)
                            anchors.rightMargin: -5
                            cursorShape: Qt.PointingHandCursor
                            onClicked: island.activitySwitcherRequested()
                        }
                    }
                }
            }
            // A pager like Plasma's: a grey pill per virtual desktop, the current one in the
            // accent colour. Click one to switch to it.
            Component {
                id: desktopsGlance
                Glance {
                    key: "desktops"
                    Pager {
                        objectName: "glancePager"
                    }
                }
            }
            Component {
                id: timeGlance
                Glance {
                    key: "time"
                    PillText {
                        id: glanceTimeText
                        objectName: "glanceTime"
                        text: island.layoutGlance.time || ""
                        color: palette.windowText
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                        // The moving time stands in for it on its way, and the small layout's after.
                        opacity: island.timeLocked ? 0 : 1
                        Component.onCompleted: island.idleTime = glanceTimeText
                        Component.onDestruction: if (island.idleTime === glanceTimeText) island.idleTime = null
                    }
                }
            }
            Component {
                id: weatherGlance
                Glance {
                    key: "weather"
                    Kirigami.Icon {
                        roundToIconSize: false
                        anchors.verticalCenter: parent.verticalCenter
                        width: island.chipHeight
                        height: island.chipHeight
                        source: W.describe(island.weather ? island.weather.code : -1).icon
                        color: palette.windowText
                        isMask: true
                    }
                    PillText {
                        objectName: "glanceWeather"
                        text: island.weather ? island.weather.temperature + "°" : island.previewGlances ? "–°" : ""
                        color: palette.windowText
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                }
            }
            Component {
                id: updatesGlance
                Glance {
                    key: "updates"
                    Kirigami.Icon {
                        roundToIconSize: false
                        visible: island.layoutGlance.updates > 0 || island.previewGlances
                        anchors.verticalCenter: parent.verticalCenter
                        width: island.chipHeight
                        height: island.chipHeight
                        source: "update-none"
                        fallback: "view-refresh"
                        color: palette.windowText
                        isMask: true
                    }
                    UpdateCount {
                        name: "glanceUpdates"
                        visible: island.layoutGlance.updates > 0 || island.previewGlances
                        count: island.layoutGlance.updates || 0
                    }
                    // AUR updates: a "!" in a circle, then how many.
                    Rectangle {
                        objectName: "glanceAurIcon"
                        visible: island.layoutGlance.aurUpdates > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: island.fit(14)
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.width: Math.max(1, Math.round(width / 12))
                        border.color: palette.windowText
                        PillText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "!"
                            color: palette.windowText
                            font.weight: Font.Bold
                        }
                    }
                    UpdateCount {
                        name: "glanceAurUpdates"
                        visible: island.layoutGlance.aurUpdates > 0
                        count: island.layoutGlance.aurUpdates || 0
                        glow: !!island.layoutGlance.selfUpdate
                    }
                }
            }
            // Music, the timer and jobs while they're going on: point at one for more.
            Component {
                id: musicGlance
                Glance {
                    key: "music"
                    ActivityPill {
                        name: "music"
                        Bars {
                            objectName: "pillBars"
                            anchors.verticalCenter: parent.verticalCenter
                            height: island.chipHeight - 6
                            grow: height / 14
                            running: island.playing && island.mode === "idle"
                            level: island.audioLevel
                            color: island.coverTinted ? island.coverTint : palette.brightText
                        }
                    }
                }
            }
            Component {
                id: timerGlance
                Glance {
                    key: "timer"
                    ActivityPill {
                        name: "timer"
                        Kirigami.Icon {
                            roundToIconSize: false
                            anchors.verticalCenter: parent.verticalCenter
                            width: island.fit(12)
                            height: island.fit(12)
                            source: "chronometer"
                            color: island.timerTint
                            isMask: true
                        }
                        PillText {
                            objectName: "timerPillText"
                            text: island.timerText || (island.previewGlances ? "0:00" : "")
                            color: island.timerTint
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }
            Component {
                id: jobsGlance
                Glance {
                    key: "jobs"
                    ActivityPill {
                        name: "jobs"
                        // Text in the accent can be too dark to read on this, so only the tile has it.
                        tint: Qt.rgba(palette.accent.r, palette.accent.g, palette.accent.b, 0.5)
                        Kirigami.Icon {
                            roundToIconSize: false
                            anchors.verticalCenter: parent.verticalCenter
                            width: island.fit(10)
                            height: island.fit(10)
                            source: "download-symbolic"
                            color: palette.windowText
                            isMask: true
                        }
                        PillText {
                            objectName: "jobsPillText"
                            text: L.jobsProgress(island.jobs)
                            color: palette.windowText
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }

            // New notifications: the same shape as the jobs pill, in amber, so they never read as a
            // download or the battery. Click it for the Notifications tab.
            Component {
                id: notificationsGlance
                Glance {
                    key: "notifications"
                    ChipFace {
                        id: historyChip
                        objectName: "historyChip"
                        anchors.verticalCenter: parent.verticalCenter
                        lit: historyArea.containsMouse
                        // Unseen while its copy flies it to where it's going (chipFlying).
                        opacity: island.chipHidden ? 0 : 1
                        Component.onCompleted: island.historyChipItem = historyChip
                        Component.onDestruction: if (island.historyChipItem === historyChip) island.historyChipItem = null
                        // Opens the Notifications tab.
                        MouseArea {
                            id: historyArea
                            objectName: "historyChipArea"
                            anchors.fill: parent
                            anchors.margins: -5
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                island.requestedTab = "notifications"
                                island.open = true
                            }
                        }
                    }
                }
            }

            // Battery level as a ring, in the accent colour; inverted while charging, until 100%.
            Component {
                id: batteryGlance
                Glance {
                    key: "battery"
                    Shape {
                        id: batteryRing
                        objectName: "batteryRing"
                        anchors.verticalCenter: parent.verticalCenter
                        width: island.chipHeight
                        height: island.chipHeight
                        preferredRendererType: Shape.CurveRenderer
                        readonly property real mid: width / 2
                        readonly property real ringRadius: width * 5.5 / 14
                        readonly property string tip: L.batteryTooltip(island.battery, island.batteryState, island.batteryMinutes, island.batteries)
                        // island.charging only means plugged in; a battery held at a charge limit isn't charging.
                        readonly property bool filling: island.charging && island.batteryState === "Charging" && island.battery < 100
                        readonly property color accent: island.palette.accent
                        // Low, on battery: a "!" in the ring. The row giving way to a warning is an override glance.
                        PillText {
                            objectName: "batteryWarning"
                            visible: !!island.layoutGlance.lowBattery
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "!"
                            color: "#ff6b6b"
                            font.weight: Font.Bold
                        }
                        // Point at the ring for the battery's details.
                        HoverHandler {
                            id: batteryHover
                            margin: 6
                        }
                        readonly property bool tipShown: batteryHover.hovered
                        QQC.ToolTip.visible: tipShown
                        QQC.ToolTip.text: tip
                        QQC.ToolTip.delay: 300
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: palette.dark
                            strokeWidth: batteryRing.width * 2.2 / 14
                            PathAngleArc { centerX: batteryRing.mid; centerY: batteryRing.mid; radiusX: batteryRing.ringRadius; radiusY: batteryRing.ringRadius; startAngle: 0; sweepAngle: 360 }
                        }
                        ShapePath {
                            objectName: "batteryLevel"
                            fillColor: "transparent"
                            strokeColor: batteryRing.filling ? Qt.rgba(1 - batteryRing.accent.r, 1 - batteryRing.accent.g, 1 - batteryRing.accent.b, 1)
                                                             : batteryRing.accent
                            strokeWidth: batteryRing.width * 2.2 / 14
                            capStyle: ShapePath.RoundCap
                            // Counterclockwise from the top, so it drains clockwise: at 75% the gap is from 12 to 3 o'clock.
                            PathAngleArc {
                                objectName: "batteryArc"
                                centerX: batteryRing.mid; centerY: batteryRing.mid; radiusX: batteryRing.ringRadius; radiusY: batteryRing.ringRadius
                                startAngle: -90
                                sweepAngle: -360 * Math.max(0, Math.min(100, island.battery)) / 100
                                Behavior on sweepAngle { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }
            }
        }
    }
    readonly property var glanceComponents: ({ activity: activityGlance, desktops: desktopsGlance, time: timeGlance, weather: weatherGlance,
                                               updates: updatesGlance, music: musicGlance, timer: timerGlance,
                                               jobs: jobsGlance, notifications: notificationsGlance, battery: batteryGlance })

    readonly property bool showMusic: activity === "music" && (mode === "compact" || mode === "peek")
    readonly property bool showTimer: activity === "timer" && (mode === "compact" || mode === "peek")
    readonly property bool showJobs: activity === "jobs" && (mode === "compact" || mode === "peek")
    readonly property color jobInk: Qt.lighter(palette.accent, 1.45)
    readonly property color jobTile: Qt.rgba(palette.accent.r, palette.accent.g, palette.accent.b, 0.22)
    // Pomodoro phases colour the countdown: tomato while focusing, green on a break.
    readonly property color timerTint: timer && timer.pomodoro ? (timer.phase === "work" ? "#ff6b5a" : "#30d158") : palette.brightText
    readonly property string timerText: timerActive ? L.countdownText(timer.paused ? timer.pausedRemainingMs : timer.remainingMs) : ""

    // Jobs never use a circle, so they can't be mistaken for the idle battery ring.
    component JobTile: Rectangle {
        // A printer for a document being printed.
        property bool printing: false
        width: 18
        height: width
        radius: width / 3
        color: island.jobTile
        Kirigami.Icon {
            roundToIconSize: false
            anchors.centerIn: parent
            width: parent.width * 2 / 3
            height: width
            source: parent.printing ? "printer-symbolic" : "download-symbolic"
            color: island.jobInk
            isMask: true
        }
    }

    // Shown on the music and timer turns while jobs run.
    component JobChip: Rectangle {
        objectName: "jobChip"
        visible: island.jobs.count > 0 && island.mode === "compact"
        anchors.verticalCenter: parent.verticalCenter
        width: chipRow.implicitWidth + 12
        height: island.chipHeight
        radius: height / 2
        color: island.jobTile
        Row {
            id: chipRow
            height: island.chipHeight
            anchors.centerIn: parent
            spacing: 4
            Kirigami.Icon {
                roundToIconSize: false
                anchors.verticalCenter: parent.verticalCenter
                width: island.fit(10)
                height: island.fit(10)
                source: "download-symbolic"
                color: island.jobInk
                isMask: true
            }
            PillText {
                objectName: "jobChipText"
                text: L.jobsProgress(island.jobs)
                color: island.jobInk
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }


    // Where a section makes one of its glances; it only takes room while the glance shows.
    component GlanceSlot: Loader {
        required property string modelData
        readonly property bool shows: item !== null && item.at >= 0
        visible: shows
        // A row leaves out what's hidden only when it sees it go: hidden while the whole island
        // was hidden too (an Activity's flash taking a task's place as the island comes out of
        // the micro island), it kept its room. With no width, it's left out whatever happened.
        width: shows ? item.implicitWidth : 0
        sourceComponent: island.glanceComponents[modelData] || null
        // Under the next task it keeps its place, unseen and not taking clicks.
        readonly property bool underTask: island.todoShown && (modelData !== "notifications" || island.notificationsAt === "center")
        opacity: underTask ? 0 : 1
        enabled: !underTask
        Component.onCompleted: if (modelData === "notifications") island.notificationsSlot = this
        Component.onDestruction: if (island.notificationsSlot === this) island.notificationsSlot = null
    }

    // One glance (L.GLANCES). It shows while it has something to (shownGlances), with a thin line
    // before it when the glance to its left needs one (L.glanceDivider).
    // One side of the time while it moves to or from the ultra-compact layout: what's in it shows
    // only up to the time, on its timeAt side, and fades out on the way there, faster and faster
    // the nearer it gets. A real fade, so a see-through, blurred island shows behind it as ever.
    // The new notifications' chip: a bell and how many, on amber.
    component ChipFace: Rectangle {
        property bool lit: false
        width: chipRow.implicitWidth + 12
        height: island.chipHeight
        radius: height / 2
        color: lit ? "#4a3815" : "#33270f"
        Row {
            id: chipRow
            height: island.chipHeight
            anchors.centerIn: parent
            spacing: 4
            Kirigami.Icon {
                roundToIconSize: false
                anchors.verticalCenter: parent.verticalCenter
                width: island.fit(11)
                height: island.fit(11)
                source: "notifications"
                color: "#ffb340"
                isMask: true
            }
            PillText {
                objectName: "historyChipText"
                text: island.newNotifications
                color: "#ffb340"
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }

    component TimeSide: Item {
        id: side
        property bool active: false
        property string timeAt: "right"
        default property alias content: inner.data
        clip: active
        Item {
            id: inner
            anchors.fill: parent
            // The fade is drawn on the GPU; drawn in software, it's a plain cut at the time.
            layer.enabled: side.active && GraphicsInfo.api !== GraphicsInfo.Software
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: fadeMask
                // A soft mask: the gradient below fades rather than cuts.
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
        }
        Item {
            id: fadeMask
            anchors.fill: parent
            visible: false
            layer.enabled: true
            readonly property real feather: Math.min(width, island.px(18))
            // How much shows at a point from the feather's outer end (0) to the time (1).
            function shows(p) { return Qt.rgba(1, 1, 1, 1 - p * p) }
            Rectangle {
                x: side.timeAt === "right" ? 0 : fadeMask.feather
                width: fadeMask.width - fadeMask.feather
                height: fadeMask.height
                color: "white"
            }
            Rectangle {
                id: featherRect
                x: side.timeAt === "right" ? fadeMask.width - width : 0
                width: fadeMask.feather
                height: fadeMask.height
                // Gradient positions run left to right.
                function at(p) { return side.timeAt === "right" ? p : 1 - p }
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: featherRect.at(0); color: fadeMask.shows(0) }
                    GradientStop { position: featherRect.at(0.4); color: fadeMask.shows(0.4) }
                    GradientStop { position: featherRect.at(0.65); color: fadeMask.shows(0.65) }
                    GradientStop { position: featherRect.at(0.85); color: fadeMask.shows(0.85) }
                    GradientStop { position: featherRect.at(1); color: fadeMask.shows(1) }
                }
            }
        }
    }

    component Glance: Row {
        id: glanceBox
        property string key
        default property alias content: glanceBody.data
        readonly property var shownHere: island.shownGlances.left.includes(key) ? island.shownGlances.left
                                       : island.shownGlances.center.includes(key) ? island.shownGlances.center : island.shownGlances.right
        readonly property int at: shownHere.indexOf(key)
        objectName: "glance-" + key
        visible: at >= 0
        height: island.chipHeight
        spacing: island.px(7)
        Rectangle {
            visible: glanceBox.at > 0 && L.glanceDivider(glanceBox.shownHere[glanceBox.at - 1], glanceBox.key)
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: island.chipHeight
            color: palette.dark
        }
        Row {
            id: glanceBody
            height: island.chipHeight
            spacing: island.px(7)
        }
    }

    // A pager like Plasma's: a grey pill per virtual desktop, the current one in the accent
    // colour. Click one to switch to it. names starts each pill's objectName.
    component Pager: Row {
        id: pager
        property string names: "desktopPill"
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        spacing: L.PAGER_GAP
        Repeater {
            // Counted, not the list itself: a switch then recolours the pills instead of making them again.
            model: island.shownDesktops.length
            delegate: Rectangle {
                id: desktopPill
                required property int index
                readonly property var desktop: island.shownDesktops[index] || ({ id: "", number: 0, current: false })
                readonly property bool current: !!desktop.current
                objectName: pager.names + index
                width: L.pagerPillWidth(desktop.number, island.closedScale)
                height: island.chipHeight
                radius: height / 2
                color: current ? palette.accent
                     : Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, desktopArea.containsMouse ? 0.42 : 0.28)
                Behavior on color { ColorAnimation { duration: 150 } }
                PillText {
                    objectName: "desktopNumber"
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: desktopPill.desktop.number
                    // White on the accent like the Join button, unless the accent is too pale for it.
                    color: !desktopPill.current ? palette.windowText
                         : L.contrastRatio("#ffffff", palette.accent) >= 3 ? "#ffffff" : "#111113"
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                MouseArea {
                    id: desktopArea
                    anchors.fill: parent
                    // Half the gap either side, so there's no dead space between pills.
                    anchors.leftMargin: -L.PAGER_GAP / 2
                    anchors.rightMargin: -L.PAGER_GAP / 2
                    anchors.topMargin: -8
                    anchors.bottomMargin: -8
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (desktopPill.desktop.id) island.desktopPicked(desktopPill.desktop.id)
                }
            }
        }
    }

    // As tall as the island, so that it's easy to point at. Clicks go to the island.
    component ActivityPill: Item {
        id: activityPill
        property string name
        property color tint: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.14)
        default property alias content: pillContent.data
        objectName: name + "Pill"
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: pillContent.implicitWidth + 12
        height: island.barHeight
        Rectangle {
            objectName: activityPill.name + "PillShape"
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: island.chipHeight
            radius: height / 2
            // Only the pill itself opens its peek, not the island above or below it.
            HoverHandler {
                id: pillHover
                cursorShape: Qt.PointingHandCursor
                onHoveredChanged: island.pointAt(activityPill.name, hovered, activityPill)
            }
            color: pillHover.hovered ? Qt.rgba(parent.tint.r, parent.tint.g, parent.tint.b, Math.min(1, parent.tint.a + 0.12)) : parent.tint
            Behavior on color { ColorAnimation { duration: 120 } }
            Row {
                id: pillContent
                anchors.centerIn: parent
                height: parent.height
                spacing: 4
            }
        }
    }


    Slide {
        shown: island.showMusic && !island.mini

        CoverArt {
            id: art
            readonly property int side: island.mode === "peek" ? 34 : island.chipHeight
            width: side
            height: side
            radius: Math.round(side * 0.36)
            x: island.mode === "peek" ? 12 : 8
            y: (island.height - side) / 2
            source: island.player ? island.artUrl : ""
            fallbackIcon: L.playerIcon(island.player, island.siteIcon)
        }

        Bars {
            id: musicBars
            objectName: "bars"
            height: island.chipHeight
            grow: height / 14
            visible: island.mode === "compact"
            running: island.playing
            level: island.audioLevel
            color: island.coverTinted ? island.coverTint : palette.brightText
            anchors.right: parent.right
            anchors.rightMargin: 10 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
        }

        // The song title between the cover and the bars, or the lyric line being sung when there
        // is one. A line too long for the gap scrolls slowly right to left, pausing at the start
        // of each pass.
        Item {
            id: compactTitle
            objectName: "compactTitle"
            visible: island.mode === "compact"
            anchors.left: art.right
            anchors.leftMargin: 8
            anchors.right: musicBars.left
            anchors.rightMargin: 8
            anchors.verticalCenter: art.verticalCenter
            height: island.chipHeight
            clip: true

            readonly property bool lyric: island.showsLyricLine && island.pillLyric !== ""
            readonly property string title: lyric ? island.pillLyric : (island.player ? island.player.track || "" : "")
            readonly property int gap: 40
            // The room the words will have once the pill has settled: while it grows for a lyric
            // line this is already the end width, so a line that fits never starts scrolling.
            readonly property real room: lyric ? Math.max(0, island.compactPillWidth - island.compactEnds) : width
            readonly property bool scrolls: compactTitleText.implicitWidth > room
            readonly property real distance: compactTitleText.implicitWidth + gap
            // 0 at the start of a pass; the marquee moves it left while a line scrolls.
            property real scrollX: 0
            onTitleChanged: {
                restartScroll()
                lineFade.restart()
            }
            onScrollsChanged: restartScroll()
            onVisibleChanged: restartScroll()

            function restartScroll() {
                marqueeScroll.stop()
                scrollX = 0
                if (scrolls && visible)
                    marqueeScroll.start()
            }

            Row {
                id: marquee
                height: island.chipHeight
                // A lyric line sits in the middle of the gap between the cover and the bars.
                x: compactTitle.scrolls ? compactTitle.scrollX
                   : compactTitle.lyric ? (compactTitle.width - compactTitleText.implicitWidth) / 2
                   : 0
                spacing: compactTitle.gap
                PillText {
                    id: compactTitleText
                    objectName: "compactTitleText"
                    text: compactTitle.title
                    color: palette.windowText
                    font.weight: Font.DemiBold
                }
                // A second copy follows the first, so the loop has no jump.
                PillText {
                    visible: compactTitle.scrolls
                    text: compactTitle.title
                    color: palette.windowText
                    font.weight: Font.DemiBold
                }
            }

            // Each new lyric line comes in softly instead of snapping over the old one.
            NumberAnimation {
                id: lineFade
                target: marquee
                property: "opacity"
                from: 0
                to: 1
                duration: 180
                easing.type: Easing.OutQuad
            }

            SequentialAnimation {
                id: marqueeScroll
                loops: Animation.Infinite
                PauseAnimation { duration: 1500 }
                NumberAnimation {
                    target: compactTitle
                    property: "scrollX"
                    from: 0
                    to: -compactTitle.distance
                    // About 30 pixels a second, or 80 for a lyric line, which won't stay long.
                    duration: compactTitle.distance / (compactTitle.lyric ? 80 : 30) * 1000
                }
            }
        }

        Column {
            visible: island.mode === "peek"
            anchors.left: art.right
            anchors.leftMargin: 10
            anchors.right: peekPrevious.left
            anchors.rightMargin: 6
            anchors.verticalCenter: art.verticalCenter

            Text {
                objectName: "title"
                width: parent.width
                text: island.player ? island.player.track : ""
                color: palette.windowText
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                objectName: "artist"
                width: parent.width
                text: island.player ? island.player.artist : ""
                color: palette.placeholderText
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        ControlButton {
            id: peekPrevious
            objectName: "peekPrevious"
            visible: island.mode === "peek"
            enabled: island.player !== null && island.player.canGoPrevious !== false
            opacity: enabled ? 1 : 0.4
            anchors.right: peekPlayPause.left
            anchors.verticalCenter: parent.verticalCenter
            iconName: "media-skip-backward"
            onClicked: island.player.Previous()
        }

        ControlButton {
            id: peekPlayPause
            objectName: "peekPlayPause"
            visible: island.mode === "peek"
            anchors.right: peekNext.left
            anchors.verticalCenter: parent.verticalCenter
            iconName: island.playing ? "media-playback-pause" : "media-playback-start"
            onClicked: island.player.PlayPause()
        }

        ControlButton {
            id: peekNext
            objectName: "peekNext"
            visible: island.mode === "peek"
            enabled: island.player !== null && island.player.canGoNext !== false
            opacity: enabled ? 1 : 0.4
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            iconName: "media-skip-forward"
            onClicked: island.player.Next()
        }

        JobChip {
            anchors.right: musicBars.left
            anchors.rightMargin: 8
        }
    }

    Slide {
        shown: island.showTimer && !island.mini

        Kirigami.Icon {
            roundToIconSize: false
            id: timerIcon
            visible: island.mode !== "peek" || island.timerCount <= 1
            readonly property int side: island.mode === "peek" ? 24 : island.chipHeight
            x: island.mode === "peek" ? 16 : 10
            anchors.verticalCenter: parent.verticalCenter
            width: side
            height: side
            source: "chronometer"
            color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
            isMask: true
        }

        // Others going on besides the one shown.
        PillText {
            objectName: "timerMore"
            visible: island.mode === "compact" && island.timerCount > 1
            anchors.right: timerCountdown.left
            anchors.rightMargin: 6
            text: "+" + (island.timerCount - 1)
            color: palette.placeholderText
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        PillText {
            id: timerCountdown
            objectName: "timerText"
            visible: island.mode === "compact"
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            text: island.timerText
            color: island.timerTint
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        Column {
            visible: island.mode === "peek" && island.timerCount <= 1
            anchors.left: timerIcon.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: (island.timer && island.timer.name ? island.timer.name : "Timer") + (island.timerActive && island.timer.paused ? " paused" : "")
                color: palette.placeholderText
                font.pixelSize: 12
            }
            Text {
                objectName: "peekTimerText"
                text: island.timerText
                color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
                font.pixelSize: 15
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }

        ControlButton {
            objectName: "peekTimerToggle"
            visible: island.mode === "peek" && island.timerCount <= 1
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            iconName: island.timerActive && island.timer.running ? "media-playback-pause" : "media-playback-start"
            onClicked: island.timer.running ? island.timer.pause() : island.timer.resume()
        }

        JobChip {
            anchors.right: timerCountdown.left
            anchors.rightMargin: 8
        }

        // Several: a row each, like the jobs.
        Column {
            objectName: "timersList"
            visible: island.mode === "peek" && island.timerCount > 1
            anchors.fill: parent
            anchors.topMargin: 12
            anchors.leftMargin: 16
            anchors.rightMargin: 10
            Repeater {
                // Counted, not the list itself: a click would be lost if its button was made again.
                model: island.mode === "peek" && island.timers ? island.timerRows : 0
                delegate: Item {
                    id: timerRow
                    required property int index
                    readonly property var t: island.timers.timers[index] || null
                    readonly property color tint: t && t.pomodoro ? (t.phase === "work" ? "#ff6b5a" : "#30d158") : palette.windowText
                    objectName: "peekTimer-" + index
                    width: parent.width
                    height: 42
                    Kirigami.Icon {
                        id: timerRowIcon
                        y: 9
                        width: 22
                        height: 22
                        source: "chronometer"
                        color: timerRow.tint
                        isMask: true
                    }
                    Column {
                        anchors.left: timerRowIcon.right
                        anchors.leftMargin: 10
                        anchors.right: timerRowTime.left
                        anchors.rightMargin: 10
                        y: 3
                        spacing: 2
                        Text {
                            width: parent.width
                            text: timerRow.t ? timerRow.t.label : ""
                            color: palette.windowText
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: !timerRow.t ? "" : timerRow.t.paused ? "Paused" : "Ends at " + Qt.formatTime(new Date(timerRow.t.endMs), "HH:mm")
                            color: palette.placeholderText
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                    Text {
                        id: timerRowTime
                        objectName: "peekTimerTime-" + timerRow.index
                        anchors.right: timerRowToggle.left
                        anchors.rightMargin: 6
                        y: 9
                        text: !timerRow.t ? "" : L.countdownText(timerRow.t.paused ? timerRow.t.pausedRemainingMs : timerRow.t.remainingMs)
                        color: timerRow.t && timerRow.t.pomodoro ? timerRow.tint : palette.windowText
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                    ControlButton {
                        id: timerRowToggle
                        objectName: "peekTimerToggle-" + timerRow.index
                        anchors.right: parent.right
                        y: 4
                        iconName: timerRow.t && timerRow.t.running ? "media-playback-pause" : "media-playback-start"
                        onClicked: timerRow.t.running ? timerRow.t.pause() : timerRow.t.resume()
                    }
                }
            }
        }
    }

    Slide {
        shown: island.showJobs && !island.mini

        JobTile {
            id: jobsTile
            width: island.chipHeight
            visible: island.mode === "compact"
            x: 8
            anchors.verticalCenter: parent.verticalCenter
        }
        PillText {
            objectName: "jobsTitle"
            visible: island.mode === "compact"
            anchors.left: jobsTile.right
            anchors.leftMargin: 8
            anchors.right: jobsPercent.left
            anchors.rightMargin: 8
            text: island.jobs.count === 1 ? L.jobName(island.jobs.shown[0]) : island.jobs.count + " jobs"
            color: palette.windowText
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        PillText {
            id: jobsPercent
            objectName: "jobsPercent"
            visible: island.mode === "compact"
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            text: island.jobs.percent >= 0 ? island.jobs.percent + "%" : island.jobs.count === 1 ? L.jobProgress(island.jobs.shown[0]) : ""
            color: palette.placeholderText
            font.features: { "tnum": 1 }
        }
        // Combined progress along the bottom edge, when any has a percentage.
        Rectangle {
            visible: island.mode === "compact" && island.jobs.percent >= 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.bottomMargin: 1
            height: 2
            radius: 1
            color: palette.button
            Rectangle {
                objectName: "jobsLine"
                width: parent.width * island.jobs.percent / 100
                height: parent.height
                radius: 1
                color: palette.accent
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
        }

        Column {
            objectName: "jobsList"
            visible: island.mode === "peek"
            anchors.fill: parent
            anchors.topMargin: 12
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            Repeater {
                // Counted, not the list itself, which is new every second: a click would be lost
                // if its button was made again in the middle of it.
                model: island.mode === "peek" ? Math.min(island.jobs.shown.length, island.jobs.count > 4 ? 3 : 4) : 0
                delegate: Item {
                    id: row
                    required property int index
                    readonly property var modelData: island.jobs.shown[index] || ({})
                    readonly property var controls: island.jobControls[modelData.id] || ({})
                    width: parent.width
                    height: 42
                    JobTile { id: rowTile; y: 2; printing: row.modelData.title === "Printing" }
                    Column {
                        anchors.left: rowTile.right
                        anchors.leftMargin: 10
                        anchors.right: rowPercent.left
                        anchors.rightMargin: 10
                        spacing: 3
                        Text {
                            width: parent.width
                            text: L.jobName(row.modelData)
                            color: palette.windowText
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            readonly property string timeLeft: L.jobTimeLeft(row.modelData)
                            width: parent.width
                            text: island.jobs.count === 1 && row.modelData.totalBytes > 0
                                  ? L.formatSize(row.modelData.processedBytes || 0) + " of " + L.formatSize(row.modelData.totalBytes)
                                    + (row.modelData.speed > 0 ? " · " + L.formatSize(row.modelData.speed) + "/s" : "") + (timeLeft ? " · " + timeLeft + " left" : "")
                                  : L.jobVerb(row.modelData) + (timeLeft ? " · " + timeLeft + " left" : "")
                            color: palette.placeholderText
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            width: parent.width
                            height: 3
                            radius: 1.5
                            color: palette.button
                            visible: !row.modelData.indeterminate
                            Rectangle {
                                width: parent.width * (row.modelData.percent || 0) / 100
                                height: parent.height
                                radius: 1.5
                                color: palette.accent
                            }
                        }
                    }
                    Text {
                        id: rowPercent
                        anchors.right: rowControls.left
                        anchors.rightMargin: rowControls.width > 0 ? 8 : 0
                        y: 4
                        text: L.jobProgress(row.modelData)
                        color: palette.placeholderText
                        font.pixelSize: 12
                        font.features: { "tnum": 1 }
                    }
                    // Pause or resume, and cancel; only with the helper widget, and when the job allows it.
                    Row {
                        id: rowControls
                        anchors.right: parent.right
                        y: 0
                        ControlButton {
                            objectName: "jobPause" + row.index
                            visible: !!row.controls.canPause
                            iconSize: 14
                            iconName: row.controls.paused ? "media-playback-start" : "media-playback-pause"
                            onClicked: island.jobControlled(row.modelData.id, row.controls.paused ? "resume" : "pause")
                        }
                        ControlButton {
                            objectName: "jobCancel" + row.index
                            visible: !!row.controls.canCancel
                            iconSize: 14
                            iconName: "window-close-symbolic"
                            onClicked: island.jobControlled(row.modelData.id, "cancel")
                        }
                    }
                }
            }
            Text {
                objectName: "jobsMore"
                visible: island.jobs.count > 4
                height: 30
                verticalAlignment: Text.AlignVCenter
                leftPadding: 28
                text: "+" + (island.jobs.count - 3) + " more"
                color: palette.placeholderText
                font.pixelSize: 12
            }
        }
    }

    // The time on its way from the ultra-compact layout to the idle island (timeMove). Placed in the
    // island's parent, so the island moving as it grows doesn't move it too, but drawn in a box the
    // island's size and place: it never shows past the island's edges.
    property real flyerParentX: 0
    property real flyerParentY: 0
    Item {
        id: flyerClip
        parent: island.parent
        x: island.x
        y: island.y - island.liftY
        width: island.width
        height: island.height
        z: island.z + 1
        clip: true
    }
    ChipFace {
        objectName: "chipFlyer"
        parent: flyerClip
        visible: island.chipFlying
        x: island.chipFrom.x + (island.chipTargetX - island.chipFrom.x) * island.chipFlight - flyerClip.x
        y: island.chipFrom.y - flyerClip.y
    }
    Text {
        id: timeFlyer
        objectName: "timeFlyer"
        parent: flyerClip
        x: island.flyerParentX - flyerClip.x
        y: island.flyerParentY - flyerClip.y
        visible: island.timeMoving
        text: island.layoutGlance.time || island.miniClock
        // The island's own colour: in its parent, it would take the window's.
        color: island.palette.windowText
        font.pointSize: island.textPoints
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }

    // A picture of what was there, going up out of view as the island changes size (changeOverCheck),
    // where it was on the screen, and never past the island's edges.
    Item {
        anchors.fill: parent
        clip: true
        z: 1
        Image {
            id: changeGhost
            objectName: "changeGhost"
            visible: island.changePhase === "out" || island.changePhase === "outOfMini"
            cache: false
            x: island.ghostFromX - island.x
            // Out of the micro island to an override, its time shrinks and fades where it is; any
            // other way, what was there goes up.
            readonly property bool shrinks: island.changePhase === "outOfMini"
            y: shrinks ? 0 : -height * island.contentOut
            scale: shrinks ? 1 - 0.5 * island.contentOut : 1
            opacity: shrinks ? 1 - island.contentOut : 1
            smooth: shrinks
        }
    }

    // Out of the micro island to an override: the override as it's laid out, live, in two halves,
    // each with its edge of the island as it is at its new size, and each showing only on its own
    // side of where the time was, fading out on the way there: they come out from behind it as the
    // island grows, as the idle island's sides do.
    TimeSide {
        objectName: "outOfMiniLeft"
        visible: island.changePhase === "outOfMini"
        active: visible
        timeAt: "right"
        z: 1
        width: Math.max(0, Math.min(island.width, island.holeLeft))
        height: parent.height
        ShaderEffectSource {
            sourceItem: island.changePhase === "outOfMini" ? idleSlide : null
            hideSource: island.changePhase === "outOfMini"
            live: true
            sourceRect: Qt.rect(0, 0, island.width / 2, island.height)
            width: island.width / 2
            height: island.height
            x: -(island.size.w - island.width) / 2
        }
    }
    TimeSide {
        id: outOfMiniRight
        objectName: "outOfMiniRight"
        visible: island.changePhase === "outOfMini"
        active: visible
        timeAt: "left"
        z: 1
        x: Math.max(0, Math.min(island.width, island.holeRight))
        width: Math.max(0, island.width - x)
        height: parent.height
        ShaderEffectSource {
            sourceItem: island.changePhase === "outOfMini" ? idleSlide : null
            live: true
            sourceRect: Qt.rect(island.width / 2, 0, island.width / 2, island.height)
            width: island.width / 2
            height: island.height
            x: island.width / 2 + (island.size.w - island.width) / 2 - outOfMiniRight.x
        }
    }

    // Into the micro island from an override: the picture of it twice, what was left of the time
    // with the island's left edge and what was right of it with the right edge, each showing only
    // on its own side of the time and fading out on the way there, as the idle island's sides do.
    TimeSide {
        objectName: "intoMiniLeft"
        visible: island.changePhase === "intoMini"
        active: visible
        timeAt: "right"
        z: 1
        width: Math.max(0, island.miniLeftEdge)
        height: parent.height
        Image {
            source: changeGhost.source
            cache: false
            smooth: false
        }
    }
    TimeSide {
        id: intoMiniRight
        objectName: "intoMiniRight"
        visible: island.changePhase === "intoMini"
        active: visible
        timeAt: "left"
        z: 1
        x: Math.min(island.width, island.miniRightEdge)
        width: Math.max(0, island.width - x)
        height: parent.height
        Image {
            source: changeGhost.source
            cache: false
            smooth: false
            x: island.width - changeGhost.width - intoMiniRight.x
        }
    }

    // The ultra-compact layout: the time, and the mic and camera dots while they're in use.
    Slide {
        id: miniSlide
        objectName: "miniSlide"
        shown: island.shownMini
        slides: false
        forced: (island.changePhase === "out" || island.changePhase === "in" || island.changePhase === "intoMini") && island.arriving === "mini"
        rise: island.riseOf("mini")
        // Its time never shows past the island's edges.
        clip: true
        Row {
            id: miniRow
            anchors.horizontalCenter: parent.horizontalCenter
            y: island.miniPad.top
            height: island.chipHeight
            spacing: island.px(5)
            // The time, or an animation in its place, a little wider to have room to show. The time
            // still has its place in the middle of it: the moving time comes from there, and goes there.
            Item {
                objectName: "miniSlot"
                width: island.miniAnimated ? Math.max(miniTime.implicitWidth, Math.round(island.chipHeight * 2.5)) : miniTime.implicitWidth
                height: parent.height
                PillText {
                    id: miniTime
                    objectName: "miniTime"
                    x: (parent.width - implicitWidth) / 2
                    text: island.miniClock
                    color: palette.windowText
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                    opacity: island.timeMoving || island.miniAnimated ? 0 : 1
                }
                // It plays whenever it shows: the pointer never rests on the small island.
                IdleArt {
                    objectName: "miniArt"
                    anchors.fill: parent
                    visible: island.miniAnimated && island.miniShows.startsWith("builtin:")
                    name: visible ? island.miniShows.slice(8) : ""
                    playing: visible && island.mini && !island.userIdle
                    opacity: island.timeMoving ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }
                AnimatedImage {
                    objectName: "miniAnimation"
                    anchors.fill: parent
                    visible: island.miniAnimated && !island.miniShows.startsWith("builtin:")
                    fillMode: Image.PreserveAspectFit
                    source: visible ? island.miniShows : ""
                    playing: visible && island.mini && !island.userIdle
                    asynchronous: true
                    opacity: island.timeMoving ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }
            }
            Rectangle {
                objectName: "miniMic"
                visible: island.micApps.length > 0
                // Hidden until the time is in, but keeping their room: that's where the time lands.
                opacity: island.timeMoving ? 0 : 1
                anchors.verticalCenter: parent.verticalCenter
                width: island.fit(7)
                height: width
                radius: width / 2
                color: "#ff9f0a"
            }
            Rectangle {
                objectName: "miniCamera"
                visible: island.cameraApps.length > 0
                opacity: island.timeMoving ? 0 : 1
                anchors.verticalCenter: parent.verticalCenter
                width: island.fit(7)
                height: width
                radius: width / 2
                color: "#30d158"
            }
        }
    }

    Row {
        objectName: "dots"
        visible: island.activities.length > 1 && island.mode === "compact" && !island.mini
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        spacing: 4
        Repeater {
            model: island.activities.length
            delegate: Rectangle {
                id: dot
                required property int index
                width: 5
                height: 2
                radius: 1
                color: dot.index === island.current % island.activities.length ? palette.windowText : palette.mid
            }
        }
    }

    TourCard { island: island }


    PillMenu { island: island }

    // Not with the rest of the music, which fades in and out: it stays on the island's edge.
    PeekSeekBar {
        island: island
        visible: island.musicShown && island.mode === "peek" && island.player.length > 0
        ear: notch.ear
        topR: notch.topR
    }

    AlertView {
        alert: island.alert
        timeLeft: island.alertLeft
        ear: notch.ear
        topR: notch.topR
        shown: island.mode === "alert"
        onButtonClicked: key => {
            if (island.alert && island.alert.serverId > 0)
                island.notificationAction(island.alert.serverId, key, island.alert.desktopEntry || "", island.alert.origin || "")
            island.alert = null
        }
    }

    // Mic and camera dots, plus the shelf count; they sit at the right end of the closed pill. Like
    // the right section, they come out from behind the moving time.
    TimeSide {
        id: indicatorsClip
        active: island.timeLocked
        timeAt: "left"
        x: active ? Math.min(island.width, island.timeEdgeRight) : 0
        width: island.width - x
        height: island.height
        Row {
            id: indicators
            objectName: "indicators"
            visible: island.showIndicators && (island.mode === "idle" || island.mode === "compact") && (!island.mini || island.timeMoving)
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            HoverHandler { id: indicatorHover }
            QQC.ToolTip.visible: indicatorHover.hovered && L.privacyText(island.micApps, island.cameraApps) !== ""
            QQC.ToolTip.text: L.privacyText(island.micApps, island.cameraApps)
            QQC.ToolTip.delay: 300

            Row {
                visible: island.shelf.length > 0
                height: island.chipHeight
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Kirigami.Icon {
                    roundToIconSize: false
                    anchors.verticalCenter: parent.verticalCenter
                    width: island.chipHeight
                    height: width
                    source: "folder-download-symbolic"
                    color: palette.placeholderText
                    isMask: true
                }
                PillText {
                    objectName: "shelfCount"
                    text: island.shelf.length
                    color: palette.placeholderText
                    font.features: { "tnum": 1 }
                }
            }
            Rectangle {
                objectName: "micDot"
                visible: island.micApps.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: island.fit(7)
                height: width
                radius: width / 2
                color: "#ff9f0a"
            }
            Rectangle {
                objectName: "cameraDot"
                visible: island.cameraApps.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: island.fit(7)
                height: width
                radius: width / 2
                color: "#30d158"
            }
        }
    }

    DropArea {
        anchors.fill: parent
        onEntered: drag => drag.accepted = drag.hasUrls && !island.open
        onDropped: drop => island.addToShelf(drop.urls.map(u => String(u)))
    }

    // Opening from the music turn: the pill's cover flies to its place in the panel while the
    // island grows.
    property bool animateOpen: true
    CoverFlyer {
        id: flyer
        island: island
    }
    function landCover() { flyer.land() }
    property bool musicWasShown: false
    onMusicShownChanged: if (musicShown) musicWasShown = true
    function flyCoverIn() {
        if (!animateOpen || !musicWasShown || !panelLoader.item || !island.parent)
            return
        const target = panelLoader.item.coverTarget()
        if (target)
            flyer.fly(art, target, panelLoader.item)
    }

    // The open panel, laid out for the island as it is. While the island grows to fit it, whatever
    // doesn't fit yet is cut off at its edges instead of reaching past them.
    Item {
        objectName: "panelClip"
        anchors.fill: parent
        clip: island.open && (island.height < island.size.h - 0.5 || island.width < island.size.w - 0.5)
        Loader {
            id: panelLoader
            active: island.open
            onLoaded: {
                island.panelReady()
                island.flyCoverIn()
            }
            focus: true
            anchors.fill: parent
            anchors.margins: 18
            anchors.topMargin: 14
            sourceComponent: HomePanel {
                tab: island.requestedTab || island.firstPage
                songClock: island.songClock
                onCloseRequested: island.open = false
                showJoin: island.glances.meetings !== false
                onLinkRequested: url => {
                    island.open = false
                    island.linkRequested(url)
                }
                shelf: island.shelf
                onShelfChanged: island.shelf = shelf
                links: island.links
                colors: island.colors
                onColorPickRequested: {
                    island.open = false
                    island.colorPickRequested()
                }
                onCopyRequested: text => island.copyRequested(text)
                clipboard: island.clipboard
                notes: island.notes
                todos: island.todos
                updates: island.updates
                updatePackages: island.updatePackages
                aurUpdates: island.aurUpdates
                aurPackages: island.aurPackages
                aurHelper: island.aurHelper
                btDevices: island.btDevices
                bluetooth: island.bluetooth
                onUpgradeRequested: {
                    island.open = false
                    island.upgradeRequested()
                }
                onAurUpgradeRequested: {
                    island.open = false
                    island.aurUpgradeRequested()
                }
                updater: island.updater
                onIslandUpgradeRequested: {
                    island.open = false
                    island.islandUpgradeRequested()
                }
                lyrics: island.lyrics
                holidays: island.holidays
                observances: island.observances
                history: island.history
                newNotifications: island.newNotifications
                onNotificationsLeft: island.notificationsLeft()
                liveNotes: island.liveNotes
                noteSession: island.noteSession
                noteSettings: island.noteSettings
                noteRules: island.noteRules
                onNoteAppRuleToggled: (row, option, on) => island.noteAppRuleToggled(row, option, on)
                onNoteTitleRuleToggled: (row, option, on) => island.noteTitleRuleToggled(row, option, on)
                onNoteSoundRequested: (service, event) => island.noteSoundRequested(service, event)
                onNoteConfigured: row => island.noteConfigured(row)
                onNoteActivated: hostId => {
                    island.open = false
                    island.noteActivated(hostId)
                }
                onNoteActionClicked: (hostId, key) => island.noteActionClicked(hostId, key)
                onNoteReplied: (hostId, text) => island.noteReplied(hostId, text)
                onNoteClosed: hostId => island.noteClosed(hostId)
                onNotificationClicked: (entry, origin) => {
                    island.open = false
                    island.notificationClicked(entry, origin)
                }
                pageLayout: island.pageLayout
                pagesOff: island.pagesOff
                recentPages: island.recentPages
                onPagesUsed: recent => {
                    island.recentPages = recent
                    island.pagesUsed(recent)
                }
                player: island.player
                playerChoices: island.playerChoices
                onPlayerPicked: p => island.playerPicked(p)
                artUrl: island.artUrl
                siteIcon: island.siteIcon
                musicTint: island.coverTinted ? island.coverTint : palette.brightText
                accentTint: island.musicTint
                timer: island.timer
                timers: island.timers
                weather: island.weather
                calendar: island.calendar
                showQuickButtons: island.systemControls
                quickHidden: island.quickHidden
                quickOrder: island.quickOrder
                showTime: island.panelTime
                showDate: island.panelDate
                sound: island.sound
                onSettingsRequested: {
                    island.open = false
                    island.settingsRequested()
                }
            }
        }
    }
}
