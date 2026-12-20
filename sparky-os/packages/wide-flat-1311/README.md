# An unmarked wide picture is flat when its halves are two pictures (rows 1311 and 1314)

stereo-layer 1.26.0-1+lc1, on the newest generation in the published tree and the accepted stages, stereo-layer 1.25.0-1+lc1 (row 747).

- **The fault.** Since 1.17.3 an unmarked picture in the shape of a pair (2:1 to 3.6:1) is a side-by-side pair by its shape alone, so a flat drawing, banner, strip, chart or screenshot of that shape is cut in two in every program on the layer and in Dolphin's thumbnails (row 1311: ten drawings in Gwenview). Three real two-camera pairs were taken for red-cyan pictures by their colours (row 1314).
- **The change.** Inside the band, an unmarked picture with no per-file choice is flat only when its halves are certainly two different pictures (`stereo_policy_picture_two_pictures()`, new in libstereo-policy1, on the sample the layer makes: both halves at 256 pixels wide with Qt's smooth scaling); halves that match and halves with too little to compare stay a pair. Halves that match are not handed to the colour test; otherwise it runs first, as before. A thumbnail decodes such a picture at its own size, so it gets the viewer's sample and verdict. Each decision is one line in the log category `org.sparky.stereo.picture`. The layer's tests carry the samples of row 1311's sets with their verdicts (`autotests/twopictures`).
- **Not changed.** Lane 473y's two wood-panel pairs have no block with structure at the sample, so the colour test still runs first on them and still takes them for red-cyan pictures, as on 1.25.0: by the decided order, a real pair and a red-cyan picture with too little to compare cannot be told apart (row 1311's report).

Design followed (Daniel's words as recorded; the main session's direction is marked as its own):
- The order of a picture's decision (2026-10-13): the file's mark, then the person's choice, then the shape, "a last safety net". A marked file and a file with a per-file choice are never tested (2026-11-12).
- The band, 2:1 to 3.6:1; the shape never says top and bottom; a Photo Sphere is never a pair (2026-10-13).
- The direction (row 1311's brief and its continuation 2, the main session's, not Daniel's words): "every doubt stays a pair"; a picture is flat only when its halves are positively two different pictures; no new option, no new sentence; the per-file choice corrects either mistake.

## Files

- `round.sh WORK STEREO_LAYER_CLONE REV PUBLISHED_TREE`: row 747's `round.sh` with its layer step only: the source through `../depth-source/stereo-layer-source.sh`, the build through `../depth-source/build.sh` with `SPARKY_BUILD_PROFILES=nocheck` (the whole suite is run on the same commit outside the package build), the link gate comparing with the published 1.25.0-1+lc1.
- `archive-sources.json`: the link gate's archives (Debian testing, deb-multimedia, the edition's tree), as row 747's.

## No program is rebuilt

1.26.0 adds one exported symbol and changes none: every program on the layer calls `Picture::load()`, `loadPair()`, `fromImages()` or `fromReader()` as before, and the rule is inside the library. Each of the 36 published packages that depend on libstereo-layer1 or libstereo-policy1 takes only symbols 1.26.0 still exports (measured by their undefined dynamic symbols against 1.26.0's exports), and each one's Depends (at most `>= 1.25.0`) is met by 1.26.0.

## Dependencies added or changed

None. No package name is new.
