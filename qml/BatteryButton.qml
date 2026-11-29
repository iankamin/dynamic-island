import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "logic.js" as L

// The panel's battery level, with the power profile's symbol in the icon's corner. Clicking the
// icon or the percentage asks for the next profile, where there's more than one.
Rectangle {
    id: button

    property int battery: -1
    property bool charging: false
    // "power-saver", "balanced" or "performance"; empty when this computer has none.
    property string profile: ""
    property bool canSwitch: false
    // The last switch didn't work; the tooltip says so for a few seconds, or until the next click.
    readonly property bool failed: failedTimer.running
    readonly property string tip: failed ? "Couldn't change the power profile" : L.profileName(profile)
    signal clicked()
    function showFailed() { failedTimer.restart() }

    width: battRow.implicitWidth + 20
    height: 30
    radius: 15
    color: canSwitch && area.containsMouse ? palette.button : palette.base

    Timer {
        id: failedTimer
        interval: 4000
    }

    Row {
        id: battRow
        anchors.centerIn: parent
        spacing: 5
        Kirigami.Icon {
            objectName: "batteryIcon"
            anchors.verticalCenter: parent.verticalCenter
            // Breeze draws these at 22; the corner symbol is hard to make out any smaller.
            width: 22
            height: 22
            source: L.batteryIcon(button.battery, button.charging, button.profile)
            // For icon themes without the profile versions.
            fallback: L.batteryIcon(button.battery, button.charging, "")
            color: palette.windowText
            isMask: true
        }
        Text {
            objectName: "batteryPercent"
            anchors.verticalCenter: parent.verticalCenter
            text: button.battery + "%"
            color: palette.windowText
            font.pixelSize: 12
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: button.canSwitch ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (!button.canSwitch)
                return
            failedTimer.stop()
            button.clicked()
        }
    }

    QQC.ToolTip.visible: area.containsMouse && tip !== ""
    QQC.ToolTip.text: tip
    QQC.ToolTip.delay: 300
}
