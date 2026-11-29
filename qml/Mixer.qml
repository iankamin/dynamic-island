import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "logic.js" as L

// Devices and per-app volume. Works on PulseAudio objects from SoundSource (or look-alikes in tests).
Item {
    id: mixer

    property var outputs: []
    property var inputs: []
    property var apps: []
    // 0 to 1 live microphone level, or -1 when unknown.
    property real micLevel: -1
    readonly property real full: 65536
    // Changes go through these so tests can watch them; PulseAudio objects take plain assignment.
    property var setDefault: d => d.default = true
    // 0 mutes and turning a muted device up unmutes it, as in Plasma's own mixer.
    property var setVolume: (d, v) => {
        const muted = L.mutedAfter(v, d.muted, v > d.volume)
        d.volume = v
        if (muted !== d.muted)
            setMuted(d, muted)
    }
    property var setMuted: (d, m) => d.muted = m
    // Moving an app to the default output also lets it follow when the default changes.
    property var setOutput: (app, d) => app.deviceIndex = d.index

    readonly property var output: outputs.find(d => d.default) || outputs[0] || null
    readonly property var input: inputs.find(d => d.default) || inputs[0] || null
    // The other outputs apps are on, and every output with the default one first, to pick from.
    readonly property var otherOutputs: L.outputsInUse(outputs, apps).filter(d => !isOutput(d))
    readonly property var outputChoices: output ? [output].concat(outputs.filter(d => !isOutput(d))) : outputs
    function isOutput(d) { return output !== null && d.index === output.index }

    function label(d) {
        return L.deviceName(d)
    }

    // Scrolls when several outputs in use don't all fit.
    Flickable {
        id: leftArea
        objectName: "mixerDevices"
        width: 330
        height: parent.height
        contentWidth: width
        contentHeight: left.height
        interactive: contentHeight > height
        clip: interactive
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: leftArea.interactive ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff }

        Column {
            id: left
            width: 330
            spacing: 10

            Heading { text: "OUTPUT" }
            DeviceMenu {
                width: parent.width
                kind: "output"
                bounds: mixer
                devices: mixer.outputs
                current: mixer.output
                label: mixer.label
                fallbackIcon: "audio-speakers"
                emptyText: "No outputs"
                onPicked: d => mixer.setDefault(d)
            }
            DeviceVolume {
                device: mixer.output
                sliderName: "outputVolume"
                muteName: "outputMute"
                icon: "audio-volume-high"
            }
            // Every other output an app is on.
            Repeater {
                model: mixer.otherOutputs
                delegate: Column {
                    id: other
                    required property var modelData
                    required property int index
                    objectName: "otherOutput-" + index
                    width: 330
                    spacing: 4
                    Row {
                        x: 13
                        spacing: 8
                        Kirigami.Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            height: 16
                            source: other.modelData.iconName || "audio-speakers"
                            fallback: "audio-speakers"
                            color: palette.windowText
                            isMask: true
                        }
                        Text {
                            objectName: "otherOutputName"
                            width: 330 - 13 - 16 - 8 - 13
                            anchors.verticalCenter: parent.verticalCenter
                            text: mixer.label(other.modelData)
                            textFormat: Text.PlainText
                            color: palette.windowText
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideMiddle
                        }
                    }
                    DeviceVolume {
                        device: other.modelData
                        sliderName: "otherVolume-" + other.index
                        muteName: "otherMute-" + other.index
                        icon: "audio-volume-high"
                    }
                }
            }

            Item { width: 1; height: 8 }
            Heading { text: "INPUT" }
            DeviceMenu {
                width: parent.width
                kind: "input"
                bounds: mixer
                devices: mixer.inputs
                current: mixer.input
                label: mixer.label
                fallbackIcon: "audio-input-microphone"
                emptyText: "No inputs"
                onPicked: d => mixer.setDefault(d)
            }
            DeviceVolume {
                device: mixer.input
                sliderName: "inputVolume"
                muteName: "inputMute"
                icon: "audio-input-microphone"
            }
            // Moves with your voice, so you can check the mic before a call.
            Rectangle {
                visible: mixer.micLevel >= 0
                x: 40
                width: parent.width - 88
                height: 3
                radius: 1.5
                color: palette.alternateBase
                Rectangle {
                    width: parent.width * Math.min(1, Math.max(0, mixer.micLevel))
                    height: parent.height
                    radius: parent.radius
                    color: "#4ade80"
                }
            }
        }
    }

    Column {
        anchors.left: leftArea.right
        anchors.leftMargin: 34
        anchors.right: parent.right
        spacing: 6

        Item {
            width: parent.width
            height: appsHeading.height
            Heading { id: appsHeading; text: "APPS" }
            Text {
                objectName: "resetApps"
                visible: mixer.apps.length > 0
                anchors.right: parent.right
                text: "Reset all to 100%"
                color: resetArea.containsMouse ? Qt.lighter(palette.accent, 1.15) : palette.accent
                font.pixelSize: 12
                MouseArea {
                    id: resetArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: mixer.apps.forEach(a => mixer.setVolume(a, mixer.full))
                }
            }
        }

        Text {
            objectName: "noApps"
            visible: mixer.apps.length === 0
            topPadding: 6
            text: "No apps are playing sound"
            color: palette.placeholderText
            font.pixelSize: 12
        }

        Repeater {
            model: mixer.apps
            delegate: Row {
                id: row
                required property var modelData
                required property int index
                readonly property string appName: (modelData.client && modelData.client.name) || modelData.properties["application.name"] || "App"
                width: parent.width
                height: 40
                spacing: 12

                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28
                    source: row.modelData.properties["application.icon_name"] || row.appName.toLowerCase()
                    fallback: "application-x-executable"
                    opacity: row.modelData.muted ? 0.4 : 1
                    // Mutes the app; the button at the end picks its output.
                    MouseArea {
                        id: appIconArea
                        objectName: "appMute-" + row.index
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mixer.setMuted(row.modelData, !row.modelData.muted)
                    }
                    QQC.ToolTip.visible: appIconArea.containsMouse
                    QQC.ToolTip.text: row.modelData.muted ? "Unmute" : "Mute"
                    QQC.ToolTip.delay: 500
                }
                Column {
                    width: 120
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        width: parent.width
                        text: row.appName
                        color: row.modelData.muted ? palette.mid : palette.windowText
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: row.modelData.muted ? "Muted" : row.modelData.corked ? "Paused" : row.modelData.name
                        color: palette.placeholderText
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
                VolumeSlider {
                    objectName: "appVolume-" + row.index
                    anchors.verticalCenter: parent.verticalCenter
                    width: row.width - 28 - 120 - 46 - 28 - 4 * row.spacing
                    value: row.modelData.volume / mixer.full
                    dimmed: row.modelData.muted
                    onMoved: v => mixer.setVolume(row.modelData, v * mixer.full)
                }
                Text {
                    width: 46
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(row.modelData.volume / mixer.full * 100) + "%"
                    color: palette.placeholderText
                    font.pixelSize: 12
                    font.features: { "tnum": 1 }
                }
                // Which output the app plays on: amber, like new notifications, when it isn't the default.
                Rectangle {
                    id: outputButton
                    readonly property var own: L.ownOutput(row.modelData, mixer.outputs, mixer.output)
                    objectName: "appOutput-" + row.index
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28
                    radius: 14
                    color: own ? (outputArea.containsMouse ? Qt.lighter("#ffb340", 1.12) : "#ffb340")
                         : outputArea.containsMouse || outputList.opened ? palette.alternateBase : "transparent"
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        source: outputButton.own ? outputButton.own.iconName || "audio-speakers"
                              : mixer.output && mixer.output.iconName || "audio-speakers"
                        fallback: "audio-speakers"
                        color: outputButton.own ? "#33270f" : palette.windowText
                        isMask: true
                    }
                    MouseArea {
                        id: outputArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: outputList.toggle()
                    }
                    QQC.ToolTip.visible: outputArea.containsMouse && !outputList.opened
                    QQC.ToolTip.text: outputButton.own ? "Plays on " + mixer.label(outputButton.own) : "Plays on the default output"
                    QQC.ToolTip.delay: 500
                    DeviceList {
                        id: outputList
                        bounds: mixer
                        button: outputButton
                        kind: "appOutput" + row.index
                        devices: mixer.outputChoices
                        fallbackIcon: "audio-speakers"
                        textFor: d => mixer.isOutput(d) ? "Default · " + d.description : d.description
                        isCurrent: d => outputButton.own ? d.index === outputButton.own.index : mixer.isOutput(d)
                        onPicked: d => mixer.setOutput(row.modelData, d)
                    }
                }
            }
        }
    }

    component Heading: Text {
        color: palette.placeholderText
        font.pixelSize: 12
        font.weight: Font.DemiBold
        font.letterSpacing: 0.6
    }

    component MuteButton: Rectangle {
        id: mute
        property bool muted
        property string icon: "audio-volume-high"
        signal clicked()
        width: 28
        height: 28
        radius: 14
        color: muted ? "#3a1d1d" : muteArea.containsMouse ? palette.alternateBase : "transparent"
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 15
            height: 15
            source: mute.muted ? "audio-volume-muted" : mute.icon
            color: mute.muted ? "#ff8a8a" : "#c7ccd3"
            isMask: true
        }
        MouseArea {
            id: muteArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: mute.clicked()
        }
    }

    component DeviceVolume: Row {
        id: dv
        property var device
        property string sliderName
        property string muteName
        property string icon
        visible: device !== null
        width: 330
        spacing: 10
        MuteButton {
            objectName: dv.muteName
            anchors.verticalCenter: parent.verticalCenter
            icon: dv.icon
            muted: dv.device ? dv.device.muted : false
            color: muted ? "#3a1d1d" : palette.base
            onClicked: mixer.setMuted(dv.device, !dv.device.muted)
        }
        VolumeSlider {
            objectName: dv.sliderName
            anchors.verticalCenter: parent.verticalCenter
            width: dv.width - 28 - 46 - 2 * dv.spacing
            value: dv.device ? dv.device.volume / mixer.full : 0
            dimmed: dv.device ? dv.device.muted : false
            onMoved: v => mixer.setVolume(dv.device, v * mixer.full)
        }
        Text {
            width: 46
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: dv.device ? Math.round(dv.device.volume / mixer.full * 100) + "%" : ""
            color: palette.placeholderText
            font.pixelSize: 12
            font.features: { "tnum": 1 }
        }
    }
}
