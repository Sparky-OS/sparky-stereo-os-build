# Versions for this recipe; builders must not invent dependency versions.
GTK_VERSION=20261213.1221~sparky9~0+lc1   # KDE's one-time gtk_theme update done for every account, the sync the one writer of a new account's GTK theme; before: Kubabbar Glass 9's GTK 4 scroll arrows and always-visible bars
GLASS_VERSION=20261210.685.2~sparky9~0+lc1   # the desktops on the edition's Stereo Image and a panel's default from the look's defaults, the layout naming no type; before: each panel of its default layout translucent, the panel's opacity a choice
LOOK_MIN_VERSION=20261210.685.2~sparky9~0+lc1   # the sparky-stereo-look whose one-time update makes never-set panels translucent and whose plasma-workspace reads the panel's default from the look: the family's styles offer the opacity choice from this version on
MENUBAR_VERSION=20261210.685.2~sparky9~0+lc1   # the menu bar package: its layout names no wallpaper type, its defaults name Stereo Image and the panel's default; before: the dock's Stereo Browser
# The original GTK package introduced Kubabbar-Glass's unchanged gtk-3.0/4.0
# themes and the kubabbar-glass colour-scheme mapping used by both looks.
# They consume those names, not a version-specific ABI, so equality is unnecessary; the Glass look's
# colours and its GTK theme's are corrected together, so the minimum is the GTK build that carries them.
GTK_MIN_VERSION=20261125~sparky9~0
GLASS9_VERSION=20261210.685.2~sparky9~0+lc1   # Kubabbar Glass 9: as GLASS_VERSION
GTK9_MIN_VERSION=20261127~sparky9~0   # the sparky-stereo-gtk that carries Kubabbar Glass 9's GTK themes with GTK 4's steppers and the bars always visible
GTK4_STEPPERS_MIN_VERSION=4.24.1+ds-1+stereo3d4~   # the edition's GTK 4 whose scrollbars have steppers a theme can turn on (sparky-os/packages/gtk4)
MENUBAR_MIN_VERSION=20261014.6~sparky9~1   # the menu bar package that carries the family's launcher logo
KVANTUM_MIN_VERSION=1.1.8-1+stereo3d1~   # the edition's Kvantum, which knows scroll_arrows_together (sparky-os/packages/kvantum)
