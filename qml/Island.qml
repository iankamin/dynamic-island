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
    property var timer: null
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
    readonly property var goingOn: activityPills ? L.activities(player !== null && pills.music !== false, timerActive && pills.timer !== false, jobs.count > 0 && pills.jobs !== false)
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
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: updateCountText.implicitWidth
        height: island.chipHeight
        PillText {
            id: updateCountText
            objectName: updateCount.name
            text: updateCount.count || (island.previewGlances ? "0" : "")
            color: palette.windowText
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
        const shifted = w === sizes.idle.w && (activityPills || activities.length === 0) ? idleShift : 0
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
    readonly property bool hiddenByWindow: dodging && !revealed && !lingering && !showingSwitch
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
    // Within 20 px of it counts.
    readonly property bool miniPointedAt: mini && !pointerAtEdge && L.pointIn(pointer, Qt.rect(x, y, width, height), 20)
    // Once it has gone up, it stays away while the pointer is anywhere in a wider zone around it:
    // miniZoneMargin further out in every direction. It comes back when the pointer leaves the
    // zone, or touches the screen edge, which brings the island out after the wait too. KWin's
    // script (dodge.js, POINTER_BAND) follows the pointer deep enough for it.
    readonly property real miniZoneMargin: 60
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
    // Into the ultra-compact layout, or out of it.
    property bool timeShrinking: false
    property point timeFrom: Qt.point(0, 0)
    // Where the time is in its row, which goes along with it.
    property point timeInRow: Qt.point(0, 0)
    // The sides keep to their side of the time while it moves, and while the small layout shows
    // (the idle island fades out after the time has arrived).
    readonly property bool timeLocked: timeMoving || mini
    // Where the moving time is, in the island, and where the sides stop beside what goes along with
    // it. They fade out on the way there (TimeSide), so half of something never reads as part of the time.
    readonly property real flyerX: timeFlyer.x - x
    readonly property real timeEdgeLeft: timeSection === "center" ? centerClip.x + glanceRow.x : flyerX
    readonly property real timeEdgeRight: timeSection === "center" ? centerClip.x + glanceRow.x + glanceRow.width : flyerX + timeFlyer.width
    onMiniChanged: {
        // Turning back on the way, it goes back from where it is.
        const from = timeMoving ? Qt.point(timeFlyer.x, timeFlyer.y) : null
        timeMover.stop()
        timeMove = 1
        if (mode !== "idle" || timeSection === "" || !idleTime || !parent)
            return
        if (from) {
            timeFrom = from
        } else if (mini) {
            // Only from the idle island as it was showing, not from folded away.
            if (height < barHeight / 2)
                return
            timeFrom = idleTime.mapToItem(parent, 0, 0)
        } else {
            timeFrom = miniTime.mapToItem(parent, 0, 0)
        }
        timeShrinking = mini
        timeInRow = idleTime.mapToItem(timeSection === "left" ? leftRow : timeSection === "right" ? rightRow : glanceRow, 0, 0)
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
        timeFlyer.x = timeFrom.x + (to.x - timeFrom.x) * timeMove
        timeFlyer.y = timeFrom.y + (to.y - timeFrom.y) * timeMove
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
        running: island.revealed && !island.hovered && !island.pointerAtEdge && island.closedMode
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
    signal upgradeRequested()
    signal aurUpgradeRequested()
    // A file URL, or "builtin:<name>" for one of IdleArt's animations.
    property string idleAnimation: "builtin:aurora"
    property bool animateOnHoverOnly: true
    // Nobody is using the computer, so nobody is watching the animation.
    property bool userIdle: false
    property int glanceTick: 0
    readonly property var glance: {
        // Read only so refreshGlance() re-evaluates this binding.
        glanceTick
        const next = calendar && calendar.upNext ? calendar.upNext(1) : []
        return L.idleGlance({
            now: now(), show: glances, preview: previewGlances, event: next.length ? next[0] : null,
            battery: battery, charging: charging, batteryState: batteryState, batteryMinutes: batteryMinutes,
            activityChanged: activityFlash, desktopChanged: desktopFlash,
            temperature: weather ? weather.temperature : NaN, updates: updates, aurUpdates: aurUpdates, devices: btDevices,
            todo: todos && todos.nextOpen && todos.nextOpen.id ? todos.nextOpen : null,
            activity: kdeActivity, desktops: pagerDesktops, volumes: volumeOutputs
        })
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
            if (timer)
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
    readonly property var liveGlances: (activityPills ? goingOn : []).concat(glancesShown && newNotifications > 0 && glances.notifications !== false ? ["notifications"] : [])
    // What shows in each section, in order: those, and the rest on the clock glance.
    // Each one that's on, for a preview.
    readonly property var enabledGlances: L.GLANCES.map(g => g.key).filter(k => L.PILLS.includes(k) ? activityPills && pills[k] !== false
                                                                               : k === "notifications" ? glances.notifications !== false : !!glances[k])
    readonly property var shownGlances: previewGlances ? L.previewGlances(placedGlances, enabledGlances)
                                                       : L.shownGlances(placedGlances, glance, liveGlances, glancesShown)
    // An override glance in the middle, which everything but the pills gives way to.
    readonly property bool showsOverride: glancesShown && !["clock", "none", "activity", "desktopSwitch"].includes(glance.kind)
    // Just after switching Activity: the desktops at the left, if there's more than one, and the Activity at the right.
    readonly property bool showsActivityFlash: glancesShown && glance.kind === "activity"
    // Just after switching virtual desktop, without the pager among the glances: the desktops alone, in the middle.
    readonly property bool showsDesktopSwitch: glancesShown && glance.kind === "desktopSwitch"
    // An override glance's usual width, ends included.
    readonly property real idleBase: !showsOverride ? idleWidth
                    : glance.kind === "event" ? Math.max(idleWidth, px(glance.link ? 290 : 230))
                    : glance.kind === "todo" ? Math.max(idleWidth, px(250))
                    : glance.kind === "deviceLow" ? Math.max(idleWidth, px(230))
                    : glance.kind === "batteryLow" ? Math.max(idleWidth, px(150))
                    : glance.kind === "batteryCharging" ? Math.max(idleWidth, px(230))
                    : glance.kind === "batteryPlugged" ? Math.max(idleWidth, px(180))
                    // Each output's room, the gaps between them and the ends.
                    : glance.kind === "volumes" ? Math.max(idleWidth, 24 + glance.count * Math.ceil(L.VOLUME_WIDTH * closedScale)
                                                                      + (glance.count - 1) * Math.ceil(L.VOLUME_GAP * closedScale))
                    : idleWidth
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
    // How far right of the middle of the screen its own middle is (Main.qml puts it there). It
    // changes just as the width does, so that only the edges that should move do.
    property real shift: mode === "idle" && !mini ? idleShift : 0
    Behavior on shift { NumberAnimation { duration: island.tucked ? 260 : 350; easing.type: island.tucked ? Easing.InCubic : Easing.OutBack; easing.overshoot: 1.2 } }
    // The middle of the screen, in the island's coordinates. Main.qml works it out from where the
    // island is, as that's rounded to whole pixels: what's kept there would shake as the width changes.
    property real screenMiddle: width / 2 - shift
    // Where the middle starts. In the middle of the screen, or of the island as far as the ends
    // leave room; an override glance or an animation is in the middle of the room between them.
    readonly property real idleMiddleX: centring !== "island" ? screenMiddle - middleWidth / 2
                                      : showsOverride || !glancesShown ? idleEnds.left + (width - idleEnds.left - idleEnds.right - middleWidth) / 2
                                      : L.middleX(width, middleWidth, idleEnds.left, idleEnds.right)
    readonly property var sizes: ({
        idle: { w: centring === "middle" ? idleSides.left + idleSides.right
                 : centring === "both" ? 2 * Math.max(idleSides.left, idleSides.right)
                 : Math.max(idleWidth, L.idleRoom(middleWidth, idleEnds, endGap, leftRow.implicitWidth > 0 && rightRow.implicitWidth > 0)),
                h: barHeight, r: cornerRadius },
        compact: { w: compactPillWidth + indicatorWidth, h: barHeight, r: cornerRadius },
        // As little room around the time as still looks like the island, with its corners.
        mini: { w: Math.ceil(miniRow.implicitWidth) + 2 * miniPad.x, h: chipHeight + miniPad.top + miniPad.bottom,
                r: Math.min(cornerRadius, (chipHeight + miniPad.top + miniPad.bottom) / 2) },
        // Music is wider for its previous / play-pause / next buttons.
        peek: { w: Math.max(2 * peekReach, activity === "jobs" ? (Object.keys(jobControls).length > 0 ? 420 : 360) : activity === "music" ? 390 : 330),
                h: activity === "jobs" ? 22 + jobRows * 42 : 60, r: 20 },
        // 14 + 18: panelLoader's top and bottom margins.
        tour: { w: 420, h: 116, r: 26 },
        menu: { w: 290, h: 16 + menuRows.length * 36, r: 22 },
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
    Behavior on lift { NumberAnimation { duration: 260; easing.type: Easing.InOutCubic } }
    // How far up it is, as drawn: past the screen's top edge when it's all the way up.
    readonly property real liftY: lift * (y + height + 8)
    transform: Translate { y: -island.liftY }
    // Brought out at the edge over the notifications' popups, in their place: Main.qml puts it in front of them.
    readonly property bool overNotifications: displaced && revealed && closedMode
    // A closing alert can be gone before the mode changes; the size is worked out again when it does.
    readonly property var size: mode === "alert" ? (alert !== null ? L.alertSize(alert.kind, barHeight, cornerRadius, alert) : sizes.idle)
                              : tucked ? { w: sliverWidth, h: 0, r: 6 }
                              : mini ? sizes.mini
                              : sizes[mode]
    // In front of the full-screen app while it has something to show, until it has folded away,
    // and while the edge glows to bring it out.
    readonly property bool wantsFront: coveredByFullScreen && (open || alert !== null || height > 0.5 || edgeGlow)
    // Where the island is drawn in its parent, and its outline there, for the blur behind it (InputRegion).
    readonly property rect shapeRect: Qt.rect(x, y - liftY, width, height)
    readonly property var outline: ({ rect: shapeRect, radius: notch.r, ear: notch.ear, topR: notch.topR })
    // Where it takes clicks; the window's input region must track position too, not just size.
    // None as the ultra-compact layout (a mask can't be empty, so a pixel at its corner, as folded away).
    readonly property rect inputRect: mini ? Qt.rect(x, y - liftY, 0, 0) : shapeRect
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
            duration: island.showsLyricLine ? 240 : (island.tucked ? 260 : 350)
            easing.type: island.showsLyricLine ? Easing.OutCubic : (island.tucked ? Easing.InCubic : Easing.OutBack)
            easing.overshoot: 1.2
        }
    }
    Behavior on height { NumberAnimation { duration: island.tucked ? 260 : 350; easing.type: island.tucked ? Easing.InCubic : Easing.OutBack; easing.overshoot: 1.2 } }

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

    HoverHandler { id: hover }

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
            if (island.open) {
                wheel.accepted = false
                return
            }
            // Up and down: volume, or minutes on the timer's turn. Sideways: switch turns.
            if (Math.abs(wheel.angleDelta.y) > Math.abs(wheel.angleDelta.x)) {
                const v = L.wheelSteps(island.verticalAccum, L.scrollAmount(wheel.angleDelta.y, wheel.inverted))
                island.verticalAccum = v.accum
                if (v.steps === 0)
                    return
                if (island.activity === "timer" && island.timerActive && (island.mode === "compact" || island.mode === "peek")) {
                    const t = island.timer
                    const add = L.timerStepMinutes(t.paused ? t.pausedRemainingMs : t.remainingMs, v.steps)
                    if (add !== 0)
                        t.addMinutes(add)
                } else if (island.mode !== "idle" || island.idleScroll) {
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
        objectName: "idleSlide"
        shown: island.mode === "idle" && (!island.mini || island.timeMoving)
        // To and from the ultra-compact layout its sides come out from behind the time, and go back
        // behind it, in full view: no fading or sliding in. What goes along with the time stays
        // within the island.
        slides: !island.mini && !island.timeMoving && !island.menuShape
        forced: island.mode === "idle" && island.timeMoving
        drop: island.menuShape ? (island.height - island.barHeight) / 2 : 0
        fadeOut: island.menuShape ? 260 : 90
        clip: island.timeLocked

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
                    visible: island.showsActivityFlash && !!island.glance.showDesktops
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
                readonly property string kind: island.showsOverride ? island.glance.kind : ""
                readonly property color tint: kind === "event" ? palette.accent : kind === "batteryLow" || kind === "deviceLow" ? "#ff6b6b"
                                            : kind === "batteryCharging" ? "#4ade80" : palette.windowText

                // The next task: tick the circle to mark it done.
                Rectangle {
                    objectName: "glanceTodoCheck"
                    visible: parent.kind === "todo"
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
                        onClicked: island.todoDone(island.glance.id)
                    }
                }
                Kirigami.Icon {
                    roundToIconSize: false
                    objectName: "glanceIcon"
                    visible: parent.kind !== "" && parent.kind !== "todo" && parent.kind !== "volumes"
                    anchors.verticalCenter: parent.verticalCenter
                    width: island.chipHeight
                    height: island.chipHeight
                    source: parent.kind === "event" ? "view-calendar" : island.glance.icon || "battery-010"
                    color: parent.tint
                    isMask: true
                }
                PillText {
                    objectName: "glanceTitle"
                    visible: parent.kind !== "" && parent.kind !== "volumes"
                    width: Math.min(implicitWidth, island.idleBase - island.px(110) - (glanceJoin.wanted ? glanceJoin.width + parent.spacing : 0))
                    text: island.glance.title || ""
                    color: parent.kind === "batteryLow" || parent.kind === "deviceLow" ? "#ff8a8a" : palette.windowText
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                    elide: Text.ElideRight
                }
                PillText {
                    objectName: "glanceDetail"
                    visible: parent.kind !== "" && parent.kind !== "volumes"
                    text: island.glance.detail || ""
                    color: palette.placeholderText
                }
                Rectangle {
                    id: glanceJoin
                    objectName: "glanceJoin"
                    readonly property bool wanted: parent.kind === "event" && !!island.glance.link && island.glances.meetings !== false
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
                        onClicked: island.linkRequested(island.glance.link)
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
                    height: island.chipHeight
                    spacing: island.px(7)
                    Repeater {
                        model: island.placedGlances.center
                        delegate: GlanceSlot {}
                    }
                }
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
                            text: island.glance.title || ""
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
                        text: island.glance.time || ""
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
                        visible: island.glance.updates > 0 || island.previewGlances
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
                        visible: island.glance.updates > 0 || island.previewGlances
                        count: island.glance.updates || 0
                    }
                    // AUR updates: a "!" in a circle, then how many.
                    Rectangle {
                        objectName: "glanceAurIcon"
                        visible: island.glance.aurUpdates > 0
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
                        visible: island.glance.aurUpdates > 0
                        count: island.glance.aurUpdates || 0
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
                            text: (island.jobs.count > 1 ? island.jobs.count + " · " : "") + island.jobs.percent + "%"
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
                    Rectangle {
                        id: historyChip
                        objectName: "historyChip"
                        anchors.verticalCenter: parent.verticalCenter
                        width: historyRow.implicitWidth + 12
                        height: island.chipHeight
                        radius: height / 2
                        color: historyArea.containsMouse ? "#4a3815" : "#33270f"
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
                        Row {
                            id: historyRow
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
                            visible: !!island.glance.lowBattery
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
        width: 18
        height: width
        radius: width / 3
        color: island.jobTile
        Kirigami.Icon {
            roundToIconSize: false
            anchors.centerIn: parent
            width: parent.width * 2 / 3
            height: width
            source: "download-symbolic"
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
                text: (island.jobs.count > 1 ? island.jobs.count + " · " : "") + island.jobs.percent + "%"
                color: island.jobInk
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }


    // Where a section makes one of its glances; it only takes room while the glance shows.
    component GlanceSlot: Loader {
        required property string modelData
        visible: item !== null && item.at >= 0
        sourceComponent: island.glanceComponents[modelData] || null
    }

    // One glance (L.GLANCES). It shows while it has something to (shownGlances), with a thin line
    // before it when the glance to its left needs one (L.glanceDivider).
    // One side of the time while it moves to or from the ultra-compact layout: what's in it shows
    // only up to the time, on its timeAt side, and fades out on the way there, faster and faster
    // the nearer it gets. A real fade, so a see-through, blurred island shows behind it as ever.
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
        HoverHandler {
            id: pillHover
            cursorShape: Qt.PointingHandCursor
            onHoveredChanged: island.pointAt(activityPill.name, hovered, activityPill)
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: island.chipHeight
            radius: height / 2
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
            readonly property int side: island.mode === "peek" ? 24 : island.chipHeight
            x: island.mode === "peek" ? 16 : 10
            anchors.verticalCenter: parent.verticalCenter
            width: side
            height: side
            source: "chronometer"
            color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
            isMask: true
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
            visible: island.mode === "peek"
            anchors.left: timerIcon.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: island.timerActive && island.timer.paused ? "Timer paused" : "Timer"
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
            visible: island.mode === "peek"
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
            text: island.jobs.percent + "%"
            color: palette.placeholderText
            font.features: { "tnum": 1 }
        }
        // Combined progress along the bottom edge.
        Rectangle {
            visible: island.mode === "compact"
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
                    JobTile { id: rowTile; y: 2 }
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
                        text: (row.modelData.percent || 0) + "%"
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

    // The time on its way from the ultra-compact layout to the idle island (timeMove). In the
    // island's parent, so the island moving as it grows doesn't move it too.
    Text {
        id: timeFlyer
        objectName: "timeFlyer"
        parent: island.parent
        visible: island.timeMoving
        z: island.z + 1
        text: island.glance.time || island.miniClock
        // The island's own colour: in its parent, it would take the window's.
        color: island.palette.windowText
        font.pointSize: island.textPoints
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }

    // The ultra-compact layout: the time, and the mic and camera dots while they're in use.
    Slide {
        objectName: "miniSlide"
        shown: island.mini
        slides: false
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
                onUpgradeRequested: {
                    island.open = false
                    island.upgradeRequested()
                }
                onAurUpgradeRequested: {
                    island.open = false
                    island.aurUpgradeRequested()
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
