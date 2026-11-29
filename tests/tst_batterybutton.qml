import QtQuick
import QtQuick.Controls as QQC
import QtTest
import "../qml"

Item {
    id: stage
    width: 400
    height: 160

    Component {
        id: comp
        BatteryButton {
            x: 150
            y: 80
            battery: 81
            canSwitch: true
            profile: "power-saver"
            property int clicks: 0
            onClicked: {
                clicks++
                profile = profile === "power-saver" ? "balanced" : "performance"
            }
        }
    }

    TestCase {
        name: "BatteryButton"
        when: windowShown

        function init() { mouseMove(stage, 1, 1) }

        function test_icon_and_percentage_both_switch() {
            const b = createTemporaryObject(comp, stage)
            waitForRendering(b)
            const icon = findChild(b, "batteryIcon")
            compare(findChild(b, "batteryPercent").text, "81%")
            compare(icon.source, "battery-080-profile-powersave")
            mouseClick(icon)
            compare(b.clicks, 1)
            compare(icon.source, "battery-080")
            mouseClick(findChild(b, "batteryPercent"))
            compare(b.clicks, 2)
            compare(icon.source, "battery-080-profile-performance")
        }

        function test_tooltip_names_the_profile_and_stays_after_a_click() {
            const b = createTemporaryObject(comp, stage)
            waitForRendering(b)
            mouseMove(b, b.width / 2, b.height / 2)
            tryCompare(b.QQC.ToolTip, "visible", true, 2000)
            compare(b.QQC.ToolTip.text, "Power Save")
            mouseClick(b)
            compare(b.QQC.ToolTip.text, "Balanced")
            wait(400)
            compare(b.QQC.ToolTip.visible, true)
            compare(b.QQC.ToolTip.toolTip.opened, true)
        }

        function test_nothing_to_switch_to() {
            const b = createTemporaryObject(comp, stage, { canSwitch: false, profile: "" })
            waitForRendering(b)
            mouseClick(b)
            compare(b.clicks, 0)
            compare(b.tip, "")
            compare(findChild(b, "batteryIcon").source, "battery-080")
        }

        function test_failure_is_shown() {
            const b = createTemporaryObject(comp, stage)
            waitForRendering(b)
            mouseClick(b)
            b.showFailed()
            compare(b.tip, "Couldn't change the power profile")
            // The next click starts over.
            mouseClick(b)
            compare(b.tip, "Performance")
        }
    }
}
