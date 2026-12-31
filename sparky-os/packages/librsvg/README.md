# librsvg

librsvg 2.63.5-1+stereo3d1+lc1: Debian testing's own source with one patch of ours, for amd64 and i386: every CSS colour is read and drawn at more than 8 bits (`patches/stereo3d-css-colour-precision.patch`, also at github.com/Sparky-OS/librsvg, branch stereo3d-css-colour-2.63).

No source needs a Lean Code preserve plan: the Rust sources and the test corpus are no language it projects, and the vendored crates live in `debian/`, which it leaves alone.
Proof: `../tests/css-colour/` (the colour corpus against the specifications' sample code) and the unit tests in `rsvg/src/color.rs`.
Build: as [glib2.0's](../glib2.0/README.md), with this folder and `SPARKY_DEB_BUILD_OPTIONS=nocheck`.
