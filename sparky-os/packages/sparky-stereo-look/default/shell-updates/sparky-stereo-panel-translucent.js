// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later
// A one-time update of Plasma's desktop shell (queue row 685): plasmashell runs each script of
// /usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates once per account, at its first start after the
// script is installed, and keeps the script's path in plasmashellrc [Updates] performed. It runs before any panel is
// shown, so it writes Plasma's own key instead of asking a panel that has no window yet.
// Every panel whose opacity was never set (no panelOpacity in plasmashellrc [PlasmaViews][Panel ID], which Plasma
// reads as Adaptive) becomes Translucent, as the edition's layouts make a new account's panels (Daniel, 2026-11-18:
// "the taskbar is not transparent enought"; 2026-11-26, of his station's always translucent panel: "here is
// excelent"). A panel whose opacity the person chose (the key present, whatever its value) is left as it is.
var views = ConfigFile("plasmashellrc", "PlasmaViews");
var all = panels();
for (var i = 0; i < all.length; i++) {
    var view = ConfigFile(views, "Panel " + all[i].id);
    if (view.keyList.indexOf("panelOpacity") === -1) {
        view.writeEntry("panelOpacity", 2); // PanelView::Translucent (0 Adaptive, 1 Opaque)
    }
}
