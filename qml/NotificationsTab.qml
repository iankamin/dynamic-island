import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "logic.js" as L

// Saved notifications as NotificationHistory.groups gives them, one card per app. Changes go out as signals.
Item {
    id: tab

    property var groups: []
    // The room to its right, where its scroll bar goes: the panel's margin (Island.qml's panelLoader).
    property real gutter: 18
    property real lastSeen: 0
    property var now: () => Date.now()
    readonly property int newCount: groups.reduce((n, g) => n + L.newCount(g.rows, lastSeen), 0)

    // What can still be clicked or answered (NotificationHost.live), and the run it's from.
    property var live: ({})
    property string session: ""
    // The row being answered.
    property string replyingId: ""
    readonly property bool typing: replyingId !== ""

    // KDE's settings (AppNotifySettings), for each app's menu. Only while the island is the host:
    // otherwise it keeps Plasma's popups off itself.
    property var settings: null
    signal soundFileRequested(string service, string event)
    // KDE's page for what a row is, as from its popup.
    signal configureRequested(var row)
    // The island's own rules for titles (L.noteRule()), and a switch in a row's gear menu.
    property var noteRules: ({})
    signal appRuleToggled(var row, string option, bool on)
    signal titleRuleToggled(var row, string option, bool on)

    signal openRequested(string id, string desktopEntry, string origin)
    signal activated(string id, string hostId)
    signal actionClicked(string id, string hostId, string key)
    signal replied(string id, string hostId, string text)
    signal removeRequested(string id)
    // A row clicked open to its whole text, which counts as reading it.
    signal rowExpanded(string id)
    // A link in one's text.
    signal linkRequested(string url)
    signal removeGroupRequested(string key)
    signal clearRequested()

    // A new list of groups makes new cards, so the menu isn't in one.
    onGroupsChanged: {
        if (!groups.some(g => g.key === settingsMenu.key))
            settingsMenu.close()
        if (rulesMenu.opened && !groups.some(g => g.rows.some(r => r.id === rulesMenu.note.id)))
            rulesMenu.close()
    }
    // A saved notification's gear menu, as on its popup.
    NotificationRulesMenu {
        id: rulesMenu
        bounds: tab
        appSettings: tab.settings
        noteRules: tab.noteRules
        onAppToggled: (row, option, on) => tab.appRuleToggled(row, option, on)
        onTitleToggled: (row, option, on) => tab.titleRuleToggled(row, option, on)
        onSettingsRequested: row => tab.configureRequested(row)
    }
    NotificationSettingsMenu {
        id: settingsMenu
        objectName: "notifSettingsMenu"
        bounds: tab
        settings: tab.settings
        onSoundFileRequested: (service, event) => tab.soundFileRequested(service, event)
    }

    Item {
        id: head
        visible: tab.groups.length > 0
        width: parent.width
        height: 26

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Text {
                anchors.baseline: parent.children[1].baseline
                text: "Notifications"
                color: palette.windowText
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            Text {
                objectName: "notifHeader"
                text: tab.newCount ? tab.newCount + " new" : "all seen"
                color: palette.placeholderText
                font.pixelSize: 12
            }
        }
        Rectangle {
            objectName: "notifClear"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: clearText.implicitWidth + 12
            height: 24
            radius: 6
            color: clearArea.containsMouse ? palette.base : "transparent"
            Text {
                id: clearText
                anchors.centerIn: parent
                text: "Clear all"
                color: clearArea.containsMouse ? palette.windowText : palette.placeholderText
                font.pixelSize: 12
            }
            MouseArea {
                id: clearArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: tab.clearRequested()
            }
        }
    }

    Flickable {
        id: flick
        objectName: "notifScroll"
        visible: tab.groups.length > 0
        anchors.top: head.bottom
        anchors.topMargin: 14
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true
        contentHeight: Math.max(leftColumn.height, rightColumn.height)
        boundsBehavior: Flickable.StopAtBounds
        // Beside the list, not over it: in the middle of the room to its right, even if a little
        // wider than that room (its handle is narrower). Rounded down, on a whole pixel: the style
        // draws the handle half a pixel right of the middle.
        QQC.ScrollBar.vertical: QQC.ScrollBar {
            objectName: "notifScrollBar"
            parent: flick.parent
            anchors.top: flick.top
            anchors.left: flick.right
            anchors.leftMargin: Math.floor((tab.gutter - width) / 2)
            anchors.bottom: flick.bottom
            policy: QQC.ScrollBar.AsNeeded
        }

        // Cards alternate between the two columns, so each column stacks without gaps.
        Column {
            id: leftColumn
            width: (flick.width - 12) / 2
            spacing: 12
            Repeater {
                model: tab.groups.filter((g, i) => i % 2 === 0)
                delegate: GroupCard {}
            }
        }
        Column {
            id: rightColumn
            x: leftColumn.width + 12
            width: leftColumn.width
            spacing: 12
            Repeater {
                model: tab.groups.filter((g, i) => i % 2 === 1)
                delegate: GroupCard {}
            }
        }
    }

    Column {
        objectName: "notifEmpty"
        visible: tab.groups.length === 0
        anchors.centerIn: parent
        spacing: 4
        Text {
            objectName: "notifEmptyTitle"
            anchors.horizontalCenter: parent.horizontalCenter
            text: "No notifications"
            color: palette.windowText
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "New ones will be saved here."
            color: palette.placeholderText
            font.pixelSize: 13
        }
    }

    component RemoveButton: Rectangle {
        id: removeButton
        signal clicked()
        width: 20
        height: 20
        radius: 10
        color: removeArea.containsMouse ? palette.button : "transparent"
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 11
            height: 11
            source: "window-close-symbolic"
            color: removeArea.containsMouse ? palette.windowText : palette.placeholderText
            isMask: true
        }
        MouseArea {
            id: removeArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: removeButton.clicked()
        }
    }

    component DotsButton: Rectangle {
        id: dotsButton
        signal clicked()
        width: 20
        height: 20
        radius: 10
        color: dotsArea.containsMouse ? palette.button : "transparent"
        Row {
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: 3
                delegate: Rectangle {
                    width: 3
                    height: 3
                    radius: 1.5
                    color: dotsArea.containsMouse ? palette.windowText : palette.placeholderText
                }
            }
        }
        MouseArea {
            id: dotsArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: dotsButton.clicked()
        }
    }

    component GroupCard: Rectangle {
        id: card
        required property var modelData
        width: parent.width
        height: cardColumn.height + 20
        radius: 16
        color: palette.base

        Column {
            id: cardColumn
            x: 10
            y: 10
            width: parent.width - 20
            spacing: 2

            Item {
                width: parent.width
                height: 26
                Kirigami.Icon {
                    id: appIcon
                    x: 6
                    y: 2
                    width: 18
                    height: 18
                    source: card.modelData.icon || "preferences-desktop-notification"
                    fallback: "preferences-desktop-notification"
                }
                Text {
                    anchors.left: appIcon.right
                    anchors.leftMargin: 8
                    anchors.right: countText.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: appIcon.verticalCenter
                    text: card.modelData.app
                    color: palette.text
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    id: countText
                    anchors.right: groupMenu.visible ? groupMenu.left : removeGroup.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: appIcon.verticalCenter
                    text: card.modelData.rows.length > 1 ? card.modelData.rows.length : ""
                    color: palette.placeholderText
                    font.pixelSize: 12
                }
                DotsButton {
                    id: groupMenu
                    objectName: "notifGroupMenu"
                    visible: tab.settings !== null
                    anchors.right: removeGroup.left
                    anchors.rightMargin: 2
                    anchors.verticalCenter: appIcon.verticalCenter
                    onClicked: settingsMenu.toggle(card.modelData, groupMenu)
                }
                // Above the rows' own buttons, but always shown.
                RemoveButton {
                    id: removeGroup
                    objectName: "notifRemoveGroup"
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: appIcon.verticalCenter
                    onClicked: tab.removeGroupRequested(card.modelData.key)
                }
            }

            Repeater {
                model: card.modelData.rows
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool isNew: L.isNewItem(modelData, tab.lastSeen)
                    readonly property var note: L.liveNote(modelData, tab.live, tab.session)
                    objectName: "notifRow"
                    width: cardColumn.width
                    // Its whole text, after a click on one that didn't all show, or its arrow.
                    property bool expanded: false
                    readonly property real textBottom: Math.max(46, bodyText.y + bodyText.height + 9)
                    height: textBottom + (rowButtons.visible ? rowButtons.height + 8 : 0)
                    function expand(on) {
                        expanded = on
                        if (on)
                            tab.rowExpanded(modelData.id)
                    }
                    readonly property bool rulesOpen: rulesMenu.opened && rulesMenu.note.id === modelData.id
                    radius: 10
                    color: hover.hovered ? palette.alternateBase : "transparent"

                    HoverHandler { id: hover }
                    // A click on one whose text doesn't all show shows it all first; the next one opens it.
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            if (!row.expanded && bodyText.truncated)
                                row.expand(true)
                            else if (row.note && row.note.hasDefault)
                                tab.activated(row.modelData.id, row.modelData.hostId)
                            else
                                tab.openRequested(row.modelData.id, row.modelData.desktopEntry || "", row.modelData.origin || "")
                        }
                    }

                    Rectangle {
                        objectName: "notifDot"
                        visible: row.isNew
                        x: 8
                        anchors.verticalCenter: titleText.verticalCenter
                        width: 7
                        height: 7
                        radius: 4
                        color: "#ffb340"
                    }
                    Text {
                        id: titleText
                        x: 22
                        y: 7
                        width: timeText.x - x - 10
                        text: row.modelData.title
                        color: row.isNew ? palette.windowText : palette.text
                        font.pixelSize: 12
                        font.weight: row.isNew ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }
                    Text {
                        id: timeText
                        objectName: "notifTime"
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.baseline: titleText.baseline
                        text: L.ago(row.modelData.time, tab.now())
                        color: palette.mid
                        font.pixelSize: 11
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        id: bodyText
                        objectName: "notifBody"
                        x: 22
                        anchors.top: titleText.bottom
                        anchors.topMargin: 3
                        // Clear of the buttons beside it, which are always kept room for.
                        width: expandRow.x - x - 10
                        // As on its popup: line breaks, bold and links. Those saved before are plain.
                        // Its line breaks as spaces until it's opened up, so its one line shows more than the first.
                        text: row.modelData.rich && !row.expanded ? L.oneLine(row.modelData.body) : row.modelData.body
                        textFormat: row.modelData.rich ? Text.StyledText : Text.PlainText
                        color: palette.placeholderText
                        linkColor: palette.accent
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                        maximumLineCount: row.expanded ? 200 : 1
                        elide: Text.ElideRight
                        onLinkActivated: link => tab.linkRequested(link)
                        HoverHandler {
                            enabled: parent.hoveredLink !== ""
                            cursorShape: Qt.PointingHandCursor
                        }
                    }
                    // Its whole text, or one line again, without opening it.
                    ControlButton {
                        id: expandRow
                        objectName: "notifExpand"
                        visible: (bodyText.truncated || row.expanded) && hover.hovered
                        anchors.right: configureRow.shown ? configureRow.left : removeRow.left
                        anchors.rightMargin: 2
                        y: 22
                        width: 20
                        height: 20
                        iconSize: 13
                        iconName: row.expanded ? "go-up" : "go-down"
                        iconColor: palette.placeholderText
                        onClicked: row.expand(!row.expanded)
                    }
                    // The same as on its popup (NotificationCard): what happens to ones like it.
                    // Only while the island hosts them, as it's the island that follows the rules.
                    ControlButton {
                        id: configureRow
                        readonly property bool shown: tab.settings !== null
                        objectName: "notifConfigure"
                        visible: shown && (hover.hovered || row.rulesOpen)
                        anchors.right: removeRow.left
                        anchors.rightMargin: 2
                        y: 22
                        width: 20
                        height: 20
                        iconSize: 13
                        iconName: "configure"
                        iconColor: row.rulesOpen ? palette.windowText : palette.placeholderText
                        onClicked: rulesMenu.toggle(row.modelData, configureRow)
                    }
                    RemoveButton {
                        id: removeRow
                        objectName: "notifRemove"
                        visible: hover.hovered
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        y: 22
                        onClicked: tab.removeRequested(row.modelData.id)
                    }
                    // Its buttons, for as long as they work.
                    NotificationButtons {
                        id: rowButtons
                        objectName: "notifButtons"
                        visible: any
                        x: 22
                        y: row.textBottom
                        width: parent.width - 30
                        height: implicitHeight
                        note: row.note || ({})
                        onReplyingChanged: {
                            if (replying)
                                tab.replyingId = row.modelData.id
                            else if (tab.replyingId === row.modelData.id)
                                tab.replyingId = ""
                        }
                        Component.onDestruction: if (tab.replyingId === row.modelData.id) tab.replyingId = ""
                        onActionClicked: key => tab.actionClicked(row.modelData.id, row.modelData.hostId, key)
                        onReplied: text => tab.replied(row.modelData.id, row.modelData.hostId, text)
                    }
                }
            }
        }
    }
}
