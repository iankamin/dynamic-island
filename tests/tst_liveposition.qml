import QtQuick
import QtTest
import "../qml"
import "../qml/logic.js" as L

TestCase {
    id: tc
    name: "LivePosition"

    // A player like Spotifry: Plasma's copy of its position only changes on a seek.
    Component {
        id: playerComp
        QtObject {
            property int playbackStatus: L.Status.Playing
            property real length: 191000000
            property string track: "Finesse"
            property real position: 4000000
        }
    }
    Component {
        id: clockComp
        LivePosition {}
    }

    // Plasma's copy stays at 4 s; the clock must not fall back to it.
    function test_waking_up_keeps_the_count() {
        const p = createTemporaryObject(playerComp, tc)
        const c = createTemporaryObject(clockComp, tc, { player: p })
        tryVerify(() => c.value >= 4000000)
        c.base = 120000000
        c.at = Date.now()
        c.active = false
        c.active = true
        wait(250)
        verify(c.value >= 120000000)
    }

    function test_pause_and_play_keep_the_count() {
        const p = createTemporaryObject(playerComp, tc)
        const c = createTemporaryObject(clockComp, tc, { player: p })
        tryVerify(() => c.value >= 4000000)
        c.base = 120000000
        c.at = Date.now()
        wait(300)
        p.playbackStatus = L.Status.Paused
        const held = c.value
        verify(held >= 120300000)
        wait(300)
        compare(c.value, held)
        p.playbackStatus = L.Status.Playing
        tryVerify(() => c.value >= held + 250000)
    }

    // Like Plasma's browser integration after the browser paused the video: it still says it plays.
    function test_a_player_that_says_it_plays_but_stays_put_holds_still() {
        const p = createTemporaryObject(playerComp, tc)
        const c = createTemporaryObject(clockComp, tc, { player: p })
        tryVerify(() => c.value >= 4000000)
        c.read(100000000)
        compare(c.stalled, false)
        wait(300)
        c.read(100000000)
        compare(c.stalled, true)
        const held = c.value
        compare(held, 100000000)
        wait(300)
        compare(c.value, held)
        // Each read of the same position leaves it there, instead of counting on and jumping back.
        c.read(100000000)
        compare(c.value, held)
        // Moving again, it counts again.
        c.read(102000000)
        compare(c.stalled, false)
        tryVerify(() => c.value >= 102000000 + 200000)
    }

    function test_a_playing_player_read_as_it_moves_keeps_counting() {
        const p = createTemporaryObject(playerComp, tc)
        const c = createTemporaryObject(clockComp, tc, { player: p })
        tryVerify(() => c.value >= 4000000)
        c.read(10000000)
        wait(200)
        c.read(12000000)
        compare(c.stalled, false)
        tryVerify(() => c.value > 12100000)
        // Paused, reading the same twice is only right.
        p.playbackStatus = L.Status.Paused
        c.read(20000000)
        c.read(20000000)
        compare(c.stalled, false)
        compare(c.value, 20000000)
        // A new song starts afresh.
        p.playbackStatus = L.Status.Playing
        c.read(30000000)
        c.read(30000000)
        compare(c.stalled, true)
        p.track = "Another"
        p.trackChanged()
        tryCompare(c, "stalled", false)
    }

    function test_a_seek_takes_the_players_position() {
        const p = createTemporaryObject(playerComp, tc)
        const c = createTemporaryObject(clockComp, tc, { player: p })
        p.position = 150000000
        tryVerify(() => c.value >= 150000000)
    }

    function test_move_to_after_a_seek() {
        const p = createTemporaryObject(playerComp, tc)
        const c = createTemporaryObject(clockComp, tc, { player: p })
        tryVerify(() => c.value >= 4000000)
        c.moveTo(90000000)
        verify(c.value >= 90000000)
    }

    function test_counts_at_the_players_speed() {
        const c = createTemporaryObject(clockComp, tc, { player: { playbackStatus: L.Status.Playing, length: 0, position: 5000000, rate: 3 } })
        tryVerify(() => c.value >= 5000000)
        const from = c.value
        wait(1000)
        verify(c.value - from >= 2000000, String(c.value - from))
    }

    function test_a_plain_player_counts() {
        const c = createTemporaryObject(clockComp, tc, { player: { playbackStatus: L.Status.Playing, length: 0, position: 5000000 } })
        tryVerify(() => c.value >= 5000000)
    }
}
