# An unmarked half pair is shown at its right shape (row 747)

stereo-layer 1.25.0-1+lc1 and gwenview 4:26.04.0-1+stereo3d13+lc1, on row 746's generation (stereo-layer 1.24.1-1+lc1, gwenview +stereo3d12+lc1).

- **The fault.** A picture with no 3D mark that holds a half-width pair (a 3D television's or a game's capture: 1920x1080 with each eye squeezed to 960x1080), given "Side by side, left eye first" in "3D Input Format", was shown with two narrow eyes; a half-height pair given "Top and bottom" with two flat ones. The eyes were handed over as they are, and nothing said their shown shape.
- **The change.** A packing the person chose for a picture without a mark is a packing without a size, as a mark without one is (MP4's `st3d`): the layer shows its views by the guess it already makes for such marks, `stereo_policy_video_views_by_shape()` (half when the frame has a single picture's shape, 5:4 to 12:5; Daniel's rule of 2026-10-14, named in stereo-layer ec381ca), and the person corrects a wrong guess for the file in the same menu, "Half size views" or "Full size views" (the players' words, Dragon's "Side by Side, Half Size Views"), kept beside the file's choice in the shared per-file store. No eye is resampled: the eyes go to Stereo KWin as they are, and `Picture::oneViewSize()` is the surface's viewport destination, so KWin makes the one resize. A marked file, a picture that is a pair by its shape alone and a video are shown as before.
- **Gwenview** lays the picture out itself (its document size and the zoom it hands the layer), so it needs the layer's size: `gwenview-stereo-half-size-views.patch` takes `oneViewSize()` there, and draws one view at that size where no stereo surface shows the pair and in "Left eye only" and "Right eye only". Every other program on the layer (Dolphin's previews and thumbnails, Koko, KPhotoAlbum, digiKam and Showfoto through `WidgetLayer::setSource()`, the QML `StereoPicture`) gets it from the layer without a change.

Design followed (Daniel's words, as recorded; the reading marked as the main session's is told to him, his to overrule):
- The order of a picture's decision (2026-10-13): the file's mark, then the person's choice, then the shape "a last safety net"; "the 2.5/1.2 half-or-full guess for marks without size, such as MP4 st3d". The numbers were named the single picture's range, 5:4 to 12:5, on 2026-10-14 (his words in stereo-layer ec381ca); the code's numbers are used.
- A declared file is never shape-tested (2026-11-12): the guess runs only for a file with no mark; JPS (with or without its half flags), MPO, PNG's `sTER` and the `.pns` name are shown as they declare.
- "we do not strech half res to full res internally to do it again latter to half" (2026-10-22): the eyes are handed over as they are.
- "where two paths appear differ, make sure it's a user option then and do both" (2026-10-14): the guess can be wrong, so its correction is in the per-file list.
- The per-file choice lives in the shared store, never in the file unless the person saves it there (2026-10-23). A save that would lose the half size (sTER and a new JPS descriptor have no place for it) is refused with its reason, the file and the choice untouched.
- The main session's reading (row 747's brief, not Daniel's words): a packing the person chose on an unmarked picture is a packing without a size, shown by the same guess, corrected in the per-file list.

## Files

- `patches/gwenview-stereo-half-size-views.patch`: Gwenview's stereo view takes the size one view is shown at (four files: the adapter, the raster view's mono image with a shown size, the image item's drawing of it).
- `retired-stereo-imports`: the stereo call the Gwenview patch retires by design (the one-argument `RasterImageView::setStereoMonoImage()`, now called with the shown size), appended to the given source's `debian/sparky-lean-retired-stereo-imports`; without it the link gate stops the build with "stereo imports lost".
- `changelog/gwenview.items`: the changelog items, one paragraph per item.
- `next-source.sh GIVEN.dsc OUT`: the next +lc1 source of row 746's staged gwenview +stereo3d12+lc1 (`repo/lc-successor.py --in-place --overlay`), with `libstereo-layer-dev (>= 1.25.0)` in Build-Depends.
- `round.sh WORK STEREO_LAYER_CLONE REV PUBLISHED_TREE BASE_STAGE [STEP...]`: both builds in order through `../depth-source/build.sh`, the link gate comparing with the base stage's builds.
- `archive-sources.json`: the link gate's archives (Debian testing, deb-multimedia, the edition's tree).

## Order, and why

1. stereo-layer 1.25.0 from Sparky-OS/stereo-layer branch `order747` (`stereo-layer-source.sh`; `SPARKY_BUILD_PROFILES=nocheck` as in every earlier layer build; the whole suite is run on the same commit outside the package build).
2. gwenview +stereo3d13 against it: the patch calls `Picture::oneViewSize()`, so Gwenview depends on `libstereo-layer1 (>= 1.25.0)` through the layer's shlibs.

## Dependencies added or changed

- gwenview Build-Depends: `libstereo-layer-dev (>= 1.25.0)` (from 1.24.1); the edition's own package, built in step 1.
- No other package name is new.
