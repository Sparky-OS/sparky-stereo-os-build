# An unmarked wide picture is flat when its halves are two pictures (rows 1311 and 1314)

stereo-layer 1.26.0-1+lc1, on the newest generation in the published tree and the accepted stages, stereo-layer 1.25.0-1+lc1 (row 747); and kio-extras 4:26.08.3-1+stereo3d6+lc1, on the newest kio-extras anywhere, 4:26.08.3-1+stereo3d5+lc1 (row 681, published in round r1215a), so the fix reaches Dolphin on a machine that already has thumbnails.

- **The fault.** Since 1.17.3 an unmarked picture in the shape of a pair (2:1 to 3.6:1) is a side-by-side pair by its shape alone, so a flat drawing, banner, strip, chart or screenshot of that shape is cut in two in every program on the layer and in Dolphin's thumbnails (row 1311: ten drawings in Gwenview). Three real two-camera pairs were taken for red-cyan pictures by their colours (row 1314).
- **The change.** Inside the band, an unmarked picture with no per-file choice is flat only when its halves are certainly two different pictures (`stereo_policy_picture_two_pictures()`, new in libstereo-policy1, on the sample the layer makes: both halves at 256 pixels wide with Qt's smooth scaling); halves that match and halves with too little to compare stay a pair. Halves that match are not handed to the colour test; otherwise it runs first, as before. A thumbnail decodes such a picture at its own size, so it gets the viewer's sample and verdict. Each decision is one line in the log category `org.sparky.stereo.picture`. The layer's tests carry the samples of row 1311's sets with their verdicts (`autotests/twopictures`).
- **Not changed.** Lane 473y's two wood-panel pairs have no block with structure at the sample, so the colour test still runs first on them and still takes them for red-cyan pictures, as on 1.25.0: by the decided order, a real pair and a red-cyan picture with too little to compare cannot be told apart (row 1311's report).

Design followed (Daniel's words as recorded; the main session's direction is marked as its own):
- The order of a picture's decision (2026-10-13): the file's mark, then the person's choice, then the shape, "a last safety net". A marked file and a file with a per-file choice are never tested (2026-11-12).
- The band, 2:1 to 3.6:1; the shape never says top and bottom; a Photo Sphere is never a pair (2026-10-13).
- The direction (row 1311's brief and its continuation 2, the main session's, not Daniel's words): "every doubt stays a pair"; a picture is flat only when its halves are positively two different pictures; no new option, no new sentence; the per-file choice corrects either mistake.

## Dolphin's cached thumbnails: kio-extras +stereo3d6

A thumbnail KIO cached keeps the verdict of the layer that made it: on a cache 1.25.0 filled, 1.26.0 alone still shows the drawings cut in two and the real pairs flat, because KIO takes a cached thumbnail as current while its file's address, time and size match and its thumbnailer's version is not newer than the one written in the thumbnail (`Software`: "KDE Thumbnail Generator Images (GIF, PNG, BMP, ...) (v4)"; KIO 6.32, `src/gui/thumbnailcache_p.cpp`, `isCurrentVersion()`). `patches/kio-extras-thumbnailer-versions-1311.patch` raises the versions of the two thumbnailers that ask the layer about an unmarked still picture (`Stereo::Picture::loadPair()`): images 4 to 5, JPEG 6 to 7, as ORDER 504 did for the shape rule. Each of their cached thumbnails is made again once, at the next visit of its folder; nothing deletes a cache, and a person's files and choices are untouched.

Not raised, because the change cannot alter what they make: SVG (2; the layer never reads a drawing's pixels or shape), 3MF (1; it does not call the layer) and films (ffmpegthumbs, 3; the video band and its own packing, never the halves' question). A thumbnail Gwenview wrote into the shared cache (`Software: Gwenview`) never held the layer's verdict, and KIO keeps it whatever the version.

The step builds kio-extras after the layer, so `dh_makeshlibs -V` in stereo-layer gives it `libstereo-layer1 (>= 1.26.0)`: the new version number is never installed beside the old verdict, which would cache 1.25.0's thumbnails under it.

## Files

- `round.sh WORK STEREO_LAYER_CLONE REV PUBLISHED_TREE [STEP...]`: row 747's `round.sh` (the layer: its source through `../depth-source/stereo-layer-source.sh`, the build through `../depth-source/build.sh` with `SPARKY_BUILD_PROFILES=nocheck`, the whole suite run on the same commit outside the package build), then row 681's kio-extras step; the link gate compares each with its published build.
- `next-source-kio-extras.sh PUBLISHED.dsc OUT`: the next kio-extras source, from the published +stereo3d5+lc1 only, as `../mount-this-folder-681/next-source.sh` (the patch appended to the series, the changelog entries by `../../repo/lc-successor.py --in-place --overlay`).
- `patches/kio-extras-thumbnailer-versions-1311.patch`, `changelog/kio-extras.items`.
- `archive-sources.json`: the link gate's archives (Debian testing, deb-multimedia, the edition's tree), as row 747's.

## No other program is rebuilt

1.26.0 adds one exported symbol and changes none: every program on the layer calls `Picture::load()`, `loadPair()`, `fromImages()` or `fromReader()` as before, and the rule is inside the library. Each of the 36 published packages that depend on libstereo-layer1 or libstereo-policy1 takes only symbols 1.26.0 still exports (measured by their undefined dynamic symbols against 1.26.0's exports), and each one's Depends (at most `>= 1.25.0`) is met by 1.26.0. kio-extras is rebuilt for its thumbnailers' versions, not for a symbol.

## Dependencies added or changed

No dependency is added or dropped, and no package name is new. kio-extras' existing Depends on libstereo-layer1 rises from `>= 1.24.0` to `>= 1.26.0` by the build (above).
