import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 860
    height: 360

    readonly property real full: 65536
    // Fakes are copied when passed between var properties, so changes are recorded here by name.
    property var changes: ({})

    function device(desc, port, isDefault, index) {
        return { index: index === undefined ? -1 : index, description: desc, ports: [{ description: port }], activePortIndex: 0, default: isDefault,
                 volume: 0.5 * full, muted: false, iconName: "audio-speakers", name: desc }
    }
    function app(name, volume, output) {
        return { deviceIndex: output === undefined ? 1 : output, name: name + " track", client: { name: name }, properties: { "application.icon_name": "" },
                 volume: volume * full, muted: false, corked: false, virtualStream: false }
    }

    Component {
        id: comp
        Mixer { width: 824; height: 330 }
    }

    TestCase {
        name: "Mixer"
        when: windowShown

        function make(apps) {
            stage.changes = {}
            const record = (d, key, v) => { stage.changes[d.name + "." + key] = v }
            return createTemporaryObject(comp, stage, {
                setDefault: d => record(d, "default", true),
                setVolume: (d, v) => record(d, "volume", v),
                setMuted: (d, m) => record(d, "muted", m),
                setOutput: (a, d) => record(a, "output", d.index),
                outputs: [stage.device("Ryzen Speaker", "Speaker", true, 1), stage.device("Ryzen Headphones", "Headphones", false, 2)],
                inputs: [stage.device("Ryzen Digital Microphone", "Digital Microphone", true)],
                apps: apps === undefined ? [stage.app("Brave", 1), stage.app("Spotify", 0.6)] : apps
            })
        }

        Component {
            id: liveDevice
            QtObject {
                property real volume: 32768
                property bool muted: false
                property string name: "Speaker"
            }
        }

        function test_zero_mutes_and_turning_up_unmutes() {
            const dev = createTemporaryObject(liveDevice, stage)
            const mixer = createTemporaryObject(comp, stage, { setMuted: (d, m) => d.muted = m, outputs: [], inputs: [], apps: [] })
            mixer.setVolume(dev, 0)
            compare(dev.volume, 0)
            compare(dev.muted, true)
            // Turning it up from 0 unmutes.
            mixer.setVolume(dev, 20000)
            compare(dev.muted, false)
            // Turning it down without reaching 0 leaves mute alone.
            dev.muted = true
            mixer.setVolume(dev, 10000)
            compare(dev.muted, true)
        }

        function test_switch_output() {
            const m = make()
            const list = findChild(m, "outputList")
            compare(findChild(m, "outputCurrent").text, "Speaker")
            compare(list.visible, false)
            mouseClick(findChild(m, "outputMenu"))
            compare(list.visible, true)
            compare(findChild(m, "inputList").visible, false)
            tryVerify(() => findChild(list, "output-1") !== null)
            waitForRendering(m)
            compare(findChild(findChild(list, "output-0"), "deviceCheck").visible, true)
            compare(findChild(findChild(list, "output-1"), "deviceCheck").visible, false)
            mouseClick(findChild(list, "output-1"))
            compare(stage.changes["Ryzen Headphones.default"], true)
            compare(list.visible, false)
        }

        function test_menus_list_every_device() {
            const m = make()
            const virtual = { description: "Easy Effects Sink", ports: [], activePortIndex: -1, default: false, volume: 0, muted: false, iconName: "", name: "ee", virtualDevice: true }
            m.outputs = [stage.device("Radeon HD Audio Controller Digital Stereo (HDMI 1) [Office screen]", "HDMI / DisplayPort 1", true), virtual]
            m.inputs = [stage.device("Ryzen Digital Microphone", "Digital Microphone", true), Object.assign({}, virtual, { description: "Virtual Mic", name: "vm" })]
            mouseClick(findChild(m, "outputMenu"))
            const outputs = findChild(m, "outputRows")
            tryCompare(outputs, "count", 2)
            tryVerify(() => findChild(outputs, "output-1") !== null)
            compare(findChild(findChild(outputs, "output-0"), "deviceName").text, "Radeon HD Audio Controller Digital Stereo (HDMI 1) [Office screen]")
            compare(findChild(findChild(outputs, "output-1"), "deviceName").text, "Easy Effects Sink")
            // A press elsewhere only puts the list away.
            mouseClick(findChild(m, "outputMenu"))
            compare(findChild(m, "outputList").visible, false)
            mouseClick(findChild(m, "inputMenu"))
            const inputs = findChild(m, "inputRows")
            tryVerify(() => findChild(inputs, "input-1") !== null)
            waitForRendering(m)
            mouseClick(findChild(inputs, "input-1"))
            compare(stage.changes["vm.default"], true)
        }

        function test_long_menus_stay_inside_the_mixer_and_scroll() {
            const m = make()
            const many = kind => Array.from({ length: 12 }, (x, i) => stage.device(kind + " " + i, kind, i === 0))
            m.outputs = many("Out")
            m.inputs = many("In")
            for (const kind of ["output", "input"]) {
                mouseClick(findChild(m, kind + "Menu"))
                const list = findChild(m, kind + "List")
                compare(list.visible, true)
                verify(list.y >= 0, kind + " starts at " + list.y)
                verify(list.y + list.height <= m.height, kind + " ends at " + (list.y + list.height))
                verify(list.height >= 100, kind + " is " + list.height)
                const rows = findChild(m, kind + "Rows")
                verify(rows.contentHeight > rows.height)
                mouseClick(findChild(m, kind + "Menu"))
                compare(list.visible, false)
            }
        }

        function test_pick_an_output_for_an_app() {
            const m = make([stage.app("Brave", 1, 1), stage.app("Spotify", 0.6, 2)])
            const usual = findChild(m, "appOutput-0")
            const moved = findChild(m, "appOutput-1")
            compare(usual.own, null)
            compare(moved.own.name, "Ryzen Headphones")
            // Amber, the colour of new notifications, only for the one that isn't on the default output.
            verify(Qt.colorEqual(moved.color, "#ffb340"))
            verify(!Qt.colorEqual(usual.color, "#ffb340"))

            mouseClick(usual)
            let rows = findChild(m, "appOutput0Rows")
            tryCompare(rows, "count", 2)
            tryVerify(() => findChild(rows, "appOutput0-1") !== null)
            waitForRendering(m)
            compare(findChild(findChild(rows, "appOutput0-0"), "deviceName").text, "Default · Ryzen Speaker")
            compare(findChild(findChild(rows, "appOutput0-0"), "deviceCheck").visible, true)
            compare(findChild(findChild(rows, "appOutput0-1"), "deviceCheck").visible, false)
            mouseClick(findChild(rows, "appOutput0-1"))
            compare(stage.changes["Brave track.output"], 2)
            compare(findChild(m, "appOutput0List").visible, false)

            mouseClick(moved)
            rows = findChild(m, "appOutput1Rows")
            tryVerify(() => findChild(rows, "appOutput1-1") !== null)
            waitForRendering(m)
            compare(findChild(findChild(rows, "appOutput1-0"), "deviceCheck").visible, false)
            compare(findChild(findChild(rows, "appOutput1-1"), "deviceCheck").visible, true)
            // Back to the default.
            mouseClick(findChild(rows, "appOutput1-0"))
            compare(stage.changes["Spotify track.output"], 1)
        }

        function test_app_output_list_stays_inside_the_mixer() {
            const m = make([stage.app("A", 1), stage.app("B", 1), stage.app("C", 1), stage.app("D", 1), stage.app("E", 1), stage.app("F", 1)])
            m.outputs = Array.from({ length: 10 }, (x, i) => stage.device("Out " + i, "Out", i === 0, i + 1))
            for (const i of [0, 5]) {
                mouseClick(findChild(m, "appOutput-" + i))
                const list = findChild(m, "appOutput" + i + "List")
                compare(list.visible, true)
                verify(list.x >= 0 && list.x + list.width <= m.width, i + ": x " + list.x)
                verify(list.y >= 0 && list.y + list.height <= m.height, i + ": y " + list.y)
                verify(list.height >= 100, i + ": height " + list.height)
                mouseClick(m, 2, m.height - 2)
                compare(list.visible, false)
            }
        }

        function test_app_icon_mutes() {
            const m = make()
            mouseClick(findChild(m, "appMute-1"))
            compare(stage.changes["Spotify track.muted"], true)
        }

        function test_every_output_in_use_has_its_volume() {
            const m = make([stage.app("Brave", 1, 1), stage.app("Spotify", 0.6, 1)])
            compare(findChild(m, "otherOutput-0"), null)
            m.apps = [stage.app("Brave", 1, 1), stage.app("Spotify", 0.6, 2)]
            tryVerify(() => findChild(m, "otherOutput-0") !== null)
            compare(findChild(findChild(m, "otherOutput-0"), "otherOutputName").text, "Headphones")
            compare(findChild(m, "otherOutput-1"), null)
            waitForRendering(m)
            const slider = findChild(m, "otherVolume-0")
            mouseClick(slider, slider.width, slider.height / 2)
            fuzzyCompare(stage.changes["Ryzen Headphones.volume"], stage.full, 1)
            mouseClick(findChild(m, "otherMute-0"))
            compare(stage.changes["Ryzen Headphones.muted"], true)
        }

        function test_many_outputs_in_use_scroll() {
            const m = make([])
            const area = findChild(m, "mixerDevices")
            verify(!area.interactive)
            m.outputs = Array.from({ length: 7 }, (x, i) => stage.device("Out " + i, "Out", i === 0, i + 1))
            m.apps = m.outputs.map((o, i) => stage.app("App " + i, 1, i + 1))
            tryVerify(() => area.interactive)
            verify(area.contentHeight > m.height)
        }

        function test_no_devices() {
            const m = make()
            mouseClick(findChild(m, "outputMenu"))
            compare(findChild(m, "outputList").visible, true)
            m.outputs = []
            compare(findChild(m, "outputList").visible, false)
            compare(findChild(m, "outputCurrent").text, "No outputs")
            mouseClick(findChild(m, "outputMenu"))
            compare(findChild(m, "outputList").visible, false)
        }

        function test_scroll_system_volume() {
            const m = make()
            const slider = findChild(m, "outputVolume")
            mouseWheel(slider, slider.width / 2, slider.height / 2, 0, 120)
            fuzzyCompare(stage.changes["Ryzen Speaker.volume"], 0.55 * stage.full, 1)
        }

        function test_mute_output() {
            const m = make()
            mouseClick(findChild(m, "outputMute"))
            compare(stage.changes["Ryzen Speaker.muted"], true)
        }

        function test_drag_app_volume() {
            const m = make()
            const slider = findChild(m, "appVolume-1")
            mouseClick(slider, slider.width, slider.height / 2)
            fuzzyCompare(stage.changes["Spotify track.volume"], stage.full, 1)
        }

        function test_reset_apps() {
            const m = make()
            mouseClick(findChild(m, "resetApps"))
            compare(stage.changes["Spotify track.volume"], stage.full)
        }

        function test_no_apps() {
            const m = make([])
            compare(findChild(m, "noApps").visible, true)
        }
    }
}
