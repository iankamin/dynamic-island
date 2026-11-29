import QtQuick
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
    // The short name for the button; the list shows full names.
    property var label: d => d.description
    required property Item bounds
    signal picked(var device)

    objectName: kind + "Menu"
    height: 34
    radius: 17
    color: area.containsMouse || list.opened ? palette.alternateBase : palette.base

    DeviceList {
        id: list
        bounds: menu.bounds
        button: menu
        devices: menu.devices
        kind: menu.kind
        fallbackIcon: menu.fallbackIcon
        isCurrent: d => menu.current !== null && d.name === menu.current.name
        listWidth: menu.width
        onPicked: device => menu.picked(device)
    }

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
        rotation: list.opened ? 180 : 0
        color: palette.placeholderText
        isMask: true
        Behavior on rotation { NumberAnimation { duration: 150 } }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: menu.devices.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: list.toggle()
    }
}
