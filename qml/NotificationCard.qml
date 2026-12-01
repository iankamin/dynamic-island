import QtQuick
import org.kde.kirigami as Kirigami
import "logic.js" as L

// One notification, in a small island of its own (see NotificationHost.describe()).
Item {
    id: card

    property var note: ({})
    property real fullWidth: 400
    readonly property real fullHeight: Math.ceil(content.y + content.implicitHeight + 14)
    // It grows out of a sliver (from) as grow goes from 0 to 1, and back into one.
    property real grow: 1
    property size from: Qt.size(fullWidth * 0.4, 0)

    property color fill: palette.window
    property color edge: "transparent"
    property real ear: 8
    property real topRadius: 0
    // The usual time, whether a line shows it, and whether it's waiting, as while the panel is open.
    property int usualTime: 5000
    property bool showTimeLeft: true
    property bool paused: false

    readonly property bool hovered: hover.hovered
    readonly property bool replying: buttons.replying
    readonly property alias timeLeft: time.share
    readonly property real radius: 22

    signal clicked()
    signal actionClicked(string key)
    signal replied(string text)
    signal closeRequested()
    signal configureRequested()
    signal linkRequested(string url)
    signal timedOut()

    width: from.width + (fullWidth - from.width) * grow
    height: from.height + (fullHeight - from.height) * grow
    // Pointing at one shows more of it. Its neighbours stay where they are.
    Behavior on height {
        enabled: card.grow === 1
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    // Started by what shows it, and again when it's updated.
    function startTime() { time.restart() }
    Countdown {
        id: time
        total: L.noteTime(card.note, card.usualTime)
        held: card.paused || card.hovered || card.replying
        onDone: card.timedOut()
    }

    NotchShape {
        objectName: "cardShape"
        anchors.fill: parent
        fill: card.fill
        edge: card.edge
        radius: card.radius
        ear: Math.min(card.ear, card.height)
        topRadius: Math.min(card.topRadius, card.height / 2)
    }
    HoverHandler { id: hover }

    // Along the very top, from edge to edge; only for one that will go away by itself.
    Item {
        objectName: "cardLine"
        visible: card.showTimeLeft && time.total > 0
        x: -card.ear
        width: card.width + 2 * card.ear
        height: Math.min(3, card.height)
        Item {
            objectName: "cardLineFill"
            width: parent.width * Math.max(0, Math.min(1, time.share))
            height: parent.height
            clip: true
            TopStrip {
                width: card.width + 2 * card.ear
                height: parent.height
                ear: card.ear
                topRadius: Math.min(card.topRadius, card.height / 2)
                color: palette.accent
            }
        }
    }

    // Clipped while it grows, so nothing sticks out of the card.
    Item {
        anchors.fill: parent
        clip: card.grow < 1 || card.height < card.fullHeight
        opacity: Math.max(0, (card.grow - 0.5) * 2)

        MouseArea {
            objectName: "cardArea"
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: card.note.hasDefault || card.note.desktopEntry ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: mouse => mouse.button === Qt.MiddleButton ? card.closeRequested() : card.clicked()
        }

        Column {
            id: content
            // As wide as the full card, so the words don't move while it grows.
            x: (card.width - card.fullWidth) / 2 + 14
            y: 14
            width: card.fullWidth - 28
            spacing: 10

            Item {
                width: parent.width
                height: Math.max(picture.height, words.height)
                Kirigami.Icon {
                    id: picture
                    objectName: "cardPicture"
                    readonly property bool hasImage: card.note.image !== undefined && card.note.image !== null
                    width: 36
                    height: 36
                    roundToIconSize: false
                    source: hasImage ? card.note.image : L.iconSource(card.note.icon || card.note.appIcon || card.note.desktopEntry)
                    fallback: "preferences-desktop-notification"
                }
                Column {
                    id: words
                    anchors.left: picture.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    spacing: 2
                    Item {
                        width: parent.width
                        height: Math.max(title.height, 20)
                        Text {
                            id: title
                            objectName: "cardTitle"
                            anchors.left: parent.left
                            anchors.right: corner.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: card.note.title || card.note.app || ""
                            textFormat: Text.PlainText
                            color: palette.windowText
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        // The app's name, or the buttons while it's pointed at. The space stays
                        // the same, so the title doesn't move.
                        Item {
                            id: corner
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(tools.width, Math.min(appName.implicitWidth, 110))
                            height: 20
                            Text {
                                id: appName
                                objectName: "cardApp"
                                visible: !card.hovered
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                horizontalAlignment: Text.AlignRight
                                text: card.note.origin || card.note.app || ""
                                textFormat: Text.PlainText
                                color: palette.placeholderText
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                            Row {
                                id: tools
                                visible: card.hovered
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                ControlButton {
                                    objectName: "cardConfigure"
                                    visible: !!card.note.configurable
                                    width: 20
                                    height: 20
                                    iconSize: 13
                                    iconName: "configure"
                                    iconColor: palette.placeholderText
                                    onClicked: card.configureRequested()
                                }
                                ControlButton {
                                    objectName: "cardClose"
                                    width: 20
                                    height: 20
                                    iconSize: 13
                                    iconName: "window-close-symbolic"
                                    iconColor: palette.placeholderText
                                    onClicked: card.closeRequested()
                                }
                            }
                        }
                    }
                    // Formatted text, links and all; KDE's library has cleaned it up.
                    Text {
                        objectName: "cardBody"
                        visible: text !== ""
                        width: parent.width
                        text: card.note.body || ""
                        textFormat: Text.StyledText
                        color: palette.placeholderText
                        linkColor: palette.accent
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                        elide: Text.ElideRight
                        maximumLineCount: card.hovered || card.replying ? 10 : 2
                        onLinkActivated: link => card.linkRequested(link)
                        HoverHandler {
                            enabled: parent.hoveredLink !== ""
                            cursorShape: Qt.PointingHandCursor
                        }
                    }
                }
            }

            NotificationFiles {
                objectName: "cardFiles"
                visible: files.length > 0
                width: parent.width
                files: card.note.files || []
                onOpenRequested: url => card.linkRequested(url)
            }

            NotificationButtons {
                id: buttons
                objectName: "cardButtons"
                visible: any
                width: parent.width
                height: implicitHeight
                note: card.note
                onActionClicked: key => card.actionClicked(key)
                onReplied: text => card.replied(text)
            }
        }
    }
}
