import QtQuick
import org.kde.kirigami as Kirigami
import "logic.js" as L

// What the closed pill shows for a moment: a volume or brightness level, a notification, a device, the charger, a picked colour, or a finished job.
Item {
    id: view

    property var alert: null
    property bool shown: false
    // Keeps the last alert on screen while the pill fades back.
    property var a: ({ kind: "" })
    onAlertChanged: if (alert) a = alert
    // A notification's action button, by its key.
    signal buttonClicked(string key)
    // The share of a notification's time that's left, 1 to 0.
    property real timeLeft: 0
    // The island's top corners, which the line follows: how far the notch's curves go out past its
    // sides, or the radius of the floating pill's. Only one of the two is ever non-zero.
    property real ear: 0
    property real topR: 0
    readonly property bool hasButtons: a.kind === "notification" && !!a.buttons && a.buttons.length > 0

    anchors.fill: parent
    // Fades in once the island has grown for it, and out as it shrinks back.
    property real fade: shown ? 1 : 0
    Behavior on fade {
        SequentialAnimation {
            PauseAnimation { duration: view.shown ? 90 : 0 }
            NumberAnimation { duration: view.shown ? 180 : 90 }
        }
    }
    // A level keeps to the island's sides as it shrinks, towards the middle. Shrinking into
    // something smaller than it can be, such as the micro island, it's gone before it would
    // spill out past them.
    readonly property real leastWidth: volumeRows.length > 0 ? 220 : a.kind === "volume" || a.kind === "brightness" ? 96 : 0
    readonly property real room: leastWidth > 0 ? Math.max(0, Math.min(1, (width - leastWidth) / 40)) : 1
    opacity: fade * room
    visible: opacity > 0

    // Several outputs in use: a row for each, following it while the alert is up.
    readonly property var volumeRows: a.kind === "volume" && a.outputs && a.outputs.length > 1 ? a.outputs : []
    Column {
        objectName: "volumeRows"
        visible: view.volumeRows.length > 0
        anchors.verticalCenter: parent.verticalCenter
        x: 16
        width: parent.width - 32
        Repeater {
            // Counted, not the list itself: each step of a volume key is a new alert, and the rows should only move.
            model: view.volumeRows.length
            delegate: Item {
                id: volumeRow
                required property int index
                // Null once its device has gone, which can happen while the alert is up.
                readonly property var output: view.volumeRows[index] || null
                visible: output !== null
                readonly property bool muted: output ? output.muted : false
                readonly property real level: output ? output.volume / 65536 * 100 : 0
                readonly property bool changed: output !== null && output.index === view.a.changed
                objectName: "volumeRow" + index
                width: parent.width
                height: 26
                Kirigami.Icon {
                    id: rowIcon
                    objectName: "volumeRowIcon"
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    source: volumeRow.muted ? "audio-volume-muted-symbolic" : volumeRow.output && volumeRow.output.iconName || "audio-speakers"
                    fallback: "audio-speakers"
                    color: palette.windowText
                    isMask: true
                }
                Text {
                    id: rowName
                    objectName: "volumeRowName"
                    anchors.left: rowIcon.right
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 120
                    text: volumeRow.output ? L.deviceName(volumeRow.output) : ""
                    textFormat: Text.PlainText
                    // The one that's changing stands out.
                    color: volumeRow.changed ? palette.windowText : palette.placeholderText
                    font.pixelSize: 12
                    font.weight: volumeRow.changed ? Font.DemiBold : Font.Normal
                    elide: Text.ElideMiddle
                }
                Rectangle {
                    anchors.left: rowName.right
                    anchors.leftMargin: 10
                    anchors.right: rowText.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    height: 6
                    radius: 3
                    color: palette.button
                    Rectangle {
                        objectName: "volumeRowFill"
                        width: parent.width * Math.min(1, Math.max(0, volumeRow.level / 100))
                        height: parent.height
                        radius: 3
                        color: volumeRow.muted ? palette.mid : volumeRow.changed ? palette.accent : palette.windowText
                        Behavior on width { NumberAnimation { duration: 120 } }
                    }
                }
                Text {
                    id: rowText
                    objectName: "volumeRowText"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(volumeRow.level)
                    color: volumeRow.changed ? palette.windowText : palette.placeholderText
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }
    }

    // The icon on the left side and the number on the right, with the bar between them.
    Item {
        objectName: "singleLevel"
        visible: view.volumeRows.length === 0 && (view.a.kind === "volume" || view.a.kind === "brightness")
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        Kirigami.Icon {
            id: levelIcon
            objectName: "alertLevelIcon"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: view.a.kind === "brightness" ? "brightness-high-symbolic"
                  : view.a.muted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
            color: palette.windowText
            isMask: true
        }
        Rectangle {
            objectName: "alertLevelBar"
            anchors.verticalCenter: parent.verticalCenter
            x: levelIcon.width + 10
            width: Math.max(0, parent.width - x - levelText.width - 10)
            visible: width > 0
            height: 6
            radius: 3
            color: palette.button
            Rectangle {
                width: parent.width * Math.min(1, Math.max(0, (view.a.value || 0) / 100))
                height: parent.height
                radius: 3
                color: view.a.muted ? palette.mid : palette.windowText
                Behavior on width { NumberAnimation { duration: 120 } }
            }
        }
        Text {
            id: levelText
            objectName: "alertLevelText"
            width: 28
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: Math.round(view.a.value || 0)
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }

    Item {
        objectName: "jobAlert"
        visible: view.a.kind === "job"
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        Kirigami.Icon {
            id: jobIcon
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: view.a.ok ? "emblem-success" : "emblem-error"
            color: view.a.ok ? "#30d158" : "#ff6b6b"
            isMask: true
        }
        Column {
            anchors.left: jobIcon.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Text {
                objectName: "jobAlertTitle"
                width: parent.width
                text: view.a.title || ""
                color: view.a.ok ? palette.windowText : "#ff8a8a"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                objectName: "jobAlertBody"
                width: parent.width
                text: view.a.body || ""
                color: palette.placeholderText
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
    }

    // Along the very top, from edge to edge; shrinks until the notification disappears. There's no
    // track behind it: on a see-through island that would hide the background along the edge.
    Item {
        id: line
        objectName: "notificationLine"
        visible: view.a.kind === "notification"
        x: -view.ear
        width: parent.width + 2 * view.ear
        height: 3
        Item {
            objectName: "notificationLineFill"
            width: parent.width * Math.max(0, Math.min(1, view.timeLeft))
            height: parent.height
            clip: true
            TopStrip {
                width: line.width
                height: line.height
                ear: view.ear
                topRadius: view.topR
                color: palette.accent
            }
        }
    }

    Item {
        visible: view.a.kind === "notification"
        anchors.fill: parent
        anchors.margins: 14
        anchors.topMargin: 12
        // The buttons take the bottom row.
        anchors.bottomMargin: view.hasButtons ? 48 : 14
        Kirigami.Icon {
            id: appIcon
            anchors.verticalCenter: parent.verticalCenter
            width: 32
            height: 32
            source: view.a.icon || "preferences-desktop-notification-symbolic"
            fallback: "preferences-desktop-notification-symbolic"
        }
        Column {
            anchors.left: appIcon.right
            anchors.leftMargin: 12
            anchors.right: nowText.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
                objectName: "alertTitle"
                width: parent.width
                text: view.a.title || ""
                color: palette.windowText
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                visible: text !== ""
                width: parent.width
                text: view.a.body || ""
                color: palette.placeholderText
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
        Text {
            id: nowText
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 2
            text: "now"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    Row {
        objectName: "notificationButtons"
        visible: view.hasButtons
        anchors.left: parent.left
        anchors.leftMargin: 58
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        spacing: 6
        Repeater {
            model: view.hasButtons ? view.a.buttons : []
            delegate: Rectangle {
                required property var modelData
                required property int index
                objectName: "notificationButton" + index
                width: Math.min(150, label.implicitWidth + 24)
                height: 26
                radius: 13
                color: buttonArea.containsMouse ? Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.22) : Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.12)
                Text {
                    id: label
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, 126)
                    text: modelData.label
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                MouseArea {
                    id: buttonArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.buttonClicked(modelData.key)
                }
            }
        }
    }

    Row {
        objectName: "colorAlert"
        visible: view.a.kind === "color"
        anchors.centerIn: parent
        spacing: 9
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            radius: 8
            color: view.a.kind === "color" ? view.a.value : "transparent"
            border.color: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.25)
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.kind === "color" ? String(view.a.value).toUpperCase() : ""
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Copied"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    Row {
        objectName: "powerAlert"
        visible: view.a.kind === "power"
        anchors.centerIn: parent
        spacing: 8
        readonly property string level: String(Math.round((view.a.value || 0) / 20) * 20).padStart(3, "0")
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: "battery-" + parent.level + (view.a.plugged ? "-charging" : "")
            color: view.a.plugged ? "#4ade80" : palette.windowText
            isMask: true
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(view.a.value || 0) + "%"
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: !view.a.plugged ? "On battery" : view.a.value >= 100 ? "Plugged in, full" : "Charging"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    Row {
        objectName: "dndAlert"
        visible: view.a.kind === "dnd"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: view.a.on ? "notifications-disabled" : "notifications"
            color: palette.windowText
            isMask: true
        }
        Text {
            objectName: "dndAlertText"
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.on ? "Do Not Disturb on" : "Do Not Disturb off"
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }

    Row {
        objectName: "numLockAlert"
        visible: view.a.kind === "numlock"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: "input-num-on"
            fallback: "input-keyboard-symbolic"
            color: view.a.on ? "#30d158" : palette.windowText
            isMask: true
        }
        Text {
            objectName: "numLockAlertText"
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.on ? "Num Lock on" : "Num Lock off"
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }

    Row {
        objectName: "capsLockAlert"
        visible: view.a.kind === "capslock"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: view.a.on ? "caps-on" : "caps-off"
            fallback: "input-keyboard-symbolic"
            color: view.a.on ? "#ff9f0a" : palette.windowText
            isMask: true
        }
        Text {
            objectName: "capsLockAlertText"
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.on ? "Caps Lock on" : "Caps Lock off"
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }

    Row {
        objectName: "privacyAlert"
        visible: view.a.kind === "privacy"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: view.a.device === "camera" ? "camera-web-symbolic" : "audio-input-microphone-symbolic"
            color: "#ff9f0a"
            isMask: true
        }
        Text {
            objectName: "privacyAlertApp"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 140)
            text: view.a.app || ""
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            objectName: "privacyAlertText"
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.device === "camera" ? "is using the camera" : "is using the microphone"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    Item {
        visible: view.a.kind === "device"
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 6
        readonly property bool on: !!view.a.connected

        Rectangle {
            id: deviceCircle
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 44
            radius: 22
            color: parent.on ? "#0b2a52" : palette.base
            border.color: parent.on ? "#2a5c99" : palette.button
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 20
                height: 20
                source: (view.a.icon || "preferences-system-bluetooth") + "-symbolic"
                fallback: "preferences-system-bluetooth"
                color: deviceCircle.parent.on ? "#5aa9ff" : palette.mid
                isMask: true
            }
        }
        Column {
            anchors.left: deviceCircle.right
            anchors.leftMargin: 12
            anchors.right: badge.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Text {
                objectName: "deviceName"
                width: parent.width
                text: view.a.name || ""
                color: deviceCircle.parent.on ? palette.windowText : palette.placeholderText
                font.pixelSize: 14
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Rectangle {
                readonly property bool low: view.a.battery >= 0 && view.a.battery <= 15
                visible: view.a.battery >= 0
                width: chipRow.implicitWidth + 16
                height: 22
                radius: 11
                color: palette.base
                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 6
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 8
                        radius: 2
                        color: "transparent"
                        border.color: chipRow.parent.low ? "#ff6b6b" : palette.mid
                        Rectangle {
                            x: 1.5
                            y: 1.5
                            width: Math.max(1, (parent.width - 3) * Math.max(0, view.a.battery) / 100)
                            height: parent.height - 3
                            radius: 1
                            color: chipRow.parent.low ? "#ff6b6b" : palette.windowText
                        }
                    }
                    Text {
                        objectName: "deviceBattery"
                        anchors.verticalCenter: parent.verticalCenter
                        text: view.a.battery + "%"
                        color: chipRow.parent.low ? "#ff8a8a" : palette.windowText
                        font.pixelSize: 12
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
        Rectangle {
            id: badge
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 11
            color: parent.on ? "#30d158" : palette.button
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 12
                height: 12
                source: badge.parent.on ? "checkmark-symbolic" : "window-close-symbolic"
                color: badge.parent.on ? "#000000" : palette.placeholderText
                isMask: true
            }
        }
    }
}
