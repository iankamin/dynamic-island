import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami

// A list of sound devices that opens beside a button. It goes over bounds and stays inside it. Not a
// Popup: those sit outside the island's own items, so pointing at one would count as leaving the
// island and close the panel.
Item {
    id: picker

    required property Item bounds
    required property Item button
    property var devices: []
    // The start of its parts' object names.
    property string kind
    property string fallbackIcon
    // Full names, so similar devices can be told apart.
    property var textFor: d => d.description
    property var isCurrent: d => false
    property real listWidth: 330
    property bool opened: false
    signal picked(var device)

    readonly property int rowHeight: 40
    readonly property int gap: 6
    property real buttonX: 0
    property real buttonY: 0
    readonly property real above: buttonY - gap
    readonly property real below: bounds.height - buttonY - button.height - gap
    readonly property real wanted: devices.length * rowHeight + 2 * gap
    readonly property bool upward: wanted > below && above > below

    function toggle() {
        if (!opened) {
            const p = button.mapToItem(bounds, 0, 0)
            buttonX = p.x
            buttonY = p.y
        }
        opened = !opened && devices.length > 0
    }
    // The last device can be unplugged while the list is open.
    onDevicesChanged: if (devices.length === 0) opened = false

    // A press anywhere else, the button included, only puts the list away.
    MouseArea {
        objectName: picker.kind + "Dismiss"
        parent: picker.bounds
        anchors.fill: parent
        z: 99
        visible: picker.opened
        acceptedButtons: Qt.AllButtons
        onPressed: picker.opened = false
        onWheel: wheel => wheel.accepted = true
    }
    Rectangle {
        objectName: picker.kind + "List"
        parent: picker.bounds
        z: 100
        visible: picker.opened
        x: Math.max(0, Math.min(picker.buttonX, picker.bounds.width - width))
        y: picker.upward ? picker.buttonY - picker.gap - height : picker.buttonY + picker.button.height + picker.gap
        width: picker.listWidth
        height: Math.min(picker.wanted, picker.upward ? picker.above : picker.below)
        radius: 14
        color: palette.alternateBase
        border.color: palette.dark

        // Presses between the rows don't fall through.
        MouseArea { anchors.fill: parent }
        ListView {
            objectName: picker.kind + "Rows"
            anchors.fill: parent
            anchors.margins: picker.gap
            clip: true
            model: picker.devices
            boundsBehavior: Flickable.StopAtBounds
            QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool current: picker.isCurrent(modelData)
                objectName: picker.kind + "-" + index
                width: ListView.view.width
                height: picker.rowHeight
                radius: 10
                color: rowArea.containsMouse ? palette.button : "transparent"

                Kirigami.Icon {
                    id: rowIcon
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    source: row.modelData.iconName || picker.fallbackIcon
                    fallback: picker.fallbackIcon
                    color: palette.windowText
                    isMask: true
                }
                Text {
                    objectName: "deviceName"
                    anchors.left: rowIcon.right
                    anchors.leftMargin: 10
                    anchors.right: check.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: picker.textFor(row.modelData)
                    textFormat: Text.PlainText
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: row.current ? Font.DemiBold : Font.Normal
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Kirigami.Icon {
                    id: check
                    objectName: "deviceCheck"
                    visible: row.current
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14
                    height: 14
                    source: "checkmark-symbolic"
                    color: palette.accent
                    isMask: true
                }
                MouseArea {
                    id: rowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const device = row.modelData
                        picker.opened = false
                        picker.picked(device)
                    }
                }
            }
        }
    }
}
