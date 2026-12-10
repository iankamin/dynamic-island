import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import Island
import "logic.js" as L

Row {
    id: quick

    spacing: 6
    // objectName suffixes ("volume", "wifi", ...) of buttons to leave out.
    property var hidden: []
    // All of them, in the order they go in (L.quickOrder).
    property var order: L.QUICK_BUTTONS.map(b => b.key)
    // The ones there are, in order; the battery's only with a battery. As text, so the buttons are
    // only made again when that changes, not each time the charge does: an open menu would close.
    readonly property string shownKeys: order.filter(k => !hidden.includes(k) && (k !== "battery" || SystemStatus.battery >= 0)).join(",")
    Repeater {
        model: quick.shownKeys ? quick.shownKeys.split(",") : []
        delegate: Loader {
            required property string modelData
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: ({ battery: batteryComp, volume: volumeComp, wifi: wifiComp, bluetooth: bluetoothComp, dnd: dndComp,
                                awake: awakeComp, screenshot: screenshotComp, lock: lockComp })[modelData] || null
        }
    }
    // Connected Bluetooth devices: the emptiest battery shows as a badge on the Bluetooth button.
    property var devices: []
    // BluetoothWatcher, for the paired devices, connecting them and pairing a new one; null without it.
    property var bluetooth: null
    readonly property var btSummary: L.bluetoothSummary(devices)
    // A tab the panel should switch to (the volume button opens the mixer).
    signal tabRequested(string tab)
    // Something opened outside the panel, which would cover it.
    signal closeRequested()

    Component {
        id: batteryComp
        BatteryButton {
            id: batteryButton
            objectName: "qb-battery"
            anchors.verticalCenter: parent.verticalCenter
            battery: SystemStatus.battery
            charging: SystemStatus.charging
            profile: PowerProfiles.profile
            canSwitch: PowerProfiles.available
            onClicked: PowerProfiles.cycle()
            Connections {
                target: PowerProfiles
                function onFailed() { batteryButton.showFailed() }
            }
        }
    }

    Component {
        id: volumeComp
        QuickButton {
            objectName: "qb-volume"
            label: "Sound mixer · " + (SystemStatus.muted ? "muted" : SystemStatus.volume + "%") + " (scroll to change, right-click to " + (SystemStatus.muted ? "unmute" : "mute") + ")"
            iconName: SystemStatus.muted ? "audio-volume-muted" : "audio-volume-high"
            onClicked: quick.tabRequested("mixer")
            onRightClicked: SystemStatus.toggleMute()
            property int wheelAccum: 0
            onScrolled: delta => {
                const r = L.wheelSteps(wheelAccum, delta)
                wheelAccum = r.accum
                if (r.steps !== 0)
                    SystemStatus.changeVolume(r.steps * 5)
                levelTimer.restart()
            }
            // While scrolling, the level shows in a bubble: a tooltip hides as soon as the wheel turns.
            showTip: !levelTimer.running
            Timer {
                id: levelTimer
                interval: 1500
            }
            Rectangle {
                objectName: "volumeBubble"
                visible: levelTimer.running
                anchors.top: parent.bottom
                anchors.topMargin: 8
                anchors.horizontalCenter: parent.horizontalCenter
                width: 96
                height: 30
                radius: 15
                z: 50
                color: palette.alternateBase
                border.color: palette.dark
                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 44
                        height: 4
                        radius: 2
                        color: palette.button
                        Rectangle {
                            width: SystemStatus.muted ? 0 : parent.width * Math.min(100, SystemStatus.volume) / 100
                            height: parent.height
                            radius: parent.radius
                            color: palette.accent
                        }
                    }
                    Text {
                        objectName: "volumeBubbleText"
                        anchors.verticalCenter: parent.verticalCenter
                        text: SystemStatus.muted ? "Muted" : SystemStatus.volume + "%"
                        color: palette.windowText
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
    }
    Component {
        id: wifiComp
        QuickButton {
            objectName: "qb-wifi"
            label: "Wi-Fi (right-click for networks)"
            // Opened before the panel closes, which takes this button with it.
            onRightClicked: {
                NetworkPopup.toggle()
                quick.closeRequested()
            }
            on: SystemStatus.wifi
            iconName: SystemStatus.wifi ? "network-wireless" : "network-wireless-disconnected"
            onClicked: SystemStatus.setWifi(!SystemStatus.wifi)
        }
    }
    Component {
        id: bluetoothComp
        QuickButton {
            objectName: "qb-bluetooth"
            label: quick.btSummary.label + " (right-click for devices)"
            badge: quick.btSummary.badge
            onRightClicked: btPopup.open()
            BluetoothDevices {
                id: btPopup
                objectName: "btPopup"
                devices: quick.devices
                paired: quick.bluetooth ? quick.bluetooth.paired : []
                connecting: quick.bluetooth ? quick.bluetooth.connecting : []
                y: parent.height + 8
                x: parent.width - width
                onConnectRequested: path => {
                    if (quick.bluetooth)
                        quick.bluetooth.connectDevice(path)
                }
                // The wizard is a window of its own: out of the way of it.
                onPairRequested: {
                    if (quick.bluetooth)
                        quick.bluetooth.pairDevice()
                    btPopup.close()
                    quick.closeRequested()
                }
            }
            on: SystemStatus.bluetooth
            iconName: "network-bluetooth-activated"
            onClicked: SystemStatus.setBluetooth(!SystemStatus.bluetooth)
        }
    }
    Component {
        id: dndComp
        QuickButton {
            objectName: "qb-dnd"
            label: "Do not disturb"
            on: SystemStatus.dnd
            iconName: "notifications-disabled"
            onClicked: SystemStatus.setDnd(!SystemStatus.dnd)
        }
    }
    Component {
        id: awakeComp
        QuickButton {
            objectName: "qb-awake"
            label: "Keep screen awake"
            on: SystemStatus.keepAwake
            iconName: "system-suspend-inhibited"
            onClicked: SystemStatus.setKeepAwake(!SystemStatus.keepAwake)
        }
    }
    Component {
        id: screenshotComp
        QuickButton {
            objectName: "qb-screenshot"
            label: "Screenshot"
            iconName: "camera-photo-symbolic"
            onClicked: SystemStatus.screenshot()
        }
    }
    Component {
        id: lockComp
        QuickButton {
            objectName: "qb-lock"
            label: "Lock screen"
            iconName: "system-lock-screen-symbolic"
            onClicked: SystemStatus.lock()
        }
    }

    component QuickButton: Rectangle {
        id: button
        property string iconName
        property string label
        property bool on: false
        property string badge: ""
        property bool showTip: true
        signal clicked()
        signal rightClicked()
        signal scrolled(int delta)

        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: 30
        radius: 15
        color: on ? palette.accent : palette.base

        Kirigami.Icon {
            anchors.centerIn: parent
            width: 15
            height: 15
            source: button.iconName
            color: parent.on ? "#ffffff" : palette.windowText
            isMask: true
        }
        Rectangle {
            visible: button.badge !== ""
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: -4
            anchors.bottomMargin: -3
            width: Math.max(16, badgeText.implicitWidth + 6)
            height: 13
            radius: 6.5
            color: Number(button.badge) <= 15 ? "#ff6b6b" : palette.button
            border.color: palette.window
            Text {
                id: badgeText
                anchors.centerIn: parent
                text: button.badge
                color: Number(button.badge) <= 15 ? "#ffffff" : palette.windowText
                font.pixelSize: 8
                font.weight: Font.Bold
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.button === Qt.RightButton ? button.rightClicked() : button.clicked()
            onWheel: wheel => button.scrolled(L.scrollAmount(wheel.angleDelta.y, wheel.inverted))
        }
        QQC.ToolTip.visible: area.containsMouse && button.showTip
        QQC.ToolTip.text: button.label
        QQC.ToolTip.delay: 500
    }
}
