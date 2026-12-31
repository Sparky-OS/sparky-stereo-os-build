# Marble with the Qt Quick item's stereo globe

marble 4:26.04.0-2+stereo3d6 is the published 4:26.04.0-2+stereo3d5 source with one patch of its own,
`patches/0005-Show-the-stereo-globe-of-a-Qt-Quick-item-in-any-window.patch`:

- `MarbleMap::stereoSeparation(sunk, popped)`: the largest separation for `paintStereo()` that keeps every pixel of the view
  inside the person's depth limits (the globe's near side the nearest pixel, the sky the farthest where it shows), one function
  for `MarbleWidget` and the Qt Quick item.
- `MarbleQuickItem` (QML `MarbleItem`) shows its pair in any window, Plasma's shell included, with that separation from the limits
  Stereo KWin sends (libstereo-declare, read on the GUI thread); `stereo3DShown`, `stereo3DProblem`, `stereo3DRenderScale` and
  `surfacePoints` (marks on the globe's surface, drawn in both eyes) for programs that use it, the RadioGlobe widget first.
- `StereoLayer` shares libstereo-declare with the rest of the process (started on Qt's queue, `EBUSY` taken as started, never
  finished by the layer) and declares its surface before its first buffer.
- The layer no longer calls `stereo_declare_wayland_finish`, which the published build did: `patches/debian/` adds
  `debian/sparky-lean-retired-stereo-imports` with the reason, so the link gate lets that one lost import through
  (`lean/archive.md`, "A stereo call retired on purpose") and still stops on any other.

The source branch is our Marble's `order818` (Marble 26.04.0, the published series, then the change).
The build reuses the transition rebuild's container: `build.sh WORK POOL_DIR PREVIOUS_DIR` with `SPARKY_PUBLISHED_TREE`,
`SPARKY_LC_ARCHIVE_DIR` and `SPARKY_BUILD_IMAGE` set (`../transition-rebuilds/README.md`), the patches added to the end of the
series through `PATCHES_DIR`, and the files of `patches/debian/` added to `debian/`.
The container is named by `SPARKY_CONTAINER_NAME` when it is set.
The in-build link and start gate resolves the candidates from the signed archives over HTTPS, so the container has network.

## The rebuild for Debian's Qt WebEngine 6.140

`make-source-9.sh PUBLISHED.dsc OUT IMAGE` makes marble 4:26.04.0-2+stereo3d9: the published +stereo3d6 source with one
changelog entry and one more patch, for `../../release/build-from-lc-dsc.sh` (amd64). The published `marble-maps` names
`qt6-webengine-private-abi (= 6.11.2)`; Debian testing's Qt WebEngine provides 6.140.0 since December 2026.
The patch is `../../translations/marble-order46c-catalogues.patch`, the four sentences of the 3D globe in nine
languages. It lay in the build tree since 20 November 2026 and was in no source's series: `packages/catalogue-rebuilds` named it for
a +stereo3d5 that was never built, and the later +stereo3d5 and +stereo3d6 started from the published source.
+stereo3d7 (the same rebuild without the patch) and +stereo3d8 (the patch had the text of Marble Maps' button, "Stereo 3D", in
`po/*/marble.po`, which Marble Maps never reads: its domain is `marble-maps`) were never published. 

## The rebuild for Qt WebEngine 6.14.1

`make-source-10.sh PUBLISHED.dsc OUT IMAGE` makes marble 4:26.04.0-2+stereo3d10: the published +stereo3d9 source with one
changelog entry and no other change (only the bundled Lean Code toolkit follows this tree), for
`../../release/build-from-lc-dsc.sh` (amd64). Debian's Qt WebEngine 6.14.1 provides `qt6-webengine-private-abi (= 6.140.1)`
and the published `marble-maps` names 6.140.0.

The rebuilt `marble-maps` names no `qt6-webengine-private-abi` at all, and that is right: it calls one public function of
Qt WebEngine Quick. Its private functions are Qt QML's, which `qt6-declarative-private-abi` names. The old relation came from the
symbols files, where the version name `Qt_6_PRIVATE_API` was resolved against the first library that lists it; Patrick Franz
corrected them in Debian's qt6-webengine 6.140.1+dfsg-1. Later moves of Qt WebEngine need no rebuild for this reason.

A package that does use Qt WebEngine's private functions needs a rebuild at every move: look for one with
`grep -r 'qt6-webengine-private-abi' dists/*/main/binary-*/Packages` over the published tree and compare the version with
the one Debian's `libqt6webenginecore6` provides.
`make-source-11.sh PUBLISHED.dsc OUT IMAGE` makes +stereo3d11 from the published +stereo3d10 the same way: no source change, built again so that its build record names a commit of the published packaging tree.
The recipe's next generation of its own is +stereo3d12.
