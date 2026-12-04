// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import QtQuick.Layouts
import QtQml
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.sparky.stereo.lights

PlasmoidItem {
    id: root

    // one entry per job is the default; with the one Hardware entry chosen, this entry stays out of the tray and idle
    readonly property bool mine: !EntrySettings.oneEntry

    OpenRgbLights {
        id: rgb
        active: root.mine
        popupOpen: root.expanded
    }
    LightsStatus {
        id: words
        lights: rgb
    }

    readonly property bool ready: rgb.state === "ready"

    Plasmoid.status: root.mine ? words.plasmoidStatus : PlasmaCore.Types.HiddenStatus
    Plasmoid.icon: "adjustrgb"
    toolTipMainText: i18nd("plasma_applet_org.sparky.stereo.lights", "Lights")
    toolTipSubText: words.text

    compactRepresentation: MouseArea {
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        hoverEnabled: true
        // the pointer on the entry: if OpenRGB is out of reach, one attempt now, so the tooltip is current
        onContainsMouseChanged: if (containsMouse) rgb.poke()
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton && root.ready) {
                rgb.setLightsOn(!rgb.lightsOn);
            } else {
                root.expanded = !root.expanded;
            }
        }
        Kirigami.Icon {
            anchors.fill: parent
            source: "adjustrgb"
            active: parent.containsMouse
            // lights off, or OpenRGB out of reach: the same icon, dimmed; the tooltip and the pop-up say which
            opacity: root.ready && rgb.lightsOn ? 1.0 : 0.45
        }
    }

    fullRepresentation: PlasmaExtras.Representation {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        Layout.minimumHeight: Kirigami.Units.gridUnit * 12
        contentItem: LightsView {
            lights: rgb
        }
    }

    // The entry's menu: the same choices as the pop-up
    Plasmoid.contextualActions: [lightsAction].concat(profileActions).concat([startAction, serverAction, openAction])

    property var profileActions: []

    PlasmaCore.Action {
        id: lightsAction
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "Lights on")
        icon.name: "im-light"
        visible: root.ready && rgb.deviceCount > 0
        enabled: rgb.lightsOn || rgb.canTurnOn
        checkable: true
        checked: rgb.lightsOn
        onTriggered: rgb.setLightsOn(!rgb.lightsOn)
    }
    PlasmaCore.Action {
        id: startAction
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "Start OpenRGB")
        icon.name: "media-playback-start"
        visible: rgb.state === "notRunning"
        onTriggered: rgb.startOpenRgb()
    }
    PlasmaCore.Action {
        id: serverAction
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "Switch the server on")
        icon.name: "network-server"
        visible: rgb.state === "serverOff"
        onTriggered: rgb.switchServerOn()
    }
    PlasmaCore.Action {
        id: openAction
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "Open OpenRGB")
        icon.name: "org.openrgb.OpenRGB"
        visible: rgb.state === "ready" || rgb.state === "notRunning"
        onTriggered: rgb.openOpenRgb()
    }

    Instantiator {
        model: root.ready ? rgb.profiles : []
        delegate: PlasmaCore.Action {
            required property string modelData
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Profile: %1", modelData)
            checkable: true
            checked: rgb.activeProfile === modelData
            onTriggered: rgb.loadProfile(modelData)
        }
        onObjectAdded: (index, object) => root.profileActions = root.profileActions.concat([object])
        onObjectRemoved: (index, object) => root.profileActions = root.profileActions.filter(a => a !== object)
    }
}
