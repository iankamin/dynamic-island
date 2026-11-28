import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami

// The output or input in use. A click lists every one there is, to pick another.
Rectangle {
    id: menu

    property var devices: []
    property var current: null
    // "output" or "input": the start of its parts' object names.
    property string kind
    property string fallbackIcon
    property string emptyText
    // The short name for the button; the list shows full names, so similar devices can be told apart.
    property var label: d => d.description
    // The list opens over this item and stays inside it. Not a Popup: those sit outside the island's
    // own items, so pointing at one would count as leaving the island and close the panel.
    required property Item bounds
    property bool opened: false
    signal picked(var device)

    readonly property int rowHeight: 40
    readonly property int gap: 6
    property real buttonX: 0
    property real buttonY: 0
    readonly property real above: buttonY - gap
    readonly property real below: bounds.height - buttonY - height - gap
    readonly property real wanted: devices.length * rowHeight + 2 * gap
    readonly property bool upward: wanted > below && above > below

    function toggle() {
        if (!opened) {
            const p = menu.mapToItem(bounds, 0, 0)
            buttonX = p.x
            buttonY = p.y
        }
        opened = !opened && devices.length > 0
    }
    // The last device can be unplugged while the list is open.
    onDevicesChanged: if (devices.length === 0) opened = false

    objectName: kind + "Menu"
    height: 34
    radius: 17
    color: area.containsMouse || opened ? palette.alternateBase : palette.base

    Kirigami.Icon {
        id: icon
        x: 13
        anchors.verticalCenter: parent.verticalCenter
        width: 16
        height: 16
        source: menu.current && menu.current.iconName || menu.fallbackIcon
        fallback: menu.fallbackIcon
        color: palette.windowText
        isMask: true
    }
    Text {
        objectName: menu.kind + "Current"
        anchors.left: icon.right
        anchors.leftMargin: 8
        anchors.right: arrow.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: menu.current ? menu.label(menu.current) : menu.emptyText
        textFormat: Text.PlainText
        color: menu.current ? palette.windowText : palette.placeholderText
        font.pixelSize: 12
        font.weight: Font.DemiBold
        // The end often says which screen or port it is.
        elide: Text.ElideMiddle
    }
    Kirigami.Icon {
        id: arrow
        visible: menu.devices.length > 0
        anchors.right: parent.right
        anchors.rightMargin: 13
        anchors.verticalCenter: parent.verticalCenter
        width: 12
        height: 12
        source: "arrow-down"
        rotation: menu.opened ? 180 : 0
        color: palette.placeholderText
        isMask: true
        Behavior on rotation { NumberAnimation { duration: 150 } }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: menu.devices.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: menu.toggle()
    }

    // A press anywhere else, the button included, only puts the list away.
    MouseArea {
        objectName: menu.kind + "Dismiss"
        parent: menu.bounds
        anchors.fill: parent
        z: 99
        visible: menu.opened
        acceptedButtons: Qt.AllButtons
        onPressed: menu.opened = false
        onWheel: wheel => wheel.accepted = true
    }
    Rectangle {
        objectName: menu.kind + "List"
        parent: menu.bounds
        z: 100
        visible: menu.opened
        x: menu.buttonX
        y: menu.upward ? menu.buttonY - menu.gap - height : menu.buttonY + menu.height + menu.gap
        width: menu.width
        height: Math.min(menu.wanted, menu.upward ? menu.above : menu.below)
        radius: 14
        color: palette.alternateBase
        border.color: palette.dark

        // Presses between the rows don't fall through.
        MouseArea { anchors.fill: parent }
        ListView {
            objectName: menu.kind + "Rows"
            anchors.fill: parent
            anchors.margins: menu.gap
            clip: true
            model: menu.devices
            boundsBehavior: Flickable.StopAtBounds
            QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool current: menu.current !== null && modelData.name === menu.current.name
                objectName: menu.kind + "-" + index
                width: ListView.view.width
                height: menu.rowHeight
                radius: 10
                color: rowArea.containsMouse ? palette.button : "transparent"

                Kirigami.Icon {
                    id: rowIcon
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    source: row.modelData.iconName || menu.fallbackIcon
                    fallback: menu.fallbackIcon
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
                    text: row.modelData.description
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
                        menu.opened = false
                        menu.picked(device)
                    }
                }
            }
        }
    }
}
