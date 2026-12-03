// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import QtQml
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.sparky.stereo.lights

PlasmoidItem {
    id: root

    OpenRgbLights {
        id: rgb
    }

    readonly property bool ready: rgb.state === "ready"

    // No entry without OpenRGB; in the hidden part when OpenRGB runs and finds no lights; otherwise by the clock, saying its state
    Plasmoid.status: rgb.state === "absent" ? PlasmaCore.Types.HiddenStatus
                   : (ready && rgb.deviceCount === 0) ? PlasmaCore.Types.PassiveStatus
                   : PlasmaCore.Types.ActiveStatus
    Plasmoid.icon: "adjustrgb"
    toolTipMainText: i18n("Lights")
    toolTipSubText: {
        switch (rgb.state) {
        case "notRunning": return i18n("OpenRGB is not running.");
        case "starting": return i18n("Starting OpenRGB…");
        case "connecting": return i18n("Connecting to OpenRGB…");
        case "noServer": return i18n("OpenRGB is running without its SDK server.");
        }
        if (rgb.deviceCount === 0) {
            return i18n("OpenRGB found no lights on this computer.");
        }
        if (!rgb.lightsOn) {
            return i18n("Off");
        }
        return rgb.activeProfile.length > 0 ? i18n("On: %1", rgb.activeProfile) : i18n("On");
    }

    compactRepresentation: MouseArea {
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        hoverEnabled: true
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

    // the pop-up's own property is called "lights", so the object is passed under another id (a property named like the id it
    // is bound to would bind to itself)
    fullRepresentation: FullRepresentation {
        lights: rgb
    }

    // The entry's menu: the same choices as the pop-up
    Plasmoid.contextualActions: [lightsAction].concat(profileActions).concat([startAction, openAction])

    property var profileActions: []

    PlasmaCore.Action {
        id: lightsAction
        text: i18n("Lights on")
        icon.name: "im-light"
        visible: root.ready && rgb.deviceCount > 0
        enabled: rgb.lightsOn || rgb.canTurnOn
        checkable: true
        checked: rgb.lightsOn
        onTriggered: rgb.setLightsOn(!rgb.lightsOn)
    }
    PlasmaCore.Action {
        id: startAction
        text: i18n("Start OpenRGB")
        icon.name: "media-playback-start"
        visible: rgb.state === "notRunning"
        onTriggered: rgb.startOpenRgb()
    }
    PlasmaCore.Action {
        id: openAction
        text: i18n("Open OpenRGB")
        icon.name: "org.openrgb.OpenRGB"
        visible: rgb.state === "ready" || rgb.state === "notRunning"
        onTriggered: rgb.openOpenRgb()
    }

    Instantiator {
        model: root.ready ? rgb.profiles : []
        delegate: PlasmaCore.Action {
            required property string modelData
            text: i18n("Profile: %1", modelData)
            checkable: true
            checked: rgb.activeProfile === modelData
            onTriggered: rgb.loadProfile(modelData)
        }
        onObjectAdded: (index, object) => root.profileActions = root.profileActions.concat([object])
        onObjectRemoved: (index, object) => root.profileActions = root.profileActions.filter(a => a !== object)
    }
}
