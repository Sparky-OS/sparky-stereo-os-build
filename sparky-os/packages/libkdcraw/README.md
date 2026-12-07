# libkdcraw: a Canon CR3 photo gets its thumbnail (queue row 642)

libkdcraw 26.04.0-1+stereo3d1+lc1 is Debian's 26.04.0-1 with one upstream commit, built by the edition for the first time.
The recipe is the form of [a Debian base library with one upstream commit](https://github.com/Sparky-OS/sparky-stereo-os/blob/main/skills/edition-packaging/references/a-debian-base-library-with-one-upstream-commit.md) (glib2.0's), for amd64 only: no 32-bit program of the edition loads libkdcraw.

## What it fixes

On a fresh image, Dolphin showed no thumbnail for a Canon CR3 photo, while Gwenview opened it (LibRaw reads CR3).
Dolphin's raw thumbnailer (`rawthumbnail`, kdegraphics-thumbnailers) asks `KDcraw::loadEmbeddedPreview()`, which refuses a file whose extension is not in `rawFiles()`; `*.cr3` was not there.
Upstream added it in b5ed7c4e (Dmytro Melomanych, 2026-08-18, KDE bug 489045), which is in 26.11.80, 26.11.90 and the 26.12 branch, in no final release on 2026-12-07; Debian has 26.04.0-1 in testing and unstable, and its packaging's next entry (26.04.0-2, unreleased) only fixes a Multi-Arch hint.

## Files

- `patches/0001-Add-Canon-CR3-file-format-support.patch`: the commit, unchanged, with its DEP-3 header (the author by name, no address).
- `changelog-stereo3d1.txt`: the entry put above Debian's.
- `source.sha256`: Debian's source package, fetched with `apt-get source --download-only libkdcraw=26.04.0-1` (checked by apt against the signed Sources index).
- `previous.sha256`: Debian's binaries 26.04.0-1+b1 for amd64, fetched with `apt-get download`, the link gate's predecessor and the comparison's reference.
- `build.sh WORK PREVIOUS_DIR SOURCE_DIR`: the source package once, the Lean Code source, the build with the link and start gate, `lean.release check-debs`.
- `tests/cr3-embedded-preview/run.sh IMAGE REPO_DIR NEW_DEBS OUT FILE...`: the reproducer, red on Debian's build and green on ours with one binary in one container.

## The version and the pins

`26.04.0-1+stereo3d1+lc1` sorts above Debian's `26.04.0-1+b1` and every later binary rebuild of 26.04.0-1 (`+bN`), and below Debian's next revision `26.04.0-2`.
Once the repository ships it, the generated block list (`sparky-stereo-only-ours`) pins Debian's and deb-multimedia's `libkdcrawqt6-5` and `libkdcrawqt6-dev` at -1, so ours stays the candidate when Debian uploads 26.04.0-2.
Debian's i386 build is blocked by the same file, as for every name the repository ships for amd64 only; no i386 package on an image needs it.

## Retirement

When Debian ships a libkdcraw release that has the commit (26.12.0 or later), this source is left out of the next round, so the block list drops its names and Debian's build is the candidate again.

## Dependencies added or changed

None: Build-Depends and Depends are Debian's.
