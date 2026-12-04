// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

// The settings of the hardware entries by the clock, the same page in each of them ("Configure…" in the entry's menu).
// Plasma's applet settings window calls saveConfig() on Apply and OK, and enables Apply on configurationChanged.
KCM.SimpleKCM {
    id: page

    signal configurationChanged

    property bool oneEntry: EntrySettings.oneEntry
    property bool serverAtLogin: EntrySettings.serverAtLogin
    property string lightsAtLogin: EntrySettings.lightsAtLogin
    // read when the page opens: an autostart entry of the person's own starts OpenRGB, and the hardware layer leaves it alone
    readonly property string ownStart: EntrySettings.lightsEntryInstalled ? EntrySettings.ownOpenRgbAutostart() : ""

    function saveConfig() {
        EntrySettings.oneEntry = page.oneEntry;
        EntrySettings.serverAtLogin = page.serverAtLogin;
        EntrySettings.lightsAtLogin = page.lightsAtLogin;
    }

    Kirigami.FormLayout {
        QQC2.ButtonGroup { id: entries }
        QQC2.RadioButton {
            Kirigami.FormData.label: i18nd("plasma_applet_org.sparky.stereo.lights", "System tray:")
            QQC2.ButtonGroup.group: entries
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "One entry for each job (Lights, Graphics card)")
            checked: !page.oneEntry
            onToggled: if (checked) { page.oneEntry = false; page.configurationChanged(); }
        }
        QQC2.RadioButton {
            QQC2.ButtonGroup.group: entries
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "One Hardware entry with a section for each job")
            checked: page.oneEntry
            onToggled: if (checked) { page.oneEntry = true; page.configurationChanged(); }
        }

        Kirigami.Separator {
            visible: EntrySettings.lightsEntryInstalled
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18nd("plasma_applet_org.sparky.stereo.lights", "Lights")
        }
        QQC2.CheckBox {
            visible: EntrySettings.lightsEntryInstalled
            Kirigami.FormData.label: i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB's SDK server:")
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Start it with OpenRGB at login")
            checked: page.serverAtLogin
            onToggled: { page.serverAtLogin = checked; page.configurationChanged(); }
        }
        QQC2.Label {
            visible: EntrySettings.lightsEntryInstalled
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "The Lights entry reaches the lights only through it, on this computer only.")
        }
        QQC2.Label {
            visible: EntrySettings.lightsEntryInstalled && page.ownStart !== ""
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            text: page.ownStart.endsWith("/OpenRGB.desktop")
                ? i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB starts at login by its own setting “Enable Start at Login”, so this switch does not change how it starts: OpenRGB's “Custom Arguments” decide (--server starts the server).")
                : i18nd("plasma_applet_org.sparky.stereo.lights", "OpenRGB is started by an autostart entry of this account, %1, so this switch does not change how it starts: that entry's command decides (--server starts the server).", page.ownStart)
        }
        QQC2.ButtonGroup { id: login }
        QQC2.RadioButton {
            visible: EntrySettings.lightsEntryInstalled
            Kirigami.FormData.label: i18nd("plasma_applet_org.sparky.stereo.lights", "Lights at login:")
            QQC2.ButtonGroup.group: login
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "As they were when the session ended")
            checked: page.lightsAtLogin === "restore"
            onToggled: if (checked) { page.lightsAtLogin = "restore"; page.configurationChanged(); }
        }
        QQC2.RadioButton {
            visible: EntrySettings.lightsEntryInstalled
            QQC2.ButtonGroup.group: login
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "As OpenRGB's own setting “%1” says", i18nd("plasma_applet_org.sparky.stereo.lights", "Load Profile on Open"))
            checked: page.lightsAtLogin === "openrgb"
            onToggled: if (checked) { page.lightsAtLogin = "openrgb"; page.configurationChanged(); }
        }
    }
}
