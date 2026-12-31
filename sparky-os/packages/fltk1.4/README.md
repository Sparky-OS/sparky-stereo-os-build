# fltk1.4

fltk1.4 1.4.5-1+stereo3d1+lc1: Debian testing's own source with one patch of ours, for amd64 and i386: `FL_STEREO` windows on Wayland (`patches/stereo3d-wayland-egl-multiview-window.patch`).
FLTK 1.4.5 has no other way to a stereo window on Wayland.
`prepare.py` keeps our patch apart from Debian's generated `debian-changes`.

Build: as [glib2.0's](../glib2.0/README.md), with this folder and `SPARKY_DEB_BUILD_OPTIONS=nocheck`.
