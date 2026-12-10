import QtQuick
import "logic.js" as L

// The home page's timers: a time to set up another with, a play button beside it, then a row for
// each going on (its name, what's left, pause, +1 and remove), then presets that start one.
Column {
    id: card

    // TimersModel.
    property var timers
    // A time typed or scrolled on the numbers, for the play button.
    property real setMs: 0
    readonly property bool wantsKeyboard: digits.hovered || digits.editing || rowsWantKeyboard
    readonly property bool rowsWantKeyboard: {
        for (const row of rows.children)
            if (row.wantsKeyboard)
                return true
        return false
    }

    spacing: 8

    Text {
        text: "TIMERS"
        color: palette.placeholderText
        font.pixelSize: 12
        font.weight: Font.DemiBold
        font.letterSpacing: 0.6
    }

    // The time to set up another with, and the play button to the right of it, off at 0.
    Item {
        width: parent.width
        height: digits.height
        // Click a number to type it, or scroll over it.
        TimeDigits {
            id: digits
            objectName: "cardDigits"
            anchors.verticalCenter: parent.verticalCenter
            transformOrigin: Item.Left
            scale: Math.min(1, (parent.width - start.width - 8) / Math.max(1, implicitWidth))
            ms: card.setMs
            color: card.setMs > 0 ? palette.windowText : palette.mid
            pixelSize: 40
            weight: Font.ExtraLight
            letterSpacing: -1
            onEdited: ms => card.setMs = ms
        }
        Pill {
            id: start
            objectName: "cardStart"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            enabled: card.setMs > 0
            opacity: enabled ? 1 : 0.4
            height: 30
            primary: true
            iconName: "media-playback-start"
            toolTip: "Start"
            onClicked: {
                card.timers.start(card.setMs / 60000)
                card.setMs = 0
            }
        }
    }

    Column {
        id: rows
        width: parent.width
        spacing: 4
        Repeater {
            // Counted, not the list itself: a click would be lost if its row was made again.
            model: card.timers.count
            delegate: Item {
                id: row
                required property int index
                readonly property var t: card.timers.timers[index] || null
                readonly property bool wantsKeyboard: rowDigits.hovered || rowDigits.editing
                objectName: "cardRow-" + index
                visible: t !== null
                width: rows.width
                height: 26
                Text {
                    objectName: "cardLabel-" + row.index
                    anchors.left: parent.left
                    anchors.right: rowDigits.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.t ? row.t.label : ""
                    color: palette.placeholderText
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
                // What's left: click a number to type it, or scroll over it.
                TimeDigits {
                    id: rowDigits
                    objectName: "cardRowDigits-" + row.index
                    anchors.right: rowControls.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    ms: !row.t ? 0 : row.t.paused ? row.t.pausedRemainingMs : row.t.remainingMs
                    pixelSize: 15
                    weight: Font.DemiBold
                    color: row.t && row.t.paused ? palette.placeholderText : palette.windowText
                    onEdited: ms => row.t.setRemaining(ms)
                }
                Row {
                    id: rowControls
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Pill {
                        objectName: "cardToggle-" + row.index
                        height: 24
                        iconName: row.t && row.t.running ? "media-playback-pause" : "media-playback-start"
                        toolTip: row.t && row.t.running ? "Pause" : "Resume"
                        onClicked: row.t.running ? row.t.pause() : row.t.resume()
                    }
                    Pill {
                        objectName: "cardAdd1-" + row.index
                        height: 24
                        text: "+1"
                        toolTip: "Add a minute"
                        onClicked: row.t.addMinutes(1)
                    }
                    Pill {
                        objectName: "cardRemove-" + row.index
                        height: 24
                        iconName: "window-close"
                        toolTip: "Stop and remove"
                        onClicked: card.timers.remove(row.t)
                    }
                }
            }
        }
    }

    Flow {
        width: parent.width
        spacing: 6
        topPadding: 4
        Repeater {
            model: [5, 15, 25, 60]
            delegate: Pill {
                required property int modelData
                objectName: "cardPreset-" + modelData
                // Two equal columns, so the presets line up as a 2x2 grid.
                width: (card.width - parent.spacing) / 2
                height: 30
                text: modelData + " min"
                onClicked: card.timers.start(modelData)
            }
        }
    }
}
