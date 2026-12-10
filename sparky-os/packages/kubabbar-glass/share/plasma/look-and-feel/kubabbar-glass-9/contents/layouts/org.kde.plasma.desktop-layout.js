// SPDX-License-Identifier: GPL-3.0-only
// Kubabbar Glass 9's default layout: KDE's default panel, as KDE's Breeze global theme lays it out (plasma-workspace
// 6.7.4, lookandfeel/org.kde.breeze/contents/layouts/org.kde.plasma.desktop-layout.js, by the KDE community,
// GPL-2.0-or-later), which Plasma took for this look while it had no layout of its own; each panel translucent, as
// the edition's other layouts make it (queue row 685; Daniel, 2026-11-18: "the taskbar is not transparent
// enought"). The person changes it in the panel's settings.
loadTemplate("org.kde.plasma.desktop.defaultPanel")

var panelsArray = panels()
for (var i = 0; i < panelsArray.length; i++) {
    panelsArray[i].opacity = "translucent"
}

// The desktops' type and icons are the look's defaults' ([Desktop][org.kde.plasma.desktop]), which Plasma's shell gives
// every desktop it creates: this layout names none (Breeze's put them on Plasma's Image).
