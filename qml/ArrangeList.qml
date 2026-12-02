import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "logic.js" as L

// Rows in titled groups, top to bottom. Drag a row by its handle to another place, in its group or
// another one. With checkable, each row has a check box too.
Item {
    id: list
    implicitWidth: column.implicitWidth
    implicitHeight: column.implicitHeight

    // [{ key, title }], in order.
    property var groups: []
    // [{ key, label }]: what a key is called.
    property var items: []
    // { group: [keys] }, in order.
    property var placement: ({})
    property bool checkable: true
    // Starts the objectNames of its rows and their parts.
    readonly property string names: objectName || "arrange"
    // Keys whose box is ticked, and those whose box can't be changed just now.
    property var checkedKeys: []
    property var disabledKeys: []
    // A new placement, after a drop; a box ticked or cleared.
    signal arranged(var placement)
    signal toggled(string key, bool on)

    // A header for each group, then its rows, or a line saying it's empty.
    readonly property var entries: {
        const out = []
        for (const g of groups) {
            out.push({ kind: "header", group: g.key, title: g.title })
            const keys = placement[g.key] || []
            if (keys.length === 0)
                out.push({ kind: "empty", group: g.key })
            for (const key of keys)
                out.push({ kind: "row", group: g.key, key: key })
        }
        return out
    }
    function labelOf(key) {
        const item = items.find(i => i.key === key)
        return item ? item.label : key
    }

    // While a row is dragged: its key, where the pointer is and where it took hold of the row
    // (both in this list), and where the row would go.
    property string dragging: ""
    property real dragY: 0
    property real grabY: 0
    readonly property var drop: dragging !== "" ? slotAt(dragY) : null

    // The group and place a row dropped at y goes to, and where the line showing it is drawn.
    function slotAt(y) {
        let group = groups.length ? groups[0].key : ""
        let index = 0
        let lineY = 0
        for (let i = 0; i < entries.length; ++i) {
            const e = entries[i]
            const it = rows.itemAt(i)
            if (!it || e.key === dragging)
                continue
            if (e.kind === "header") {
                // Above the middle of the next group's title, it stays at the end of the one before.
                if (i > 0 && y < it.y + it.height / 2)
                    break
                group = e.group
                index = 0
                lineY = it.y + it.height
            } else if (e.kind === "empty") {
                lineY = it.y + it.height / 2
            } else {
                if (y < it.y + it.height / 2) {
                    lineY = it.y
                    break
                }
                index++
                lineY = it.y + it.height
            }
        }
        return { group: group, index: index, y: lineY }
    }
    function startDrag(key, y) {
        dragging = key
        grabY = y
        dragY = y
    }
    function endDrag() {
        const to = drop
        const key = dragging
        dragging = ""
        if (to && key)
            arranged(L.arrangeMove(placement, key, to.group, to.index))
    }

    Column {
        id: column
        Repeater {
            id: rows
            model: list.entries
            delegate: Item {
                id: entry
                required property var modelData
                required property int index
                readonly property bool lifted: modelData.kind === "row" && list.dragging === modelData.key
                objectName: modelData.kind === "row" ? list.names + "Row-" + modelData.key
                          : modelData.kind === "header" ? list.names + "Group-" + modelData.group : ""
                width: content.implicitWidth
                height: modelData.kind === "header" ? title.implicitHeight + (index > 0 ? Kirigami.Units.largeSpacing : 0) + 4
                      : modelData.kind === "empty" ? emptyText.implicitHeight + 8
                      : Math.max(box.implicitHeight, Kirigami.Units.iconSizes.small + 8)
                z: lifted ? 2 : 0
                opacity: lifted ? 0.75 : 1
                transform: Translate { y: entry.lifted ? list.dragY - list.grabY : 0 }

                Row {
                    id: content
                    height: parent.height
                    spacing: Kirigami.Units.smallSpacing

                    QQC.Label {
                        id: title
                        visible: entry.modelData.kind === "header"
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        text: entry.modelData.title || ""
                        font.weight: Font.DemiBold
                    }
                    QQC.Label {
                        id: emptyText
                        visible: entry.modelData.kind === "empty"
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: Kirigami.Units.iconSizes.small + Kirigami.Units.smallSpacing
                        text: "Nothing here: drag something in"
                        opacity: 0.6
                        font: Kirigami.Theme.smallFont
                    }
                    Kirigami.Icon {
                        objectName: list.names + "Handle-" + (entry.modelData.key || "")
                        visible: entry.modelData.kind === "row"
                        anchors.verticalCenter: parent.verticalCenter
                        width: Kirigami.Units.iconSizes.small
                        height: width
                        source: "handle-sort"
                        fallback: "drag-handle-symbolic"
                        opacity: handleArea.containsMouse || entry.lifted ? 1 : 0.6
                        MouseArea {
                            id: handleArea
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: entry.lifted ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            onPressed: mouse => list.startDrag(entry.modelData.key, mapToItem(list, mouse.x, mouse.y).y)
                            onPositionChanged: mouse => {
                                if (entry.lifted)
                                    list.dragY = mapToItem(list, mouse.x, mouse.y).y
                            }
                            onReleased: list.endDrag()
                            onCanceled: list.dragging = ""
                        }
                        QQC.ToolTip.visible: handleArea.containsMouse && !entry.lifted
                        QQC.ToolTip.text: "Drag to move"
                        QQC.ToolTip.delay: 600
                    }
                    QQC.CheckBox {
                        id: box
                        objectName: list.names + "Box-" + (entry.modelData.key || "")
                        visible: entry.modelData.kind === "row" && list.checkable
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.kind === "row" ? list.labelOf(entry.modelData.key) : ""
                        enabled: !list.disabledKeys.includes(entry.modelData.key)
                        checked: list.checkedKeys.includes(entry.modelData.key)
                        onToggled: list.toggled(entry.modelData.key, checked)
                    }
                    QQC.Label {
                        visible: entry.modelData.kind === "row" && !list.checkable
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.kind === "row" ? list.labelOf(entry.modelData.key) : ""
                    }
                }
            }
        }
    }

    // Where the dragged row would land.
    Rectangle {
        objectName: list.names + "DropLine"
        visible: list.drop !== null
        y: list.drop ? list.drop.y - height / 2 : 0
        width: Math.max(column.width, 200)
        height: 2
        radius: 1
        color: Kirigami.Theme.highlightColor
        z: 3
    }
}
