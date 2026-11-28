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

    function device(desc, port, isDefault) {
        return { description: desc, ports: [{ description: port }], activePortIndex: 0, default: isDefault,
                 volume: 0.5 * full, muted: false, iconName: "audio-speakers", name: desc }
    }
    function app(name, volume) {
        return { name: name + " track", client: { name: name }, properties: { "application.icon_name": "" },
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
                outputs: [stage.device("Ryzen Speaker", "Speaker", true), stage.device("Ryzen Headphones", "Headphones", false)],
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
