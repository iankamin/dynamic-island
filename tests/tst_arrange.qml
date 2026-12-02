import QtQuick
import QtTest
import "../qml"
import "../qml/logic.js" as L

Item {
    id: stage
    width: 500
    height: 600

    Component {
        id: listComp
        ArrangeList {
            groups: [{ key: "a", title: "First" }, { key: "b", title: "Second" }, { key: "c", title: "Third" }]
            items: [{ key: "x", label: "Ex" }, { key: "y", label: "Why" }, { key: "z", label: "Zed" }]
            placement: ({ a: ["x", "y"], b: ["z"], c: [] })
            checkedKeys: ["x", "z"]
            disabledKeys: ["z"]
            // Applied as Settings would, so the next drag starts from it.
            onArranged: p => { placement = p; moves.push(JSON.stringify(p)) }
            onToggled: (key, on) => toggles.push(key + (on ? " on" : " off"))
            property var moves: []
            property var toggles: []
        }
    }

    TestCase {
        id: tc
        name: "Arrange"
        when: windowShown

        function make() {
            const list = tc.createTemporaryObject(listComp, stage)
            waitForRendering(list)
            return list
        }

        // Drags a row by its handle to the middle-height y of the list, a few steps at a time.
        function drag(list, key, y) {
            const handle = findChild(list, "arrangeHandle-" + key)
            const from = handle.mapToItem(list, handle.width / 2, handle.height / 2)
            mousePress(list, from.x, from.y)
            const steps = 6
            for (let i = 1; i <= steps; ++i)
                mouseMove(list, from.x, from.y + (y - from.y) * i / steps)
            mouseRelease(list, from.x, y)
            // The rows are made again for the new order; the old ones go on the next turn of the event loop.
            wait(20)
        }
        function middleOf(list, name) {
            const it = findChild(list, name)
            return it.mapToItem(list, 0, it.height / 2).y
        }

        function test_arrange_move() {
            const p = { a: ["x", "y"], b: ["z"] }
            compare(L.arrangeMove(p, "x", "a", 1), { a: ["y", "x"], b: ["z"] })
            compare(L.arrangeMove(p, "x", "b", 0), { a: ["y"], b: ["x", "z"] })
            compare(L.arrangeMove(p, "z", "a", 99), { a: ["x", "y", "z"], b: [] })
            compare(L.arrangeMove(p, "y", "c", 0), { a: ["x"], b: ["z"], c: ["y"] })
            // The original is left alone.
            compare(p, { a: ["x", "y"], b: ["z"] })
        }

        function test_arrangement_keeps_known_keys_once() {
            const d = { a: ["x", "y"], b: ["z"] }
            compare(L.arrangement(null, d), d)
            compare(L.arrangement({ a: ["z"], b: ["y", "x"] }, d), { a: ["z"], b: ["y", "x"] })
            // Unknown and repeated keys go; missing ones come back at their default group's end.
            compare(L.arrangement({ a: ["q", "y", "y"], b: [] }, d), { a: ["y", "x"], b: ["z"] })
            compare(L.arrangement({ b: "x" }, d), { a: ["x", "y"], b: ["z"] })
            compare(L.parseArrangement("{not json", d), d)
            compare(L.parseArrangement('{"b":["x"]}', d), { a: ["y"], b: ["x", "z"] })
        }

        function test_rows_follow_the_placement() {
            const list = make()
            const order = ["arrangeGroup-a", "arrangeRow-x", "arrangeRow-y", "arrangeGroup-b", "arrangeRow-z", "arrangeGroup-c"].map(n => findChild(list, n))
            for (let i = 1; i < order.length; ++i)
                verify(order[i].mapToItem(list, 0, 0).y > order[i - 1].mapToItem(list, 0, 0).y, order[i].objectName)
            compare(findChild(list, "arrangeBox-x").text, "Ex")
            compare(findChild(list, "arrangeBox-x").checked, true)
            compare(findChild(list, "arrangeBox-y").checked, false)
            compare(findChild(list, "arrangeBox-z").enabled, false)
        }

        function test_drag_within_a_group() {
            const list = make()
            // Below the middle of y: after it.
            drag(list, "x", middleOf(list, "arrangeRow-y") + 4)
            compare(list.placement, { a: ["y", "x"], b: ["z"], c: [] })
            compare(list.dragging, "")
            compare(findChild(list, "arrangeDropLine").visible, false)
        }

        function test_drag_to_another_group() {
            const list = make()
            // Above the middle of z: before it.
            drag(list, "y", middleOf(list, "arrangeRow-z") - 4)
            compare(list.placement, { a: ["x"], b: ["y", "z"], c: [] })
            // Into the empty one, and back to the top of the first.
            drag(list, "z", list.height - 4)
            compare(list.placement, { a: ["x"], b: ["y"], c: ["z"] })
            drag(list, "z", middleOf(list, "arrangeRow-x") - 4)
            compare(list.placement, { a: ["z", "x"], b: ["y"], c: [] })
            compare(list.moves.length, 3)
        }

        function test_drop_line_shows_where_it_goes() {
            const list = make()
            const handle = findChild(list, "arrangeHandle-x")
            const from = handle.mapToItem(list, handle.width / 2, handle.height / 2)
            mousePress(list, from.x, from.y)
            const target = middleOf(list, "arrangeRow-z") + 4
            for (let i = 1; i <= 6; ++i)
                mouseMove(list, from.x, from.y + (target - from.y) * i / 6)
            const line = findChild(list, "arrangeDropLine")
            compare(line.visible, true)
            compare(list.drop.group, "b")
            compare(list.drop.index, 1)
            const z = findChild(list, "arrangeRow-z")
            compare(line.y + line.height / 2, z.mapToItem(list, 0, z.height).y)
            mouseRelease(list, from.x, target)
            compare(list.placement.b, ["z", "x"])
        }

        function test_boxes_tick() {
            const list = make()
            mouseClick(findChild(list, "arrangeBox-y"))
            mouseClick(findChild(list, "arrangeBox-x"))
            compare(list.toggles, ["y on", "x off"])
        }
    }
}
