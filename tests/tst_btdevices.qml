import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 400
    height: 300

    Component {
        id: comp
        BluetoothDevices { x: 20; y: 20 }
    }

    TestCase {
        name: "BluetoothDevices"
        when: windowShown

        function test_lists_devices_and_battery() {
            const p = createTemporaryObject(comp, stage, { devices: [
                { name: "Noise Earbuds", icon: "audio-headset", battery: 80 },
                { name: "Toad One", icon: "input-mouse", battery: 9 },
                { name: "JBL Go 3", icon: "audio-card", battery: -1 }
            ] })
            p.open()
            tryCompare(p, "opened", true)
            compare(findChild(p.contentItem, "btBattery0").text, "80%")
            compare(findChild(p.contentItem, "btBattery1").text, "9%")
            compare(findChild(p.contentItem, "btBattery1").color, Qt.color("#ff6b6b"))
            compare(findChild(p.contentItem, "btBattery2").text, "—")
            compare(findChild(p.contentItem, "btNone").visible, false)
        }

        function test_nothing_connected() {
            const p = createTemporaryObject(comp, stage, { devices: [] })
            p.open()
            tryCompare(p, "opened", true)
            verify(findChild(p.contentItem, "btNone").visible)
        }

        // Under the connected ones, the paired ones: a click connects one. Then a button to pair one.
        function test_paired_devices_and_pairing() {
            const p = createTemporaryObject(comp, stage, { devices: [{ name: "Noise Earbuds", icon: "audio-headset", battery: 80 }],
                                                           paired: [{ path: "/d/kb", name: "Keyboard", icon: "input-keyboard" },
                                                                    { path: "/d/sp", name: "JBL Go 3", icon: "audio-speakers" }] })
            const asked = []
            p.connectRequested.connect(path => asked.push(path))
            p.pairRequested.connect(() => asked.push("pair"))
            p.open()
            tryCompare(p, "opened", true)
            compare(findChild(p.contentItem, "btNonePaired").visible, false)
            const first = findChild(p.contentItem, "btPaired0"), device = findChild(p.contentItem, "btDevice0")
            verify(first.mapToItem(null, 0, 0).y > device.mapToItem(null, 0, 0).y)
            compare(findChild(p.contentItem, "btPairedState0").text, "Connect")
            mouseClick(first)
            compare(asked, ["/d/kb"])
            p.connecting = ["/d/kb"]
            compare(findChild(p.contentItem, "btPairedState0").text, "Connecting…")
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(first)
            compare(asked, ["/d/kb"])
            // The button is last.
            const pair = findChild(p.contentItem, "btPair")
            verify(pair.mapToItem(null, 0, 0).y > findChild(p.contentItem, "btPaired1").mapToItem(null, 0, 0).y)
            mouseClick(pair)
            compare(asked, ["/d/kb", "pair"])
            p.paired = []
            compare(findChild(p.contentItem, "btNonePaired").visible, true)
        }

        function test_closes_on_click_outside() {
            const p = createTemporaryObject(comp, stage, { devices: [] })
            p.open()
            tryCompare(p, "opened", true)
            mouseClick(stage, 390, 290)
            tryCompare(p, "visible", false)
        }
    }
}
