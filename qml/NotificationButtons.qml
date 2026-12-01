import QtQuick

// A notification's buttons, and a field to type a reply in place of them.
Item {
    id: buttons

    property var note: ({})
    property bool replying: false
    readonly property bool any: !!note.hasReply || (!!note.buttons && note.buttons.length > 0)
    signal actionClicked(string key)
    signal replied(string text)

    implicitHeight: !any ? 0 : replying ? reply.height : flow.height

    // Another notification has no reply of its own to go on with.
    onNoteChanged: if (!note.hasReply) replying = false
    onReplyingChanged: if (replying) reply.start()

    component Choice: Rectangle {
        id: choice
        property string label
        signal clicked()
        width: Math.min(buttons.width, choiceText.implicitWidth + 24)
        height: 26
        radius: 13
        color: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, choiceArea.containsMouse ? 0.22 : 0.12)
        Text {
            id: choiceText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, choice.width - 20)
            text: choice.label
            textFormat: Text.PlainText
            color: palette.windowText
            font.pixelSize: 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        MouseArea {
            id: choiceArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: choice.clicked()
        }
    }

    Flow {
        id: flow
        visible: buttons.any && !buttons.replying
        width: parent.width
        spacing: 6
        Choice {
            objectName: "replyButton"
            visible: !!buttons.note.hasReply
            label: buttons.note.replyLabel || "Reply"
            onClicked: buttons.replying = true
        }
        Repeater {
            model: buttons.note.buttons || []
            delegate: Choice {
                required property var modelData
                required property int index
                objectName: "actionButton" + index
                label: modelData.label
                onClicked: buttons.actionClicked(modelData.key)
            }
        }
    }
    ReplyField {
        id: reply
        objectName: "replyField"
        visible: buttons.replying
        width: parent.width
        hint: buttons.note.replyHint || ""
        sendLabel: buttons.note.replySend || ""
        onCancelled: buttons.replying = false
        onSent: text => {
            buttons.replying = false
            buttons.replied(text)
        }
    }
}
