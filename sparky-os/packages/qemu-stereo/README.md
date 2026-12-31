# qemu

QEMU 1:11.1.4+ds-1+stereo3d1+lc1: Debian testing's own source with the edition's 21 stereo patches (`patches/series`; 0008 is the file of `packages/full-sbs`, which carries it for its own series).
Every patch applies to this base with no fuzz, as published on 1:11.1.2+ds-3.

- 0001 to 0008: stereo scanouts in virtio-gpu, the HDMI 3D modes of its EDID, the stereo layout of a console, the GTK display's full side by side on Wayland and on the GL area, the layout told to SPICE clients.
- 0009 to 0011: a static stereo source refreshed for SPICE, with its allocation checked.
- 0012 to 0021: line-alternative layouts and their native line samples, the rutabaga disable, the GL readback bound, then L + depth (HDMI 1.4a Appendix H) read, declared and drawn through libstereo-dibr, and a refused declaration said once.

## Build

As [glib2.0's](../glib2.0/README.md), with this folder; every package is built, qemu-system-data (Architecture: all) with them, and QEMU's own tests run in the build.
Those tests need `qemu-system-data` newer than the one published, so the first build of a new version is given Debian's `qemu-system-data` of that version as an installed sibling (`SPARKY_LC_SIBLINGS_DIR=DIR SPARKY_LC_INSTALL_SIBLINGS=qemu-system-data`); the link gate takes the package this build makes.
The shared source step calls `prepare-lean.py` of this folder instead of the general integration, because QEMU's `debian/rules` names its own steps.

`prepare-lean.py` adapts the edition's already patched QEMU Debian source to the
shared Lean Code pipeline. It preserves QEMU's explicit make graph, firmware
builds, tests and control-file generator. It does not replace the stereo patches.

The source bundles the projection engine and preservation plan. Firmware under
`roms/` and target compiler/assembly fixtures under `tests/tcg/` remain authored
inputs until their respective consumers have independent qualification.

QEMU regenerates `debian/control` from `debian/control-in`. Both must retain the
checker dependencies, `libstereo-declare-dev`, `libstereo-dibr-dev` (the GTK display
draws a guest's picture with its depth through libstereo-dibr; its runtime
`Depends: libstereo-dibr1 (>= 1.17.1)` comes from the library's shlibs file) and the
edition's minimum SPICE version; changing only the generated file can produce a source package that
fails its next clean rebuild. The shared preparation function accepts simple
extra package names; versioned, architecture-qualified relations are added
through the control-stanza helper to both files.

`rebase-debian.py` belongs to `packages/full-sbs`, whose recipe of the 1:11.1.2+ds-3 source calls it.

When resuming failed package assembly, regenerate ordinary and debug-symbol staging from the qualified compiled outputs: debhelper can leave previously projected trees in `debian/.debhelper/*/dbgsym-root`, and removing just their marker would project an already projected payload.
