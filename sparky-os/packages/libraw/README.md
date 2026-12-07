# libraw: a Nikon High Efficiency raw photo opens (queue row 642)

libraw 0.23.0~git20261207.b94e53d-0+stereo3d1+lc1 is LibRaw's master at b94e53da2e (2026-12-07) on Debian's 0.22.3-2 packaging, built by the edition for amd64.
Its library is `libraw27` (`libraw.so.27`, `libraw_r.so.27`), which stands beside Debian's `libraw25`: no file is shared, and the programs Debian built on libraw25 (ImageMagick's DNG coder, GEGL's raw loader) keep it.
The edition's own two programs that link LibRaw are rebuilt on libraw27 in [raw-photos-642](../raw-photos-642/): kf6-kimageformats (the Qt reader every Qt program and Gwenview use) and libkdcraw (Dolphin's raw thumbnails).

## What it fixes

A Nikon Z f photo saved in Nikon's High Efficiency mode does not open: LibRaw 0.22.3 says `Unsupported file format or not RAW file` (its raw data starts with a JPEG XS marker, `0xFF10`).
LibRaw's snapshot 202611 (2026-11-04) added the decoder (`src/decoders/nikonhe.cpp`, Nikon HE and HE*) and raised the library version to 27 (`LIBRAW_SHLIB_CURRENT`, `-version-info 27:0:0`): the `LibRaw` constructor takes a second argument and several public structures grew.
LibRaw has published no release with it: its newest tag is 0.22.3 (2026-10-26), its 0.22-stable branch ends there, and master has 26 commits since the snapshot, five of them hardening the Nikon HE decoder and two the CR3 parser.
Debian has 0.22.3-2 in testing and unstable and nothing in experimental (2026-12-07).

## Why this commit

b94e53da2e is master's head on 2026-12-07 ("Nikon HE/HE*, jpeg_xs_header parser: check index value after adding segment len", Alex Tutubalin): the snapshot plus every bounds check upstream added to the new decoders since.
`make-orig.sh` refuses a clone without it and a tree whose library version is not 27.

## Files

- `make-orig.sh CLONE OUT`: the orig tarball from the commit (`git archive`, one top folder, as Debian's 0.22.3 orig is the forge's tag tarball); two runs give the same bytes, `upstream.sha256` holds them.
- `source.sha256`: Debian's libraw 0.22.3-2 source package (`apt-get source --download-only libraw=0.22.3-2`, checked by apt against the signed Sources index); only its `debian/` folder is used.
- `previous.sha256`: Debian's libraw25, libraw-dev, libraw-bin and libraw-doc 0.22.3-2 for amd64 (`apt-get download`), the link gate's predecessor and the comparison's reference.
- `new-soname.py`: Debian's packaging turned to library version 27 (the package name in `debian/control` and in libraw-dev's Depends, the install and lintian override files, the symbols file); each edit must match Debian's text exactly once, or it stops.
- `libraw27.symbols`: Debian's `libraw25.symbols` under the new names, updated as Debian updates it (`pkgkde-symbolshelper batchpatch` over a build log), with every `#MISSING` comment left out: 74 symbols are new, 12 left (the one-argument constructor among them).
- `changelog-stereo3d1.txt`: the entry put above Debian's.
- `build.sh WORK PREVIOUS_DIR SOURCE_DIR UPSTREAM_DIR`: the source package once, the Lean Code source, the build with the link and start gate, `lean.release check-debs`.
  `MODE=symbols build.sh ...` makes only a plain build and writes `WORK/libraw27.symbols` from Debian's file: run it when the pinned commit moves, then review the diff and copy the file here.
- `tests/nikon-he/run.sh IMAGE DEBIAN_DEBS NEW_DEBS OUT FILE...`: LibRaw's own tools on each file with Debian's 0.22.3 and then with this build, in one container: the High Efficiency NEF fails, then decodes; the other files are controls.

## The version and the pins

`0.23.0~git20261207.b94e53d-0+stereo3d1+lc1` sorts above Debian's `0.22.3-2` and below upstream's `0.23.0` and Debian's first `0.23.0-1` (the form of [a program whose Debian source is years behind its upstream](https://github.com/Sparky-OS/sparky-stereo-os/blob/main/skills/edition-packaging/references/debian-source-years-behind-upstream.md)).
Once the repository ships it, the generated block list (`sparky-stereo-only-ours`) blocks Debian's `libraw27` (none exists), `libraw-dev`, `libraw-bin` and `libraw-doc`, and never `libraw25`, which the edition does not build: ImageMagick and GEGL keep Debian's library.

## Two generations in one process

LibRaw exports its symbols without versions (`@Base`), so when one generation sits in a process's global scope, the other generation's callers bind to it, and its structures differ: Gwenview started with Debian's `libraw_r.so.25` preloaded (`LD_PRELOAD`, the global scope) crashed opening the High Efficiency NEF with libraw27 installed (row of 2026-12-07 12:46 UTC).
That is why both programs of ours that link LibRaw move together: Gwenview links libkdcraw and loads Qt's raw reader in one process.
Measured on a fresh image with `LD_DEBUG=scopes`: ImageMagick opens its coders in a local scope (no object added to the global scope, so its DNG coder's `libraw_r.so.25` stays private), while GEGL opens every operation at `gegl_init` in the global scope (`libraw.so.25` among 327 objects).
The only programs that link GEGL are GIMP's, which load no Qt image reader; digiKam and Showfoto link ImageMagick, whose coders stay local, and carry their own LibRaw with hidden symbols.
A Qt program that starts GEGL and then reads a raw photo through Qt would meet the clash; none is on the image.

## Retirement

When Debian ships a LibRaw release with the decoder (0.23.0 or later) and its consumers are rebuilt on it, this source and the two rebuilds of raw-photos-642 leave the next round, so the block list drops their names and Debian's builds are the candidates again.

## Dependencies added or changed

None: Build-Depends and Depends are Debian's; libraw-dev depends on libraw27 instead of libraw25.
