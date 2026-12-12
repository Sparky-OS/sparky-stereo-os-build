# A saved correction keeps showing, and a correction can be saved into a PNG (ORDER 746)

stereo-layer 1.24.1-1+lc1 and gwenview 4:26.04.0-1+stereo3d12+lc1.

- **W1.** In Gwenview, after "Save the correction into the file" the open picture was shown flat (or with its eyes the other way round) until it was opened again. The stereo view decoded the document's bytes from before the save, while the save had moved the correction from the per-file store into the file.
- **W2.** The stereo layer's `Picture::saveCorrection()` refused every PNG ("A correction can be saved into JPEG, JPS and MPO pictures only"), although the edition's sView writes PNG's `sTER` chunk.

Design followed (Daniel's words, as recorded):
- Never touch the user's file on your own (2026-10-23): "change it to offer the user to save to the file"; "when accepted, it's apply to the file and leave the option unmarked". After the save the file carries the correction and the stored choice is cleared, so the view must show the file as it now is: the same pair.
- Nothing fails silently (2026-11-01): "either it works or not and the user must know". What `sTER` cannot describe is refused with its reason; nothing is padded, cut or converted.
- The whole specification, tied to its clause (2026-10-04, 2026-10-05): every value written and every case refused quotes Extensions to the PNG 1.2 Specification, version 1.4.0, section 3.6 (in the layer's `docs/picture-metadata-save.md`).

## Files

- `patches/gwenview-stereo-reload-after-save.patch`: Gwenview's stereo view reads the file again when it changed on disk (identity: device, inode, size, modification time), keeps its picture while the document reloads, and decodes it once loaded. Upstream was searched first: Gwenview's master has no change on this since 26.04.0; its open merge request [!338](https://invent.kde.org/graphics/gwenview/-/merge_requests/338) (Bojidar Marinov, KDE bug 505972) reloads cached documents on a folder change and, measured on this base, brings the pair back only after the window's stereo surface went away for 60 ms; this patch does not need it.
- `changelog/gwenview.items`: the changelog items, one paragraph per item.
- `next-source.sh GIVEN.dsc OUT`: the next +lc1 source of the published gwenview +stereo3d11+lc1 (`repo/lc-successor.py --in-place --overlay`), with `libstereo-layer-dev (>= 1.24.1)` in Build-Depends.
- `round.sh WORK STEREO_LAYER_CLONE REV PUBLISHED_TREE [STEP...]`: both builds in order through `../depth-source/build.sh` (the link gate's folder made from `archive-sources.json`).
- `archive-sources.json`: the link gate's archives (Debian testing, deb-multimedia, the edition's tree).

## Order, and why

1. stereo-layer 1.24.1 from Sparky-OS/stereo-layer (`stereo-layer-source.sh`; `SPARKY_BUILD_PROFILES=nocheck` as in every earlier layer build, since its tests need the KImageFormats plugin, which needs the layer's policy library; the whole suite is run on the same commit outside the package build).
2. gwenview +stereo3d12 against it: it depends on `libstereo-layer1 (>= 1.24.1)` through the layer's shlibs, so Gwenview always comes with the PNG save.

Both successors are made from the published generation (round r1212a): no staged generation of either was newer.

## Which programs gain the PNG save

Every program that offers "Save the correction into the file" through the layer's menu (`Stereo::FileChoiceMenu`, QML `FileChoiceMenu`) or calls `Picture::saveCorrection()` itself: Gwenview, Dolphin, Koko, KPhotoAlbum, digiKam and Showfoto, and Kdenlive's 3D stills. sView keeps its own writer of the same rule.

## Dependencies added or changed

- gwenview Build-Depends: `libstereo-layer-dev (>= 1.24.1)` (from 1.19.2); the edition's own package, built in step 1.
- No other package name is new.
