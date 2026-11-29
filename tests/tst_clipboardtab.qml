import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 860
    height: 360

    property var calls: []

    Component {
        id: comp
        ClipboardTab {
            width: 824
            height: 330
            onCopyRequested: id => stage.calls.push("copy " + id)
            onPinRequested: (id, on) => stage.calls.push("pin " + id + " " + on)
            onRemoveRequested: id => stage.calls.push("remove " + id)
            onClearRequested: stage.calls.push("clear")
            onManageRequested: stage.calls.push("manage")
        }
    }

    TestCase {
        name: "ClipboardTab"
        when: windowShown

        function make(items) {
            stage.calls = []
            const now = Date.now()
            return createTemporaryObject(comp, stage, {
                items: items !== undefined ? items : [
                    { id: "a", kind: "text", text: "Can we move the review to Monday?", pinned: false, time: now - 120000 },
                    { id: "b", kind: "link", text: "https://github.com/x/y", pinned: false, time: now - 540000 },
                    { id: "c", kind: "text", text: "Home address", pinned: true, time: now - 9e6 }
                ]
            })
        }

        function test_pinned_first_and_newest_selected() {
            const t = make()
            compare(findChild(t, "clipHeader-0").text, "Pinned")
            compare(t.selectedId, "a")
            compare(findChild(t, "clipPreview").text, "Can we move the review to Monday?")
            compare(findChild(t, "clipMeta").text, "Text · 33 characters · 2 min ago")
        }

        function test_times_stay_clear_of_the_scroll_bar() {
            const now = Date.now()
            const many = n => Array.from({ length: n }, (_, i) => ({ id: "n" + i, kind: "text", text: "A long line that was copied, number " + i + ", to fill the row", pinned: false, time: now - 600000 * (i + 1) }))
            const t = make(many(30))
            waitForRendering(t)
            const bar = findChild(t, "clipScrollBar")
            const time = findChild(t, "clipTime-n0")
            tryVerify(() => bar.size < 1 && bar.width > 0)
            const end = () => time.mapToItem(t, time.width, 0).x
            tryVerify(() => end() < bar.mapToItem(t, 0, 0).x, 1000, end() + " < " + bar.mapToItem(t, 0, 0).x)
            compare(findChild(t, "clipRow-n0").width, 400 - bar.width - 4)
            // Without a bar the rows take the whole width.
            t.items = many(2)
            tryVerify(() => findChild(t, "clipRow-n0").width === 400)
        }

        function test_click_row_previews_it() {
            const t = make()
            mouseClick(findChild(t, "clipRow-b"))
            compare(t.selectedId, "b")
            compare(findChild(t, "clipPreview").text, "https://github.com/x/y")
        }

        function test_actions_send_requests() {
            const t = make()
            mouseClick(findChild(t, "clipCopy"))
            mouseClick(findChild(t, "clipPin"))
            mouseClick(findChild(t, "clipDelete"))
            mouseClick(findChild(t, "clipClear"))
            compare(stage.calls, ["copy a", "pin a true", "remove a", "clear"])
            tryCompare(findChild(t, "clipToast"), "visible", true)
        }

        function test_read_only_offers_plasma_instead_of_changes() {
            const t = make()
            compare(findChild(t, "clipManage").visible, false)
            t.readOnly = true
            for (const name of ["clipPin", "clipDelete", "clipClear"])
                compare(findChild(t, name).visible, false, name)
            waitForRendering(t)
            mouseClick(findChild(t, "clipCopy"))
            mouseClick(findChild(t, "clipManage"))
            compare(stage.calls, ["copy a", "manage"])
        }

        function test_save_to_notes() {
            const now = Date.now()
            const t = make([
                { id: "a", kind: "text", text: "First line\nSecond line", pinned: false, time: now - 1000 },
                { id: "b", kind: "link", text: "https://github.com/x/y", pinned: false, time: now - 2000 },
                { id: "i", kind: "image", image: "", width: 4, height: 3, pinned: false, time: now - 3000 }
            ])
            t.readOnly = true
            const button = findChild(t, "clipSaveNote")
            const toast = findChild(t, "clipToastText")
            // Nowhere to save to: no button.
            compare(button.visible, false)
            let works = true
            t.saveNote = text => { stage.calls.push("note " + text); return works }
            compare(button.visible, true)
            waitForRendering(t)
            // It fits between Copy and Manage in Plasma.
            const x = i => i.mapToItem(t, 0, 0).x
            const copy = findChild(t, "clipCopy"), manage = findChild(t, "clipManage")
            verify(x(copy) + copy.width + 8 <= x(button), (x(copy) + copy.width + 8) + " <= " + x(button))
            compare(x(manage), x(button) + button.width + 8)

            // The whole text, and only one note however often it's clicked.
            mouseClick(button)
            mouseClick(button)
            compare(stage.calls, ["note First line\nSecond line"])
            compare(toast.text, "Saved to notes")
            compare(button.enabled, false)
            mouseClick(findChild(t, "clipRow-b"))
            compare(button.enabled, true)

            // A failed save says so and can be tried again.
            works = false
            mouseClick(button)
            compare(toast.text, "Couldn't save the note")
            compare(button.enabled, true)

            mouseClick(findChild(t, "clipRow-i"))
            compare(button.enabled, false)
            mouseClick(findChild(t, "clipRow-a"))
            mouseClick(copy)
            compare(toast.text, "Copied")
        }

        function test_copied_text_is_never_markup() {
            const t = make([{ id: "m", kind: "text", text: "<img src='http://127.0.0.1:9/x.png'><b>hi</b>", pinned: false, time: Date.now() }])
            const preview = findChild(t, "clipPreview")
            compare(preview.textFormat, Text.PlainText)
            compare(preview.text, "<img src='http://127.0.0.1:9/x.png'><b>hi</b>")
        }

        function test_pinned_item_offers_unpin() {
            const t = make()
            mouseClick(findChild(t, "clipRow-c"))
            compare(findChild(t, "clipPin").text, "Unpin")
            mouseClick(findChild(t, "clipPin"))
            compare(stage.calls, ["pin c false"])
        }

        function test_filter_and_search() {
            const t = make()
            mouseClick(findChild(t, "clipKind-link"))
            compare(t.selectedId, "b")
            compare(findChild(t, "clipRow-a"), null)
            mouseClick(findChild(t, "clipKind-all"))
            t.query = "address"
            compare(t.selectedId, "c")
            compare(findChild(t, "clipRow-a"), null)
        }

        function test_empty() {
            const t = make([])
            compare(findChild(t, "clipEmpty").visible, true)
            compare(findChild(t, "clipCopy").enabled, false)
        }
    }
}
