import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

// Dynamic Island's one widget, for whatever only works from inside Plasma. It has nothing to show,
// so it stays out of sight in the system tray. Each feature is a file of its own, started below.
PlasmoidItem {
    Plasmoid.icon: "dynamic-island"
    Plasmoid.status: PlasmaCore.Types.HiddenStatus
    toolTipMainText: "Dynamic Island Helper"
    toolTipSubText: jobs.connected ? "Connected to the island" : "Waiting for the island"

    Jobs { id: jobs }

    fullRepresentation: PlasmaComponents.Label {
        padding: Kirigami.Units.largeSpacing
        wrapMode: Text.Wrap
        text: "This lets Dynamic Island pause and cancel file copies. There's nothing to set up."
    }
}
