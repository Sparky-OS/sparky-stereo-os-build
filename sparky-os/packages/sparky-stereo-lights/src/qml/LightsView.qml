// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

// The Lights job's pop-up: in the Lights entry, and as a section of the Hardware entry
ColumnLayout {
    id: view

    required property OpenRgbLights lights
    readonly property bool ready: lights.state === "ready"
    // read when the state becomes "running without its server" (an event), not on a timer: an autostart entry of the
    // person's own starts OpenRGB, and the hardware layer leaves the start to it
    readonly property string ownStart: lights.state === "noServer" ? EntrySettings.ownOpenRgbAutostart() : ""

    spacing: Kirigami.Units.largeSpacing

    // what OpenRGB reports, and OpenRGB itself
    RowLayout {
        Layout.fillWidth: true
        visible: view.ready
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: view.lights.deviceCount === 0 ? i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB found no lights on this computer.")
                : i18ndp("plasma_applet_org.sparky.stereo.lights", "OpenRGB, %1 device", "OpenRGB, %1 devices", view.lights.deviceCount)
        }
        PlasmaComponents3.ToolButton {
            icon.name: "window-new"
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Open OpenRGB")
            display: QQC2.AbstractButton.IconOnly
            onClicked: view.lights.openOpenRgb()
            PlasmaComponents3.ToolTip { text: i18nd("plasma_applet_org.sparky.stereo.lights", "Open OpenRGB") }
        }
    }

    // OpenRGB out of reach: say which way, and offer the one thing to do
    PlasmaExtras.PlaceholderMessage {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: view.lights.state === "notRunning"
        iconName: "org.openrgb.OpenRGB"
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB is not running.")
        explanation: i18nd("plasma_applet_org.sparky.stereo.lights", "Start it to choose your lights here.")
        helpfulAction: QQC2.Action {
            icon.name: "media-playback-start"
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Start OpenRGB")
            onTriggered: view.lights.startOpenRgb()
        }
    }
    PlasmaExtras.PlaceholderMessage {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: view.lights.state === "serverOff"
        iconName: "org.openrgb.OpenRGB"
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB's SDK server is switched off.")
        explanation: i18nd("plasma_applet_org.sparky.stereo.lights", "This entry reaches the lights only through it. Switch it on here and it starts with OpenRGB from then on; to start it now, use Start Server in OpenRGB's SDK Server tab.")
        helpfulAction: QQC2.Action {
            icon.name: "network-server"
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Switch the server on")
            onTriggered: view.lights.switchServerOn()
        }
    }
    PlasmaExtras.PlaceholderMessage {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: view.lights.state === "noServer"
        iconName: "org.openrgb.OpenRGB"
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB is running without its SDK server.")
        // OpenRGB.desktop is OpenRGB's own "Start at Login": OpenRGB rewrites it from its settings at every start, so the
        // arguments are changed there, not in the file
        explanation: view.ownStart === ""
            ? i18nd("plasma_applet_org.sparky.stereo.lights", "Start its server in OpenRGB's SDK Server tab, or open OpenRGB from its own icon by the clock.")
            : view.ownStart.endsWith("/OpenRGB.desktop")
            ? i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB starts at login by its own setting “Enable Start at Login”, without its server. Add --server to “Custom Arguments” under “Start at Login” in OpenRGB's Settings tab; to start the server now, use Start Server in OpenRGB's SDK Server tab.")
            : i18nd("plasma_applet_org.sparky.stereo.lights", "It is started by an autostart entry of this account, %1, which does not start its server. Add --server to that entry's command (System Settings, Autostart); to start the server now, use Start Server in OpenRGB's SDK Server tab.", view.ownStart)
    }
    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: view.lights.state === "starting" || view.lights.state === "connecting"
        Item { Layout.fillHeight: true }
        PlasmaComponents3.BusyIndicator {
            Layout.alignment: Qt.AlignHCenter
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: view.lights.state === "starting" ? i18nd("plasma_applet_org.sparky.stereo.lights", "Starting OpenRGB…")
                                                   : i18nd("plasma_applet_org.sparky.stereo.lights", "Connecting to OpenRGB…")
        }
        Item { Layout.fillHeight: true }
    }

    // OpenRGB reached: the lights and the profiles saved in OpenRGB
    PlasmaComponents3.Switch {
        visible: view.ready && view.lights.deviceCount > 0
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "Lights on")
        checked: view.lights.lightsOn
        enabled: view.lights.lightsOn || view.lights.canTurnOn
        onToggled: {
            view.lights.setLightsOn(checked);
            checked = Qt.binding(() => view.lights.lightsOn);
        }
    }
    PlasmaComponents3.Label {
        Layout.fillWidth: true
        visible: view.ready && view.lights.deviceCount > 0 && !view.lights.lightsOn && !view.lights.canTurnOn
        wrapMode: Text.Wrap
        opacity: 0.7
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "Choose a profile to turn the lights on.")
    }
    // Without lights, saving a profile cannot help: profiles show only where there are lights or saved profiles
    PlasmaExtras.Heading {
        level: 4
        visible: view.ready && (view.lights.deviceCount > 0 || view.lights.profiles.length > 0)
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "Profiles")
    }
    PlasmaComponents3.Label {
        Layout.fillWidth: true
        visible: view.ready && view.lights.deviceCount > 0 && view.lights.profiles.length === 0
        wrapMode: Text.Wrap
        opacity: 0.7
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "No profiles saved in OpenRGB yet. Save one in OpenRGB to choose it here.")
    }
    Repeater {
        model: view.ready ? view.lights.profiles : []
        delegate: PlasmaComponents3.RadioButton {
            required property string modelData
            Layout.fillWidth: true
            text: modelData
            checked: view.lights.activeProfile === modelData
            onToggled: {
                view.lights.loadProfile(modelData);
                checked = Qt.binding(() => view.lights.activeProfile === modelData);
            }
        }
    }
    PlasmaComponents3.Label {
        Layout.fillWidth: true
        visible: view.lights.problem.length > 0
        wrapMode: Text.Wrap
        color: Kirigami.Theme.negativeTextColor
        text: view.lights.problem
    }
    Item {
        Layout.fillHeight: true
        visible: view.ready
    }
}
