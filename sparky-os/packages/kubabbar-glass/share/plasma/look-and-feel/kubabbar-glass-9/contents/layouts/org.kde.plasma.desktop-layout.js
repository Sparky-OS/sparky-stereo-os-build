// SPDX-License-Identifier: GPL-3.0-only
// Kubabbar Glass 9's default layout: KDE's default panel and the desktops on Plasma's Image, as KDE's Breeze global theme lays
// them out (plasma-workspace 6.7.4, lookandfeel/org.kde.breeze/contents/layouts/org.kde.plasma.desktop-layout.js, by
// the KDE community, GPL-2.0-or-later), which Plasma took for this look while it had no layout of its own; each panel
// translucent, as the edition's other layouts make it (queue row 685; Daniel, 2026-11-18: "the taskbar is not
// transparent enought"). The person changes it in the panel's settings.
loadTemplate("org.kde.plasma.desktop.defaultPanel")

var panelsArray = panels()
for (var i = 0; i < panelsArray.length; i++) {
    panelsArray[i].opacity = "translucent"
}

var desktopsArray = desktopsForActivity(currentActivity())
for (var j = 0; j < desktopsArray.length; j++) {
    desktopsArray[j].wallpaperPlugin = "org.kde.image"
}
