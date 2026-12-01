import QtQuick
import org.kde.kirigami as Kirigami
import "logic.js" as L

// The files a notification came with, such as a screenshot: a preview of the first that can be
// opened or dragged into another app, and how many more there are.
Item {
    id: view

    property var files: []
    readonly property string first: files.length > 0 ? files[0] : ""
    readonly property bool picture: L.isPicture(first)
    signal openRequested(string url)

    implicitHeight: files.length === 0 ? 0 : picture && preview.status !== Image.Error ? 96 : 36
    height: implicitHeight

    // Dragged itself, so it's put back afterwards.
    Item {
        id: chip
        width: parent.width
        height: parent.height
        Drag.dragType: Drag.Automatic
        Drag.active: area.drag.active
        Drag.supportedActions: Qt.CopyAction
        Drag.mimeData: { "text/uri-list": view.files.join("\r\n") }

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: area.containsMouse ? palette.alternateBase : palette.base
            clip: true
            Image {
                id: preview
                objectName: "filePreview"
                visible: status === Image.Ready
                anchors.fill: parent
                source: view.picture && view.first.startsWith("file:") ? view.first : ""
                sourceSize.width: 720
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Row {
                visible: !preview.visible
                anchors.verticalCenter: parent.verticalCenter
                x: 10
                spacing: 8
                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    source: view.picture ? "image-x-generic" : "text-x-generic"
                }
                Text {
                    objectName: "fileName"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, view.width - 110)
                    text: L.fileNameOf(view.first) + (view.files.length > 1 ? " and " + (view.files.length - 1) + " more" : "")
                    textFormat: Text.PlainText
                    color: palette.text
                    font.pixelSize: 12
                    elide: Text.ElideMiddle
                }
            }
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        drag.target: chip
        onReleased: { chip.x = 0; chip.y = 0 }
        onClicked: view.openRequested(view.first)
    }
    Rectangle {
        visible: area.containsMouse || folderArea.containsMouse
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.top: parent.top
        anchors.topMargin: 6
        width: 24
        height: 24
        radius: 12
        color: folderArea.containsMouse ? palette.button : palette.window
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 14
            height: 14
            source: "folder-open-symbolic"
            color: palette.windowText
            isMask: true
        }
        MouseArea {
            id: folderArea
            objectName: "fileFolder"
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: view.openRequested(L.folderOf(view.first))
        }
    }
}
