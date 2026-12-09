import QtQuick
import org.kde.kirigami as Kirigami
import "logic.js" as L

// What happens to notifications like this one: KDE's settings for the app it's from, and the
// island's own for its title from that app. A title only gets what its app allows, so its switches
// show both together. Changes go out as signals (Main.qml turns an app's on with a title's).
Item {
    id: rules

    // desktopEntry, service, app, appIcon or icon, and title.
    property var note: ({})
    // AppNotifySettings.load() for the app, and L.noteRule() for the title.
    property var appValues: ({})
    property var titleValues: ({})
    // Whether KDE's own page for the app can be opened, for its sounds and events.
    property bool canOpenSettings: false

    signal appToggled(string option, bool on)
    signal titleToggled(string option, bool on)
    signal settingsRequested()

    readonly property string appName: appValues.other ? "Other Applications" : (appValues.name || note.app || note.desktopEntry || "")
    implicitHeight: column.implicitHeight

    // Clicks between the switches stay here, instead of opening the notification underneath.
    MouseArea { anchors.fill: parent }

    Column {
        id: column
        width: rules.width
        spacing: 2

        Heading {
            objectName: "rulesApp"
            icon: rules.appValues.other ? "applications-other" : L.iconSource(rules.note.appIcon || rules.note.desktopEntry || rules.note.icon || "")
            text: rules.appName
        }
        Repeater {
            model: L.NOTE_RULES
            delegate: RuleSwitch {
                required property var modelData
                objectName: "rulesApp-" + modelData.key
                text: modelData.label
                on: L.noteAppAllows(rules.appValues, modelData.key)
                onSwitched: on => rules.appToggled(modelData.key, on)
            }
        }

        Item { width: 1; height: 6 }
        Heading {
            objectName: "rulesTitle"
            icon: "dialog-messages"
            text: rules.note.title || ""
            hint: "Notifications with this title from this app, as the island handles them"
        }
        Repeater {
            model: L.NOTE_RULES
            delegate: RuleSwitch {
                required property var modelData
                objectName: "rulesTitle-" + modelData.key
                text: modelData.label
                on: L.noteAppAllows(rules.appValues, modelData.key) && rules.titleValues[modelData.key] !== false
                onSwitched: on => rules.titleToggled(modelData.key, on)
            }
        }

        Text {
            objectName: "rulesMore"
            visible: rules.canOpenSettings
            topPadding: 6
            text: "Sounds and more in System Settings…"
            color: palette.accent
            font.pixelSize: 11
            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                onClicked: rules.settingsRequested()
            }
        }
    }

    component Heading: Column {
        id: heading
        property string icon
        property string text
        property string hint
        width: rules.width
        spacing: 1
        Row {
            spacing: 6
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                source: heading.icon
                fallback: "preferences-desktop-notification"
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, rules.width - 22)
                text: heading.text
                textFormat: Text.PlainText
                color: palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }
        Text {
            visible: text !== ""
            width: rules.width
            text: heading.hint
            color: palette.placeholderText
            font.pixelSize: 10
            wrapMode: Text.Wrap
        }
    }

    // A label and a switch in the accent colour, as in the app's menu (NotificationSettingsMenu).
    // Its state follows `on`; a flip goes out as switched().
    component RuleSwitch: Item {
        id: row
        property string text
        property bool on
        signal switched(bool on)
        width: rules.width
        height: 28
        Text {
            anchors.left: parent.left
            anchors.leftMargin: 22
            anchors.right: track.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: row.text
            color: palette.windowText
            font.pixelSize: 12
            elide: Text.ElideRight
        }
        Rectangle {
            id: track
            objectName: "ruleToggle"
            readonly property bool checked: row.on
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 16
            radius: 8
            color: row.on ? palette.accent : palette.dark
            Behavior on color { ColorAnimation { duration: 120 } }
            Rectangle {
                x: row.on ? parent.width - width - 2 : 2
                y: 2
                width: 12
                height: 12
                radius: 6
                color: "white"
                Behavior on x { NumberAnimation { duration: 120 } }
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: row.switched(!row.on)
        }
    }
}
