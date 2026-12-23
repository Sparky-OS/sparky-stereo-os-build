# stereo-werkkzeug

**For** whoever builds, updates or reviews the edition's package of Stereo Werkkzeug (row 1012): procedural textures from Farbrausch's werkkzeug3, made with AI partners.

The program lives in the edition's fork of Farbrausch's tree, [Sparky-OS/fr_public](https://github.com/Sparky-OS/fr_public), folder `stereo_werkkzeug/`; its own README says what it does.
This folder builds one binary package, `stereo-werkkzeug`: the KDE editor (`stereowerkkzeug`), the command `wz`, the partners' server `swz-mcp`, and in `/usr/libexec/stereowerkkzeug` the drawing process `swz-draw`, the fitter's adapter `swz-fit` and the fitter `swz-p2p`.

## The source

`make-orig.sh` makes nine upstream tarballs, the same bytes each time (`origs.sha256` checks them):

- `stereo-werkkzeug_0.9.orig.tar.xz`: fr_public at the commit `make-orig.sh` names, only the parts the build and its tests read (the root README, `stereo_werkkzeug/`, `altona_wz4/wz4/`, `ktg/`, six werkkzeug3 sources and `werkkzeug3/data/kkrieger.k`).
- `stereo-werkkzeug_0.9.orig-COMPONENT.tar.xz`, for freetype, harfbuzz, sheenbidi, plutovg, plutosvg, libpng, zlib and brotli: Debian forky's own source package of each, pinned by its `.dsc`'s SHA-256, as `dpkg-source -x` unpacks it (Debian's patches applied), without FreeType's demo and docs components, HarfBuzz's `test/` and `perf/`, and SheenBidi's `Tools/`.
  The core compiles them in, so that a texture draws the same bytes with glibc, with musl and in WebAssembly; `debian/rules` names them the way the tree's two builds look for them.

A Debian revision keeps the upstream tarballs of its upstream version byte for byte: later fr_public commits are carried in `debian/patches`, one patch per commit, each naming its commit (`Origin:`). 0.9-2 carries the seven commits of row 1012's continuation (the preview's picture inside its room, the help of `wz` and `swz-mcp` with its manual pages and translations).

`lean-preserve.json` keeps as written the files the tree's own generators and checks read as text (musl's files, checked by SHA-256; the operator file `patch_wz3.py` edits; werkkzeug3's tables `gen_optable` reads; FreeType's options and plutovg's rasteriser, which `gen_headers.py` edits; pull request #108's carried files).
Only C and C++ are projected (the recipe names no other language in `debian/sparky-lean-languages.json`), so the Zig sources that `tests/help-check.sh` reads as text stay as written without a preserve entry.

## Build

```sh
REPO=/var/tmp/sparky-repo-current SPARKY_SCRATCH=/scratch SPARKY_LC_ARCHIVE_DIR=/path/to/lc-archive \
  DEBIAN_SOURCES=/path/to/the-eight-debian-sources \
  bash build.sh OUT /path/to/sparky-stereo-os-build /path/to/fr_public
```

Without `DEBIAN_SOURCES` the eight sources are fetched from snapshot.debian.org (20261112T120000Z).
The Lean Code gate's bubblewrap needs open system paths, which the launcher gives to the build user's own container and never to root's ([the build launcher and the host](https://github.com/Sparky-OS/sparky-stereo-os/blob/main/skills/edition-packaging/references/the-build-launcher-and-the-host.md)); where no container may have them, `SPARKY_BUILD_IN_GUEST=1` builds in a QEMU guest instead (`tools/recipe-in-guest/dh-lean-in-guest.sh`, with `SCRATCH` holding a guest made by `buildguest-build.sh`, `TOOLS_IMAGE`, `SPARKY_BUILD_IMAGE`, `PREFIX`).
`SPARKY_LC_ARCHIVE_DIR` holds `sources.json`: Debian testing, deb-multimedia forky and the edition's tree as `file:/repo`, with the keyrings the build container installs.

The build runs the editor's catalogue checks, the C interface's tests, the packed graphs of earlier builds (`tests/stg-generations/check.sh`), `appstreamcli validate` and `desktop-file-validate`.

## Proof

`tests/` holds the installed proof: apt from a local repository in the published set, the program started from Plasma's application menu, a picture fitted, the 3D preview, the first-use question for the AI partner, a partner's call, the removal; see `tests/README.md`.
