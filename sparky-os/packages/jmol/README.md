# jmol

Jmol 16.5.7+dfsg-1+stereo3d1+lc1: Debian testing's own source, its display declared to Stereo KWin as a 3D area.

- `0001`: the display as a declared child of the window, full side by side; Enable 3D and "3D display settings..." in the Display menu; the preset of the pair.
- `0002`: the sentences in the edition's languages.
- `0003`: the menu bar's menus in windows of their own, so they stand over the 3D area.
- `0004`: Display Settings on the desktop session's own platform.
- `prepare.py`: libstereo-declare1 and libx11-6 (loaded through JNA, unseen by shlibs), and the programs behind "3D display settings...".

Build: as [glib2.0's](../glib2.0/README.md), with this folder; every package is Architecture: all.

Test: `sparky-os/tests/paraview-stereo/rig/jmol-case.sh` and `jmol-menu-case.sh`.
