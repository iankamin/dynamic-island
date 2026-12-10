import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami

// Connected Bluetooth devices and their battery, shown from the Bluetooth quick button; under
// them the paired ones that aren't connected, which a click connects, and a button for pairing one.
QQC.Popup {
    id: popup

    // [{name, icon, battery (-1 unknown)}] from BluetoothWatcher.
    property var devices: []
    // [{path, name, icon}] and the paths being connected, from BluetoothWatcher.
    property var paired: []
    property var connecting: []
    signal connectRequested(string path)
    signal pairRequested()

    padding: 12
    width: 260
    modal: false
    closePolicy: QQC.Popup.CloseOnEscape | QQC.Popup.CloseOnPressOutside
    background: Rectangle {
        radius: 14
        color: palette.alternateBase
        border.color: palette.dark
    }

    contentItem: Column {
        spacing: 8
        Heading { text: "CONNECTED DEVICES" }
        Text {
            objectName: "btNone"
            visible: popup.devices.length === 0
            text: "No devices connected"
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Repeater {
            model: popup.devices
            delegate: Row {
                required property var modelData
                required property int index
                objectName: "btDevice" + index
                width: popup.availableWidth
                spacing: 10
                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    source: modelData.icon || "bluetooth"
                    fallback: "bluetooth"
                    color: palette.windowText
                    isMask: true
                }
                Column {
                    width: parent.width - 28
                    spacing: 4
                    Item {
                        width: parent.width
                        height: nameText.implicitHeight
                        Text {
                            id: nameText
                            width: parent.width - batteryText.implicitWidth - 8
                            text: modelData.name
                            color: palette.windowText
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            id: batteryText
                            objectName: "btBattery" + index
                            anchors.right: parent.right
                            text: modelData.battery >= 0 ? modelData.battery + "%" : "—"
                            color: modelData.battery >= 0 && modelData.battery <= 15 ? "#ff6b6b" : palette.placeholderText
                            font.pixelSize: 12
                            font.features: { "tnum": 1 }
                        }
                    }
                    // How full, when the device says.
                    Rectangle {
                        visible: modelData.battery >= 0
                        width: parent.width
                        height: 3
                        radius: 1.5
                        color: palette.button
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(100, modelData.battery)) / 100
                            height: parent.height
                            radius: parent.radius
                            color: modelData.battery <= 15 ? "#ff6b6b" : "#30d158"
                        }
                    }
                }
            }
        }

        Item { width: 1; height: 4 }
        Heading { text: "PAIRED DEVICES" }
        Text {
            objectName: "btNonePaired"
            visible: popup.paired.length === 0
            text: "No other paired devices"
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Repeater {
            model: popup.paired
            delegate: Rectangle {
                id: pairedRow
                required property var modelData
                required property int index
                readonly property bool busy: popup.connecting.includes(modelData.path)
                objectName: "btPaired" + index
                width: popup.availableWidth
                height: 34
                radius: 8
                color: pairedArea.containsMouse && !busy ? palette.button : "transparent"
                Kirigami.Icon {
                    id: pairedIcon
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    source: pairedRow.modelData.icon || "bluetooth"
                    fallback: "bluetooth"
                    color: palette.windowText
                    isMask: true
                }
                Text {
                    anchors.left: pairedIcon.right
                    anchors.leftMargin: 10
                    anchors.right: pairedState.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: pairedRow.modelData.name
                    color: palette.windowText
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
                Text {
                    id: pairedState
                    objectName: "btPairedState" + pairedRow.index
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: pairedRow.busy ? "Connecting…" : "Connect"
                    color: pairedRow.busy ? palette.placeholderText : palette.accent
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: pairedArea
                    objectName: "btPairedArea" + pairedRow.index
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !pairedRow.busy
                    cursorShape: Qt.PointingHandCursor
                    onClicked: popup.connectRequested(pairedRow.modelData.path)
                }
            }
        }

        Item { width: 1; height: 2 }
        Pill {
            objectName: "btPair"
            width: popup.availableWidth
            height: 32
            iconName: "list-add"
            text: "Pair Device"
            toolTip: "Opens KDE's wizard for pairing a new device"
            onClicked: popup.pairRequested()
        }
    }

    component Heading: Text {
        color: palette.placeholderText
        font.pixelSize: 11
        font.weight: Font.DemiBold
        font.letterSpacing: 0.6
    }
}
