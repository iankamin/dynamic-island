import QtQuick
import "logic.js" as L

// A timer's time, h:mm:ss or m:ss, each number of which can be clicked to type a new one, or
// scrolled over to change it by one of its unit. A change comes out as edited(ms), the whole time
// it should now be; until then it shows ms.
Row {
    id: digits

    property real ms: 0
    property bool editable: true
    property real pixelSize: 40
    property int weight: Font.ExtraLight
    property real letterSpacing: 0
    property color color: palette.windowText
    // The seconds and the colon before them, which the timer page makes smaller.
    property real secondsPixelSize: pixelSize
    property int secondsWeight: weight
    property color secondsColor: color
    // The longest it can be set to.
    property real maxMs: 24 * 3600000 - 1000
    signal edited(real ms)

    readonly property bool editing: hoursField.editing || minutesField.editing || secondsField.editing
    // The island takes the keyboard only while the pointer is on a number or one is being typed,
    // so the click that starts typing gets it.
    readonly property bool hovered: hoursField.hovered || minutesField.hovered || secondsField.hovered

    readonly property int total: Math.max(0, Math.ceil(ms / 1000))
    readonly property int h: Math.floor(total / 3600)
    readonly property int m: Math.floor(total / 60) % 60
    readonly property int s: total % 60
    readonly property bool showHours: h > 0

    // A number typed for one of them. Minutes past 59 carry into hours, and so on.
    function set(unit, value) {
        commit(((unit === "h" ? value : h) * 3600 + (unit === "m" ? value : m) * 60 + (unit === "s" ? value : s)) * 1000)
    }
    function step(unitMs, steps) {
        commit(total * 1000 + unitMs * steps)
    }
    function commit(v) {
        const next = Math.max(0, Math.min(maxMs, v))
        if (next !== total * 1000)
            edited(next)
    }

    Field {
        id: hoursField
        visible: digits.showHours
        unit: "h"
        unitMs: 3600000
        value: digits.h
    }
    Colon {
        visible: digits.showHours
        anchors.baseline: minutesField.baseline
    }
    Field {
        id: minutesField
        anchors.baseline: hoursField.visible ? hoursField.baseline : undefined
        unit: "m"
        unitMs: 60000
        value: digits.m
        pad: digits.showHours ? 2 : 0
    }
    Colon {
        small: true
        anchors.baseline: minutesField.baseline
    }
    Field {
        id: secondsField
        anchors.baseline: minutesField.baseline
        small: true
        unit: "s"
        unitMs: 1000
        value: digits.s
        pad: 2
    }

    component Colon: Text {
        property bool small: false
        text: ":"
        color: small ? digits.secondsColor : digits.color
        font.pixelSize: small ? digits.secondsPixelSize : digits.pixelSize
        font.weight: small ? digits.secondsWeight : digits.weight
        font.letterSpacing: small ? 0 : digits.letterSpacing
        font.features: { "tnum": 1 }
    }

    component Field: Item {
        id: field
        property string unit
        property real unitMs
        property int value
        property int pad: 0
        property bool small: false
        property bool editing: false
        property real wheelAccum: 0
        readonly property bool hovered: area.containsMouse
        readonly property string shown: String(value).padStart(pad, "0")
        objectName: digits.objectName + "-" + unit
        width: editing ? Math.max(label.implicitWidth, input.contentWidth) : label.implicitWidth
        height: label.implicitHeight
        baselineOffset: label.baselineOffset

        function begin() {
            if (!digits.editable || editing)
                return
            input.text = shown
            editing = true
            input.forceActiveFocus()
            input.selectAll()
        }
        function finish(keep) {
            if (!editing)
                return
            editing = false
            if (keep && input.text !== "")
                digits.set(unit, Number(input.text))
        }

        // Shows it can be clicked, and that it's being typed.
        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: -4
            anchors.rightMargin: -4
            radius: 8
            color: palette.button
            opacity: field.editing ? 0.9 : area.containsMouse && digits.editable ? 0.45 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
        // Under the typing, which then takes the clicks; the wheel still comes here.
        MouseArea {
            id: area
            objectName: field.objectName + "Area"
            anchors.fill: parent
            anchors.leftMargin: -4
            anchors.rightMargin: -4
            enabled: digits.editable
            hoverEnabled: true
            cursorShape: field.editing ? Qt.IBeamCursor : Qt.PointingHandCursor
            onClicked: field.begin()
            onWheel: wheel => {
                const r = L.wheelSteps(field.wheelAccum, L.scrollAmount(wheel.angleDelta.y, wheel.inverted))
                field.wheelAccum = r.accum
                if (r.steps === 0)
                    return
                field.finish(false)
                digits.step(field.unitMs, r.steps)
            }
        }
        Text {
            id: label
            visible: !field.editing
            text: field.shown
            color: field.small ? digits.secondsColor : digits.color
            font.pixelSize: field.small ? digits.secondsPixelSize : digits.pixelSize
            font.weight: field.small ? digits.secondsWeight : digits.weight
            font.letterSpacing: field.small ? 0 : digits.letterSpacing
            font.features: { "tnum": 1 }
        }
        TextInput {
            id: input
            objectName: field.objectName + "Input"
            visible: field.editing
            width: Math.max(contentWidth, label.implicitWidth)
            color: palette.windowText
            selectionColor: palette.accent
            selectedTextColor: "#ffffff"
            font: label.font
            validator: RegularExpressionValidator { regularExpression: /[0-9]{0,3}/ }
            inputMethodHints: Qt.ImhDigitsOnly
            selectByMouse: true
            onAccepted: field.finish(true)
            onActiveFocusChanged: if (!activeFocus) field.finish(true)
            Keys.onEscapePressed: event => {
                field.finish(false)
                event.accepted = true
            }
            Keys.onUpPressed: {
                field.finish(false)
                digits.step(field.unitMs, 1)
            }
            Keys.onDownPressed: {
                field.finish(false)
                digits.step(field.unitMs, -1)
            }
        }
    }
}
