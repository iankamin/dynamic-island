import QtQuick
import QtQuick.Controls as QQC
import "logic.js" as L

// The packages waiting for an update (UpdatesWatcher): official ones and Flatpaks on the left, AUR
// ones on the right. Each side's button updates only that side, in a terminal.
Item {
    id: tab

    // For each side, UpdatesWatcher's rows and how many there are, -1 before the first answer.
    property var packages: []
    property int count: -1
    property var aurPackages: []
    property int aurCount: -1
    // Whether paru or yay is there to check and update AUR packages.
    property bool aurHelper: false
    signal upgradeRequested()
    signal aurUpgradeRequested()
    signal linkRequested(string url)

    // "checking", "skips", "ok" or "failed" for each row's checksums, by its file and version. Only
    // rows that get shown are checked, each once while the tab is open, so the answers stay recent.
    property var checks: ({})
    // Calls done with the text, or null if it couldn't be fetched.
    property var fetch: function(url, done) {
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE)
                done(xhr.status === 200 ? xhr.responseText : null)
        }
        xhr.open("GET", url)
        // Qt says it's a browser (Mozilla/5.0), and both sites make browsers prove they aren't bots.
        xhr.setRequestHeader("User-Agent", "update-check/1.0")
        xhr.send()
    }
    function check(key, url, judge) {
        if (checks[key])
            return
        const set = state => checks = Object.assign({}, checks, { [key]: state })
        set("checking")
        fetch(url, text => set(judge(text)))
    }

    Side {
        name: "updates"
        title: "Official"
        packages: tab.packages
        status: L.updatesText(tab.count)
        button: "Update now"
        toolTip: "Opens a terminal that only asks for your password, unless the update stops"
                 + (tab.packages.some(p => p.flatpak) ? ".\nFlatpaks come last, and get any new permissions they need without asking." : "")
        diffTip: "What changed in how Arch builds it, on Arch's GitLab"
        judge: L.srcinfoChecksums
        skipsTip: "Arch doesn't check the checksum of something it's built from.\nBy default, pacman still checks the finished package's signature."
        onClicked: tab.upgradeRequested()
    }
    Side {
        name: "aur"
        anchors.right: parent.right
        title: "AUR"
        packages: tab.aurPackages
        status: tab.aurHelper ? L.updatesText(tab.aurCount) : "needs paru or yay"
        button: "AUR Update"
        toolTip: "Opens a terminal that only asks for your password, unless the update stops.\nCheck what changed first: it doesn't show you."
        diffTip: "What changed since the version you have, on the AUR website.\nIf that can't be found, since your last review."
        judge: L.pkgbuildChecksums
        skipsTip: "Something it downloads isn't checked: look for SKIP in its PKGBUILD.\nThat's normal for Git sources and signature files."
        onClicked: tab.aurUpgradeRequested()
    }

    component Side: Item {
        id: side
        property string name
        property string title
        property string status
        property string button
        property string toolTip
        property string diffTip
        property string skipsTip
        // Turns the text of a row's source into a state for checks.
        property var judge
        property var packages: []
        signal clicked()
        width: (parent.width - 24) / 2
        height: parent.height

        Item {
            id: head
            width: parent.width
            height: 34
            Text {
                id: titleText
                anchors.verticalCenter: parent.verticalCenter
                text: side.title
                color: palette.windowText
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            Text {
                objectName: side.name + "Status"
                anchors.left: titleText.right
                anchors.leftMargin: 10
                anchors.baseline: titleText.baseline
                text: side.status
                color: palette.placeholderText
                font.pixelSize: 12
            }
            Pill {
                objectName: side.name + "Upgrade"
                visible: side.packages.length > 0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 32
                primary: true
                iconName: "system-software-update"
                text: side.button
                toolTip: side.toolTip
                onClicked: side.clicked()
            }
        }

        ListView {
            objectName: side.name + "List"
            anchors.top: head.bottom
            anchors.topMargin: 12
            anchors.bottom: parent.bottom
            width: parent.width
            clip: true
            spacing: 2
            model: side.packages
            QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property string checkKey: modelData.source ? modelData.source + " " + modelData.to : ""
                readonly property string checksums: checkKey ? tab.checks[checkKey] || "checking" : ""
                objectName: side.name + "Row" + index
                width: ListView.view.width - 10
                height: 44
                radius: 8
                color: index % 2 ? "transparent" : palette.base
                Component.onCompleted: if (checkKey) tab.check(checkKey, modelData.source, side.judge)

                Text {
                    id: nameText
                    x: 10
                    y: 6
                    width: (link.visible ? link.x : checksum.visible ? checksum.x : parent.width) - 20
                    text: row.modelData.name
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    id: link
                    objectName: side.name + "Link" + row.index
                    visible: !!row.modelData.link
                    anchors.right: checksum.visible ? checksum.left : parent.right
                    anchors.rightMargin: 10
                    anchors.baseline: nameText.baseline
                    text: row.modelData.diff ? "Diff" : "History"
                    color: linkArea.containsMouse ? Qt.lighter(palette.accent, 1.15) : palette.accent
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.underline: linkArea.containsMouse
                    MouseArea {
                        id: linkArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: tab.linkRequested(row.modelData.link)
                    }
                    QQC.ToolTip.visible: linkArea.containsMouse
                    QQC.ToolTip.text: row.modelData.diff ? side.diffTip : "Every change on the AUR website, as there's nothing to compare with"
                    QQC.ToolTip.delay: 500
                }
                Text {
                    id: checksum
                    objectName: side.name + "Checksum" + row.index
                    visible: text !== ""
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.baseline: nameText.baseline
                    // Flatpaks have no build file to check, so there's room to say what they are.
                    text: row.modelData.flatpak ? "Flatpak" : L.checksumText(row.checksums)
                    color: row.checksums === "skips" ? "#ff3b30" : palette.placeholderText
                    font.pixelSize: 11
                    font.weight: row.checksums === "skips" ? Font.Bold : Font.Normal
                    HoverHandler { id: checksumHover }
                    QQC.ToolTip.visible: checksumHover.hovered && row.checksums !== "" && row.checksums !== "checking"
                    QQC.ToolTip.text: row.checksums === "skips" ? side.skipsTip : "Its build file couldn't be read, so this isn't known. Check it yourself."
                    QQC.ToolTip.delay: 500
                }
                Text {
                    x: 10
                    y: 24
                    width: parent.width - 20
                    text: row.modelData.from + "  →  " + row.modelData.to
                    color: palette.placeholderText
                    font.pixelSize: 11
                    font.features: { "tnum": 1 }
                    elide: Text.ElideLeft
                }
            }
        }
    }
}
