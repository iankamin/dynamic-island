import QtQuick
import QtTest
import "../qml"
import "../qml/logic.js" as L

Item {
    id: stage
    width: 860
    height: 360

    Component {
        id: playerComp
        QtObject {
            property int playbackStatus: L.Status.Playing
            property real position: 0
            property real length: 0
            property real rate: 1
            property real volume: 1
            property bool canSeek: true
            property bool canRaise: false
            property bool canGoNext: true
            property bool canGoPrevious: true
            property int shuffle: 0
            property int loopStatus: 0
            property string identity: "Browser"
            property string desktopEntry: ""
            property string iconName: ""
            property string track: "A video"
            property string artist: "Someone"
            property string album: ""
        }
    }
    Component { id: clockComp; LivePosition {} }
    Component {
        id: comp
        MusicPlayer { width: stage.width; height: stage.height }
    }

    TestCase {
        name: "MusicPlayer"
        when: windowShown

        function make(values) {
            const player = createTemporaryObject(playerComp, stage, values)
            const clock = clockComp.createObject(stage, { player: player })
            const view = createTemporaryObject(comp, stage, { player: player, clock: clock })
            view.Component.destruction.connect(() => clock.destroy())
            return { player: player, clock: clock, view: view }
        }

        function test_dragging_seeks() {
            const { player, clock, view } = make({ length: 200000000, position: 50000000 })
            const bar = findChild(view, "progress")
            compare(bar.enabled, true)
            compare(findChild(view, "progressLength").text, "3:20")
            compare(findChild(view, "progressTime").visible, true)
            waitForRendering(view)
            mouseClick(bar, bar.width / 2, bar.height / 2)
            verify(Math.abs(player.position - 100000000) < 5000000, player.position)
            verify(Math.abs(clock.value - player.position) < 1000000)
        }

        // As browsers report a video until its page says how long it is.
        function test_without_a_length_it_stays_where_it_is() {
            const { player, view } = make({ length: 0, position: 30000000 })
            const bar = findChild(view, "progress")
            waitForRendering(view)
            mouseClick(bar, bar.width / 2, bar.height / 2)
            mouseDrag(bar, 20, bar.height / 2, 200, 0)
            // Not back to the start.
            compare(player.position, 30000000)
            compare(bar.enabled, false)
            // Nor a time that could be wrong.
            compare(findChild(view, "progressTime").visible, false)
            compare(findChild(view, "progressLength").visible, false)
            // It works as soon as the length is known.
            player.length = 200000000
            compare(bar.enabled, true)
            compare(findChild(view, "progressTime").visible, true)
            mouseClick(bar, bar.width / 2, bar.height / 2)
            verify(player.position > 90000000, player.position)
        }

        function test_one_that_cant_seek_is_off() {
            const { view } = make({ length: 200000000, canSeek: false })
            compare(findChild(view, "progress").enabled, false)
            compare(findChild(view, "progressTime").visible, true)
        }
    }
}
