import QtQuick
import "logic.js" as L

// The notifications on screen: up to three side by side, in the middle. A new one goes on the right
// and the others move over, so they stay centred together; the rest wait for room. What to do about
// them goes out as signals, with the notification's id.
Item {
    id: stack

    property bool pill: false
    property int earSize: 8
    property color fill: palette.window
    property color edge: "transparent"
    // The closed island, which the first one grows out of.
    property size home: Qt.size(180, 32)
    property int usualTime: 5000
    property bool showTimeLeft: true
    // Out of the way, as while the panel is open. Their times wait, and new ones are kept for later.
    property bool away: false
    // For each card's gear: KDE's settings (AppNotifySettings) and the island's rules for titles.
    property var appSettings: null
    property var noteRules: ({})

    // What's known about each, by id. Replaced as a whole on changes, so bindings follow.
    property var notes: ({})
    // The ones with a place, from the left, and the ones waiting for one.
    property var order: []
    property var waiting: []

    // The floating look follows the island's morph.
    property real pillAmount: pill ? 1 : 0
    Behavior on pillAmount { NumberAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    readonly property real ear: earSize * Math.max(0, 1 - 2 * pillAmount)
    readonly property real topRadius: 22 * Math.max(0, 2 * pillAmount - 1)
    readonly property real gap: 8 + 2 * earSize
    readonly property real room: Math.max(0, width - 2 * (8 + earSize))
    readonly property int limit: L.cardsThatFit(room, gap)
    readonly property real cardWidth: L.cardWidth(order.length, room, gap)

    readonly property int count: away ? 0 : order.length
    // Where the lowest one ends, for what goes below them.
    property real lowest: 0
    // One of them can be typed in, or should be in front of a full-screen app.
    readonly property bool wantsKeyboard: !away && order.some(id => notes[id] && notes[id].hasReply)
    readonly property bool front: !away && order.some(id => notes[id] && notes[id].front)
    property bool replying: false

    signal clicked(string id)
    signal actionClicked(string id, string key)
    signal replied(string id, string text)
    signal closed(string id)
    // Scrolled or swiped away: read up, unread down.
    signal swiped(string id, bool read)
    signal configured(string id)
    // Clicked open to its whole text.
    signal expanded(string id)
    // A switch in a card's gear menu, for the notification's app or its title.
    signal appRuleToggled(var note, string option, bool on)
    signal titleRuleToggled(var note, string option, bool on)
    signal timedOut(string id)
    signal linkRequested(string url)
    signal moreRequested()
    // Where they are has changed: see shapes().
    signal moved()

    function add(note) {
        if (notes[note.id] && (order.includes(note.id) || waiting.includes(note.id)))
            return update(note)
        // The same id again while the old one is still folding away.
        dropRow(note.id)
        set(note.id, note)
        if (order.length < limit)
            place(note.id)
        else
            waiting = waiting.concat([note.id])
    }
    function update(note) {
        if (!order.includes(note.id) && !waiting.includes(note.id))
            return
        set(note.id, note)
        const card = cardOf(note.id)
        if (card)
            card.startTime()
    }
    function remove(id) {
        if (rulesMenu.opened && rulesMenu.note.id === id)
            rulesMenu.close()
        waiting = waiting.filter(w => w !== id)
        if (!order.includes(id))
            return
        order = order.filter(o => o !== id)
        for (let i = 0; i < rows.count; ++i)
            if (rows.get(i).noteId === id)
                rows.setProperty(i, "leaving", true)
        fillRoom()
    }
    function clear() { for (const id of order.concat(waiting)) remove(id) }

    // The cards' rectangles for clicks and blur.
    function shapes() {
        const out = []
        for (let i = 0; i < cards.count && !away; ++i) {
            const card = cards.itemAt(i)
            if (card && card.height > 0.5)
                out.push({ rect: Qt.rect(stack.x + card.x, stack.y + card.y, card.width, card.height), radius: Math.min(card.radius, card.height / 2) })
        }
        if (!away && more.visible)
            out.push({ rect: Qt.rect(stack.x + more.x, stack.y + more.y, more.width, more.height), radius: more.radius })
        if (!away && rulesMenu.opened) {
            const a = rulesMenu.area
            out.push({ rect: Qt.rect(stack.x + a.x, stack.y + a.y, a.width, a.height), radius: rulesMenu.radius })
        }
        return out
    }
    function cardOf(id) {
        for (let i = 0; i < cards.count; ++i)
            if (cards.itemAt(i) && cards.itemAt(i).noteId === id)
                return cards.itemAt(i)
        return null
    }

    function set(id, note) {
        const next = Object.assign({}, notes)
        if (note)
            next[id] = note
        else
            delete next[id]
        notes = next
    }
    function place(id) {
        order = order.concat([id])
        rows.append({ noteId: id, leaving: false })
    }
    function fillRoom() {
        while (waiting.length > 0 && order.length < limit) {
            const id = waiting[0]
            waiting = waiting.slice(1)
            place(id)
        }
    }
    function dropRow(id) {
        for (let i = rows.count - 1; i >= 0; --i)
            if (rows.get(i).noteId === id)
                rows.remove(i)
    }
    // Ones that have folded away. They're dropped a moment later, as this is called from inside the
    // card that goes; and from a list, as callLater() only runs once for several calls.
    property var gone: []
    function folded(id) {
        gone.push(id)
        Qt.callLater(sweep)
    }
    function sweep() {
        const ids = gone
        gone = []
        for (const id of ids) {
            // Unless it has come back since.
            if (order.includes(id) || waiting.includes(id))
                continue
            dropRow(id)
            set(id, null)
        }
        measure()
    }
    function measure() {
        let low = 0, typing = false
        for (let i = 0; i < cards.count; ++i) {
            const card = cards.itemAt(i)
            if (!card || card.leaving)
                continue
            low = Math.max(low, card.y + card.fullHeight)
            typing = typing || card.replying
        }
        lowest = low
        replying = typing && !away
        moved()
    }
    onLimitChanged: fillRoom()
    onOrderChanged: Qt.callLater(measure)
    onAwayChanged: Qt.callLater(measure)

    opacity: away ? 0 : 1
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 120 } }

    ListModel { id: rows }
    Repeater {
        id: cards
        model: rows
        delegate: NotificationCard {
            id: card
            required property string noteId
            required property bool leaving
            required property int index
            readonly property int spot: stack.order.indexOf(noteId)
            objectName: "card-" + noteId
            // The middle of its place. One that's leaving keeps the last it had.
            property real middle: 0
            readonly property real target: spot >= 0 ? stack.width / 2 + L.cardMiddle(spot, stack.order.length, stack.cardWidth, stack.gap) : NaN
            // New ones start where they belong; only then do they move over.
            property bool settled: false
            onTargetChanged: if (!isNaN(target)) middle = target
            Behavior on middle {
                enabled: card.settled
                NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
            }

            x: middle - width / 2
            y: 6 * stack.pillAmount
            z: hovered ? 1 : 0
            note: stack.notes[noteId] || note
            fullWidth: stack.cardWidth
            Behavior on fullWidth {
                enabled: card.settled
                NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
            }
            fill: stack.fill
            edge: stack.edge
            ear: stack.ear
            topRadius: stack.topRadius
            usualTime: stack.usualTime
            showTimeLeft: stack.showTimeLeft
            rulesOpen: rulesMenu.opened && rulesMenu.note.id === noteId
            onHoveredChanged: {
                if (hovered)
                    stack.hoveredId = noteId
                else if (stack.hoveredId === noteId)
                    stack.hoveredId = ""
            }
            // Under the card, at its gear.
            onRulesRequested: gear => rulesMenu.toggle(stack.notes[noteId] || note, gear, card.y + card.height + 6)
            paused: stack.away || leaving
            enabled: !leaving

            grow: 0
            Component.onCompleted: {
                // The first one takes over from the closed island.
                if (stack.order.length === 1)
                    from = stack.home
                if (!isNaN(target))
                    middle = target
                settled = true
                startTime()
                growing.to = 1
                growing.restart()
            }
            onLeavingChanged: {
                if (!leaving)
                    return
                from = Qt.size(fullWidth * 0.4, 0)
                growing.to = 0
                growing.restart()
            }
            NumberAnimation {
                id: growing
                target: card
                property: "grow"
                duration: to > 0 ? 320 : 220
                easing.type: to > 0 ? Easing.OutCubic : Easing.InCubic
                onFinished: {
                    if (card.leaving)
                        stack.folded(card.noteId)
                }
            }

            onXChanged: stack.moved()
            onYChanged: stack.moved()
            onWidthChanged: stack.moved()
            onHeightChanged: stack.moved()
            onFullHeightChanged: Qt.callLater(stack.measure)
            onReplyingChanged: Qt.callLater(stack.measure)

            onClicked: stack.clicked(noteId)
            onActionClicked: key => stack.actionClicked(noteId, key)
            onReplied: text => stack.replied(noteId, text)
            onCloseRequested: stack.closed(noteId)
            onSwipedAway: read => stack.swiped(noteId, read)
            onConfigureRequested: stack.configured(noteId)
            onExpandedByClick: stack.expanded(noteId)
            onLinkRequested: url => stack.linkRequested(url)
            onTimedOut: stack.timedOut(noteId)
        }
    }

    // The card the pointer is on, which keeps its gear menu open.
    property string hoveredId: ""
    // A card's gear menu. Nothing else here takes a press, so it goes once the pointer has left it and its card.
    NotificationRulesMenu {
        id: rulesMenu
        bounds: stack
        appSettings: stack.appSettings
        noteRules: stack.noteRules
        leaveTime: 900
        keptBy: opened && stack.hoveredId === note.id
        onAppToggled: (n, option, on) => stack.appRuleToggled(n, option, on)
        onTitleToggled: (n, option, on) => stack.titleRuleToggled(n, option, on)
        onSettingsRequested: n => stack.configured(n.id)
        onAreaChanged: stack.moved()
    }

    // How many are waiting for room, under the last one.
    Rectangle {
        id: more
        objectName: "moreChip"
        readonly property real edgeRight: stack.width / 2 + L.cardMiddle(stack.order.length - 1, stack.order.length, stack.cardWidth, stack.gap) + stack.cardWidth / 2
        visible: opacity > 0
        opacity: stack.waiting.length > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        x: edgeRight - width
        y: stack.lowest + 6
        width: moreText.implicitWidth + 20
        height: 24
        radius: 12
        color: stack.fill
        border.color: stack.edge
        onVisibleChanged: stack.moved()
        onYChanged: stack.moved()
        Text {
            id: moreText
            objectName: "moreText"
            anchors.centerIn: parent
            text: "+" + stack.waiting.length
            color: palette.windowText
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        MouseArea {
            objectName: "moreArea"
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: stack.moreRequested()
        }
    }
}
