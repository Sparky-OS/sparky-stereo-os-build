// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.sparky.stereo.lights

PlasmoidItem {
    id: root

    readonly property bool mine: !EntrySettings.oneEntry

    LactCard {
        // not "card": a property named like the id it is bound to ("card: card") binds to itself
        id: lact
        active: root.mine
        popupOpen: root.expanded
    }
    GraphicsCardStatus {
        id: words
        card: lact
    }

    Plasmoid.status: root.mine ? words.plasmoidStatus : PlasmaCore.Types.HiddenStatus
    Plasmoid.icon: "show-gpu-effects"
    toolTipMainText: i18nd("plasma_applet_org.sparky.stereo.lights", "Graphics card")
    toolTipSubText: words.text

    compactRepresentation: MouseArea {
        hoverEnabled: true
        // LACT is read when the pointer rests on the entry, so the tooltip shows the card as it is now
        onContainsMouseChanged: if (containsMouse) lact.poke()
        onClicked: root.expanded = !root.expanded
        Kirigami.Icon {
            anchors.fill: parent
            source: "show-gpu-effects"
            active: parent.containsMouse
            opacity: words.ready ? 1.0 : 0.45
        }
    }

    fullRepresentation: PlasmaExtras.Representation {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        Layout.minimumHeight: Kirigami.Units.gridUnit * 12
        contentItem: GraphicsCardView {
            card: lact
        }
    }

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Open LACT")
            icon.name: "io.github.ilya_zlobintsev.LACT"
            visible: lact.installed
            onTriggered: lact.openLact()
        },
        PlasmaCore.Action {
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Start LACT's service")
            icon.name: "media-playback-start"
            visible: lact.state === "notRunning"
            onTriggered: lact.startService()
        }
    ]
}
