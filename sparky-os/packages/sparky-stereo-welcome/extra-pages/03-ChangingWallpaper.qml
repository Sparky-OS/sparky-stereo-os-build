/*
 *  SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
 *
 *  SPDX-License-Identifier: GPL-3.0-or-later
 */

// Stereo Variety, written only from what the package does (variety 0.9.2-1+stereo3d3+lc1, rows 677, 676, 980):
// - a new account starts it at its first login (/etc/skel/.config/autostart/variety.desktop) and its first start asks
//   nothing (data/config/variety.conf: first_run_dialogs = False); it changes the wallpaper at start and every 180 s;
// - its sources: the folders where Debian and KDE put wallpapers, and every online source that needs no setting, ticked;
// - while NetworkManager says the connection is metered it downloads nothing and says so once; afterwards it downloads
//   again by itself (VarietyWindow.watch_metered);
// - "Change wallpaper every" and "Start Variety when the computer starts" are in its Preferences, the window the button
//   opens (variety --preferences). Its own words are quoted as its catalogues have them in each language.
// The page's condition: shown only where Variety is installed (sparky-stereo-welcome-variety.sh sets the flag).

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

import org.kde.plasma.welcome as Welcome

Welcome.Page {
    id: root

    show: Welcome.Distro.flag("Variety")

    heading: i18ndc("sparky-stereo-welcome", "@title:window", "A Wallpaper That Changes by Itself")
    description: xi18ndc("sparky-stereo-welcome", "@info:usagetip",
                         "Stereo Variety changes the wallpaper by itself, every three minutes, and starts by itself at every login. The first time, it asks nothing: its online sources are already ticked in its Preferences, beside the folders of this computer where wallpapers are kept.<nl/><nl/>On a metered connection it downloads nothing: it keeps changing with the pictures of this computer and the ones it already saved, and downloads again by itself once the connection is no longer metered.<nl/><nl/>To keep the picture you have, untick “Change wallpaper every” in its Preferences. To stop Variety, untick “Start Variety when the computer starts” there too: it does not start again at the next login.")

    topContent: [
        ColumnLayout {
            Layout.topMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            Kirigami.InlineMessage {
                id: failed
                objectName: "failed"
                Layout.fillWidth: true
                type: Kirigami.MessageType.Error
                showCloseButton: true
            }
            QQC2.Button {
                objectName: "openVarietyPreferences"
                icon.name: "variety"
                text: i18ndc("sparky-stereo-welcome", "@action:button", "Open Variety's Preferences")
                onClicked: Welcome.Utils.runCommand("variety --preferences", (status, message) => {
                    if (status !== 0) {
                        failed.text = message;
                        failed.visible = true;
                    }
                })
            }
        }
    ]
}
