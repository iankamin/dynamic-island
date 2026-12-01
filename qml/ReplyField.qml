import QtQuick
import org.kde.kirigami as Kirigami

// Types an answer to a notification. Enter sends it and Escape gives up.
Rectangle {
    id: field

    property string hint: ""
    property string sendLabel: ""
    property alias text: input.text
    signal sent(string text)
    signal cancelled()

    function start() { input.forceActiveFocus() }
    function send() {
        const words = input.text.trim()
        if (words === "")
            return
        input.clear()
        sent(words)
    }

    height: 32
    radius: 16
    color: palette.base
    border.color: input.activeFocus ? palette.accent : palette.button

    TextInput {
        id: input
        objectName: "replyInput"
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.right: sendButton.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        clip: true
        color: palette.windowText
        selectionColor: palette.accent
        font.pixelSize: 13
        onAccepted: field.send()
        Keys.onEscapePressed: field.cancelled()
        // Left empty for something else. A notification stays while it's being answered, so it would stay for good.
        onActiveFocusChanged: if (!activeFocus && text.trim() === "") field.cancelled()
        Text {
            visible: !input.text && !input.preeditText
            width: parent.width
            text: field.hint || "Type a reply"
            textFormat: Text.PlainText
            color: palette.placeholderText
            font: input.font
            elide: Text.ElideRight
        }
    }
    Rectangle {
        id: sendButton
        objectName: "replySend"
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: sendLabel.implicitWidth + 20
        height: 24
        radius: 12
        opacity: input.text.trim() === "" ? 0.4 : 1
        color: sendArea.containsMouse ? Qt.lighter(palette.accent, 1.15) : palette.accent
        Text {
            id: sendLabel
            anchors.centerIn: parent
            text: field.sendLabel || "Send"
            textFormat: Text.PlainText
            color: "#ffffff"
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
        MouseArea {
            id: sendArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: field.send()
        }
    }
}
