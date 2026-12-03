// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import org.kde.plasma.core as PlasmaCore

// Where the Lights job stands by the clock, and the one line its tooltip says
QtObject {
    id: status

    required property OpenRgbLights lights

    readonly property bool ready: lights.state === "ready"
    // No entry without OpenRGB. Under the arrow when OpenRGB finds no lights, or is not running on a computer where the hardware
    // layer does not start it (it found no lights there); otherwise by the clock, saying its state.
    readonly property int plasmoidStatus: lights.state === "absent" ? PlasmaCore.Types.HiddenStatus
        : (ready && lights.deviceCount === 0) ? PlasmaCore.Types.PassiveStatus
        : (lights.state === "notRunning" && !EntrySettings.openRgbAtLogin) ? PlasmaCore.Types.PassiveStatus
        : PlasmaCore.Types.ActiveStatus
    readonly property string text: {
        switch (lights.state) {
        case "absent": return "";
        case "notRunning": return i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB is not running.");
        case "starting": return i18nd("plasma_applet_org.sparky.stereo.lights", "Starting OpenRGB…");
        case "connecting": return i18nd("plasma_applet_org.sparky.stereo.lights", "Connecting to OpenRGB…");
        case "serverOff": return i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB's SDK server is switched off.");
        case "noServer": return i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB is running without its SDK server.");
        }
        if (lights.deviceCount === 0) {
            return i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB found no lights on this computer.");
        }
        if (!lights.lightsOn) {
            return i18nd("plasma_applet_org.sparky.stereo.lights", "Off");
        }
        return lights.activeProfile.length > 0 ? i18nd("plasma_applet_org.sparky.stereo.lights", "On: %1", lights.activeProfile)
                                               : i18nd("plasma_applet_org.sparky.stereo.lights", "On");
    }
}
