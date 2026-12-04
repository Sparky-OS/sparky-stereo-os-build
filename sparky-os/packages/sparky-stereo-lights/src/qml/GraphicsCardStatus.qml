// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import org.kde.plasma.core as PlasmaCore

// Where the Graphics card job stands by the clock, and what its tooltip says
QtObject {
    id: status

    required property LactCard card

    readonly property bool ready: card.state === "ready"
    // No entry without LACT; under the arrow when LACT finds no card; otherwise by the clock
    readonly property int plasmoidStatus: card.state === "absent" ? PlasmaCore.Types.HiddenStatus
        : (ready && card.cards.length === 0) ? PlasmaCore.Types.PassiveStatus
        : PlasmaCore.Types.ActiveStatus

    function line(label, value) {
        return i18nd("plasma_applet_org.sparky.stereo.lights", "%1: %2", label, value);
    }
    function temperature(c) {
        return c.temperature >= 0 ? i18nd("plasma_applet_org.sparky.stereo.lights", "%1 °C", Math.round(c.temperature)) : "";
    }
    function fan(c) {
        if (c.fanPercent >= 0 && c.fanRpm >= 0) {
            return i18nd("plasma_applet_org.sparky.stereo.lights", "%1 % (%2 RPM)", c.fanPercent, Math.round(c.fanRpm));
        }
        if (c.fanPercent >= 0) {
            return i18nd("plasma_applet_org.sparky.stereo.lights", "%1 %", c.fanPercent);
        }
        return c.fanRpm >= 0 ? i18nd("plasma_applet_org.sparky.stereo.lights", "%1 RPM", Math.round(c.fanRpm)) : "";
    }
    function power(c) {
        if (c.power >= 0 && c.powerCap > 0) {
            return i18nd("plasma_applet_org.sparky.stereo.lights", "%1 W of %2 W", Math.round(c.power), Math.round(c.powerCap));
        }
        return c.power >= 0 ? i18nd("plasma_applet_org.sparky.stereo.lights", "%1 W", Math.round(c.power)) : "";
    }
    function cardLines(c) {
        let lines = [c.name];
        const t = temperature(c), f = fan(c), p = power(c);
        if (t.length > 0) {
            lines.push(line(i18nd("plasma_applet_org.sparky.stereo.lights", "Temperature"), t));
        }
        if (f.length > 0) {
            lines.push(line(i18nd("plasma_applet_org.sparky.stereo.lights", "Fan"), f));
        }
        if (p.length > 0) {
            lines.push(line(i18nd("plasma_applet_org.sparky.stereo.lights", "Power"), p));
        }
        return lines;
    }

    readonly property string text: {
        switch (card.state) {
        case "absent": return "";
        case "connecting": return i18nd("plasma_applet_org.sparky.stereo.lights", "Connecting to LACT's service…");
        case "notRunning": return i18nd("plasma_applet_org.sparky.stereo.lights", "LACT's service is not running.");
        case "noAccess": return i18nd("plasma_applet_org.sparky.stereo.lights", "This account cannot reach LACT's service.");
        }
        if (card.cards.length === 0) {
            return i18nd("plasma_applet_org.sparky.stereo.lights", "LACT found no graphics card.");
        }
        // Plasma's tooltip shows at most 8 lines of this text (DefaultToolTip.qml, maximumLineCount) and drops the rest without
        // a sign: with two cards their eight readings and long names do not fit, so each card gets one line, its name and its
        // temperature; the pop-up has every reading
        if (card.cards.length > 1) {
            return card.cards.map(c => temperature(c).length > 0 ? line(c.name, temperature(c)) : c.name).join("\n");
        }
        let lines = [];
        for (const c of card.cards) {
            lines = lines.concat(cardLines(c));
        }
        return lines.join("\n");
    }
}
