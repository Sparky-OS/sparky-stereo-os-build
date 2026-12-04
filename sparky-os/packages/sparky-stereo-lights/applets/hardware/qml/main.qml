// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.sparky.stereo.lights

// The person's option: one Hardware entry with a section for each job whose entry is installed, instead of one entry per job
PlasmoidItem {
    id: root

    readonly property bool mine: EntrySettings.oneEntry
    readonly property bool hasLights: EntrySettings.lightsEntryInstalled
    readonly property bool hasCard: EntrySettings.graphicsCardEntryInstalled

    OpenRgbLights {
        id: rgb
        active: root.mine && root.hasLights
        popupOpen: root.expanded
    }
    LactCard {
        // not "card": a property named like the id it is bound to ("card: card") binds to itself
        id: lact
        active: root.mine && root.hasCard
        popupOpen: root.expanded
    }
    LightsStatus {
        id: lightsWords
        lights: rgb
    }
    GraphicsCardStatus {
        id: cardWords
        card: lact
    }

    readonly property var statuses: (root.hasLights ? [lightsWords.plasmoidStatus] : []).concat(root.hasCard ? [cardWords.plasmoidStatus] : [])

    Plasmoid.status: {
        if (!root.mine || statuses.every(s => s === PlasmaCore.Types.HiddenStatus)) {
            return PlasmaCore.Types.HiddenStatus;
        }
        return statuses.some(s => s === PlasmaCore.Types.ActiveStatus) ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus;
    }
    Plasmoid.icon: "hwinfo"
    toolTipMainText: i18nd("plasma_applet_org.sparky.stereo.lights", "Hardware")
    toolTipSubText: {
        let parts = [];
        if (root.hasLights && lightsWords.text.length > 0) {
            parts.push(i18nd("plasma_applet_org.sparky.stereo.lights", "%1: %2", i18nd("plasma_applet_org.sparky.stereo.lights", "Lights"), lightsWords.text));
        }
        if (root.hasCard && cardWords.text.length > 0) {
            parts.push(i18nd("plasma_applet_org.sparky.stereo.lights", "Graphics card") + "\n" + cardWords.text);
        }
        return parts.join("\n");
    }

    compactRepresentation: MouseArea {
        hoverEnabled: true
        onContainsMouseChanged: if (containsMouse) { rgb.poke(); lact.poke(); }
        onClicked: root.expanded = !root.expanded
        Kirigami.Icon {
            anchors.fill: parent
            source: "hwinfo"
            active: parent.containsMouse
        }
    }

    fullRepresentation: PlasmaExtras.Representation {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        Layout.minimumHeight: Kirigami.Units.gridUnit * 16
        contentItem: QQC2.ScrollView {
            id: scroll
            // the sections take the pop-up's width and wrap a long card name, so the pop-up only ever scrolls down: inside a
            // ScrollView, parent.width is the content's own width, which a long name widens
            QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
            ColumnLayout {
                width: scroll.availableWidth
                spacing: Kirigami.Units.largeSpacing
                PlasmaExtras.Heading {
                    visible: root.hasLights
                    level: 3
                    text: i18nd("plasma_applet_org.sparky.stereo.lights", "Lights")
                }
                LightsView {
                    Layout.fillWidth: true
                    visible: root.hasLights
                    lights: rgb
                }
                Kirigami.Separator {
                    Layout.fillWidth: true
                    visible: root.hasLights && root.hasCard
                }
                PlasmaExtras.Heading {
                    visible: root.hasCard
                    level: 3
                    text: i18nd("plasma_applet_org.sparky.stereo.lights", "Graphics card")
                }
                GraphicsCardView {
                    Layout.fillWidth: true
                    visible: root.hasCard
                    card: lact
                }
            }
        }
    }

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Lights on")
            icon.name: "im-light"
            visible: root.hasLights && rgb.state === "ready" && rgb.deviceCount > 0
            enabled: rgb.lightsOn || rgb.canTurnOn
            checkable: true
            checked: rgb.lightsOn
            onTriggered: rgb.setLightsOn(!rgb.lightsOn)
        },
        PlasmaCore.Action {
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Open OpenRGB")
            icon.name: "org.openrgb.OpenRGB"
            visible: root.hasLights && (rgb.state === "ready" || rgb.state === "notRunning")
            onTriggered: rgb.openOpenRgb()
        },
        PlasmaCore.Action {
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Open LACT")
            icon.name: "io.github.ilya_zlobintsev.LACT"
            visible: root.hasCard
            onTriggered: lact.openLact()
        }
    ]
}
