import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "logic.js" as L

// The timer page: setting one up on top (its numbers, the tape, presets, an optional name), and
// the ones going on below, each with its own time, which can be typed or scrolled too.
Item {
    id: tab

    // TimersModel.
    property var timers
    // What Start starts, in minutes; typed on the numbers it can have seconds too.
    property real setMinutes: 25
    readonly property bool wantsKeyboard: digits.hovered || digits.editing || nameHover.hovered || nameField.activeFocus || rowsWantKeyboard
    readonly property bool rowsWantKeyboard: {
        for (const row of rows.children)
            if (row.wantsKeyboard)
                return true
        return false
    }

    function startNew() {
        timers.start(setMinutes, nameField.text.trim())
        nameField.text = ""
        nameField.focus = false
    }

    Column {
        id: setup
        anchors.horizontalCenter: parent.horizontalCenter
        y: 6
        spacing: 0

        // Click a number to type it, or scroll over it.
        TimeDigits {
            id: digits
            objectName: "timerDigits"
            anchors.horizontalCenter: parent.horizontalCenter
            ms: tab.setMinutes * 60000
            pixelSize: 64
            weight: Font.ExtraLight
            letterSpacing: -2
            secondsPixelSize: 32
            secondsWeight: Font.Light
            secondsColor: palette.placeholderText
            onEdited: ms => tab.setMinutes = Math.max(1000, ms) / 60000
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Click a number to type it, or scroll on it or the tape"
            color: palette.placeholderText
            font.pixelSize: 12
        }

        Item { width: 1; height: 10 }

        Tape {
            objectName: "tape"
            anchors.horizontalCenter: parent.horizontalCenter
            width: 640
            height: 56
            minutes: tab.setMinutes
            interactive: true
            onPicked: m => tab.setMinutes = m
        }

        Item { width: 1; height: 12 }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            QQC.TextField {
                id: nameField
                objectName: "timerName"
                width: 140
                height: 30
                placeholderText: "Name (optional)"
                font.pixelSize: 12
                maximumLength: 40
                onAccepted: tab.startNew()
                HoverHandler { id: nameHover }
            }
            Item { width: 4; height: 1 }
            Repeater {
                model: [1, 3, 5, 10, 15, 25, 45, 60]
                delegate: Pill {
                    required property int modelData
                    required property int index
                    objectName: "preset-" + modelData
                    height: 30
                    text: index === 7 ? modelData + " min" : String(modelData)
                    selected: tab.setMinutes === modelData
                    onClicked: tab.setMinutes = modelData
                }
            }
            Item { width: 4; height: 1 }
            Pill {
                objectName: "timerStart"
                height: 30
                text: "Start"
                primary: true
                onClicked: tab.startNew()
            }
            Pill {
                objectName: "pomodoroStart"
                height: 30
                text: "Pomodoro"
                enabled: tab.timers.pomodoroTimer === null
                opacity: enabled ? 1 : 0.4
                toolTip: enabled ? "25 minutes of focus, then a 5 minute break; every fourth break is 15 minutes"
                                 : "A Pomodoro is already going"
                onClicked: tab.timers.startPomodoro()
            }
        }
    }

    // The ones going on, oldest first.
    Flickable {
        objectName: "timerList"
        anchors.top: setup.bottom
        anchors.topMargin: 14
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: 660
        clip: true
        contentHeight: rows.height
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }

        Column {
            id: rows
            width: parent.width - 12
            spacing: 2
            Repeater {
                // Counted, not the list itself: a click would be lost if its row was made again.
                model: tab.timers.count
                delegate: Rectangle {
                    id: row
                    required property int index
                    readonly property var t: tab.timers.timers[index] || null
                    readonly property bool wantsKeyboard: rowDigits.hovered || rowDigits.editing
                    readonly property color tint: t && t.pomodoro ? (t.phase === "work" ? "#ff6b5a" : "#30d158") : palette.windowText
                    objectName: "timerRow-" + index
                    visible: t !== null
                    width: rows.width
                    height: 44
                    radius: 10
                    color: index % 2 ? "transparent" : palette.base

                    Kirigami.Icon {
                        id: rowIcon
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        source: "chronometer"
                        color: row.tint
                        isMask: true
                    }
                    Column {
                        anchors.left: rowIcon.right
                        anchors.leftMargin: 10
                        anchors.right: rowDigits.left
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            objectName: "timerLabel-" + row.index
                            width: parent.width
                            text: row.t ? row.t.label : ""
                            color: palette.windowText
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            objectName: "timerSub-" + row.index
                            width: parent.width
                            text: !row.t ? ""
                                : row.t.pomodoro ? (row.t.phase === "work" ? "Focus" : row.t.phase === "longBreak" ? "Long break" : "Break") + " · round " + row.t.round
                                : row.t.paused ? "Paused"
                                : "Ends at " + Qt.formatTime(new Date(row.t.endMs), "HH:mm")
                            color: row.t && row.t.pomodoro ? row.tint : palette.placeholderText
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                    // What's left: click a number to type it, or scroll over it.
                    TimeDigits {
                        id: rowDigits
                        objectName: "timerRowDigits-" + row.index
                        anchors.right: rowControls.left
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        ms: !row.t ? 0 : row.t.paused ? row.t.pausedRemainingMs : row.t.remainingMs
                        pixelSize: 24
                        weight: Font.Light
                        color: row.t && row.t.pomodoro ? row.tint : palette.windowText
                        onEdited: ms => row.t.setRemaining(ms)
                    }
                    Row {
                        id: rowControls
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Pill {
                            objectName: "timerToggle-" + row.index
                            height: 30
                            iconName: row.t && row.t.running ? "media-playback-pause" : "media-playback-start"
                            toolTip: row.t && row.t.running ? "Pause" : "Resume"
                            onClicked: row.t.running ? row.t.pause() : row.t.resume()
                        }
                        Pill {
                            objectName: "timerAdd1-" + row.index
                            height: 30
                            text: "+1"
                            toolTip: "Add a minute"
                            onClicked: row.t.addMinutes(1)
                        }
                        Pill {
                            objectName: "timerAdd5-" + row.index
                            height: 30
                            text: "+5"
                            toolTip: "Add five minutes"
                            onClicked: row.t.addMinutes(5)
                        }
                        Pill {
                            objectName: "pomodoroSkip-" + row.index
                            visible: row.t !== null && row.t.pomodoro
                            height: 30
                            text: "Skip"
                            toolTip: "End this phase and start the next"
                            onClicked: row.t.skipPhase()
                        }
                        Pill {
                            objectName: "timerRemove-" + row.index
                            height: 30
                            iconName: "window-close"
                            toolTip: "Stop and remove"
                            onClicked: tab.timers.remove(row.t)
                        }
                    }
                }
            }
        }
    }
}
