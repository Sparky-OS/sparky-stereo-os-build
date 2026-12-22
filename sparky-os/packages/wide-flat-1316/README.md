# What 1.26.0 left of the halves' question (rows 1316 and 1318, row 1311's continuations 4 to 6)

stereo-layer 1.26.3-1+lc1, kio-extras 4:26.08.3-1+stereo3d9+lc1, dolphin 4:26.08.0-1+stereo3d13+lc1 and kphotoalbum 6.2.0-1+stereo3d5+lc1, on the newest generations anywhere: stereo-layer 1.26.0-1+lc1 and kio-extras +stereo3d6+lc1 (row 1311, accepted and staged), dolphin +stereo3d10+lc1 and kphotoalbum +stereo3d4+lc1 (published in round r1215a).
stereo-layer 1.26.1-1+lc1, kio-extras +stereo3d7+lc1 and dolphin +stereo3d11+lc1 (continuation 4), and 1.26.2-1+lc1, +stereo3d8+lc1 and +stereo3d12+lc1 (continuation 5), were built and never accepted; their versions are not used again.

- **Transparency over black and over white.** 1.26.0 compared a picture with transparency as it shows over black, so a black drawing on a transparent background had no edge left and stayed a pair by "too little to compare". Any one ground hides the ink as bright as it is (mid grey, in 1.26.1 and 1.26.2, hid #777777 to #8c8c8c and an ordinary red), so 1.26.3 asks over black and over white, and the picture is flat when its halves are two pictures over either.
- **The shown shape.** An unmarked picture turned by its file's own orientation (EXIF 2 to 8 in a JPEG, JPEG XL's and HEIF's own; an AVIF's reader applies it itself) is judged as it is shown, on every route of the layer: the band, the halves' question and the eyes of a pair come from the picture as shown, and a flat one is handed over turned as shown. A marked file is read as before.
- **A save shows the same eyes.** "Save the correction into the file" compares the eyes the file then shows with those shown before, before it replaces the file. A mark is read for the picture as stored, so an unmarked picture stored turned is refused with that reason, untouched, its choice kept, and the save is not offered for it.
- **A kept swap alone does not say what a file is.** The packing is decided as without a choice (the halves, then the colours), and then the eyes are swapped.
- **KPhotoAlbum turns only what is left.** `Picture::load()` hands an unmarked picture over turned by its file's orientation; KPhotoAlbum's viewer turned it again by its database's angle. It now takes off what the layer applied (`Picture::appliedOrientation()`), and libstereo-layer1 Breaks an older kphotoalbum. The other callers of `load()` add no turn of their own.
- **A picture not decoded whole.** Where the whole decode fails (Qt's allocation limit), a thumbnail (`loadPair()`) reads the picture again scaled where its format's reader can scale, to the thumbnail's size and never narrower than the halves' sample, and compares the halves from that; the shape is the file's own, and the log says both. `load()` gives no picture for it, as 1.26.0 did, and says why: a warning in `org.sparky.stereo.picture` and the new `load()` overloads' `problem` argument.
- **Marks wherever they stand.** A mark is read from all of a JPEG's marker segments before its first scan and all of a PNG's chunks before its picture data, not from the first MiB.
- **Dolphin offers "3D Input Format"** on every unmarked picture shown in the shape of a pair, flat or not (`Stereo::Picture::unmarkedInPairShape()`, which reads headers; a HEIF, whose reader decodes the picture to say its size, is told by its boxes where it is outside that shape, or holds nothing but its picture); the context menu asks until the first such file, the entry's own menu finds them all when it is opened, and a change of the selection reads none.
- **The swap and the save are per file.** Dolphin tells the menu which files it shows as pairs (`FileChoiceMenu::setFiles()` with the content and the pairs), and "Swap left and right eyes" and "Save the correction into the file" go only into those; Dolphin's own swap action too. The layer finds what needs a decode (the save of a file kept as Not 3D, the size of the views) only when the menu is about to be shown.
- **A folder's preview** took a file's cached thumbnail whatever version made it, so after the thumbnailers' versions went up it still showed a flat drawing as the left half of an older pair until the folder was opened. kio-extras now applies KIO's own version rule there and writes the version into the thumbnails it makes.

Design followed (Daniel's words as recorded; the main session's direction is marked as its own):
- The order of a picture's decision (2026-10-13): the file's mark, then the person's choice, then the shape, "a last safety net". A marked file and a file with a per-file choice are never tested (2026-11-12).
- "Either it works or not and the user must know" (2026-11-01): a picture whose halves could not be compared is a pair by its shape, and the log says why (the main session: "a designed path is not a fallback"); a picture that cannot be decoded whole is not replaced by a reduced one, and the reason is said.
- "A correction for 3D is not offered on 2D content" (2026-10-23): the swap and the save, per file.
- Continuations 4 to 6's settled points (the main session's): a drawing on transparency flat whatever its ink, the save that shows the same eyes or is refused, a kept swap alone that says nothing of the file, the shown shape on every route, the scaled second read for a thumbnail when each half is at least 256 pixels, the folder preview, the menu inside the band and nothing decoded at a change of the selection, the copyright file.

## The thumbnailers' versions

A thumbnail KIO cached keeps the verdict of the layer that made it until its thumbnailer's version is newer than the one written in it (`Software`: "KDE Thumbnail Generator NAME (vN)"; KIO 6.32, `FilePreviewJob::isCacheValid()`). `patches/kio-extras-thumbnailer-versions-1316.patch` raises, past the 6 and 8 of +stereo3d7 and the 7 and 9 of +stereo3d8:

- **image, 5 to 8:** PNG, WebP, JPEG XL, HEIF, AVIF and the other formats: a drawing on a transparent background, and a picture turned by its file's orientation.
- **JPEG, 7 to 9:** a JPEG turned by its EXIF orientation, and a JPEG the worker could not decode whole. The image thumbnailer sets Qt's allocation limit for the whole worker process to the larger of 64 MiB and a third of the available memory (`imagecreator.cpp`), and that limit then holds for the JPEG thumbnailer in the same worker.

A machine on +stereo3d5 or +stereo3d6 makes each cached picture thumbnail of these two thumbnailers once more, at the next visit of its folder.
Not raised, because 1.26.3 cannot change what they make: SVG (2; the layer never reads a drawing's pixels or shape), 3MF (1; it does not call the layer) and films (ffmpegthumbs, 3; the video band, never the halves).

## The folder preview

`patches/kio-extras-folder-preview-current-thumbnails-1316.patch`. The folder thumbnailer is on for a new account: `KIO::PreviewJob::defaultPlugins()` is every thumbnailer but the text one (KIO 6.32, `previewjob.cpp`), Dolphin reads `PreviewSettings/Plugins` with that default, and neither the edition's look package nor any `/etc/xdg` file of the rig sets it. A folder's preview is drawn from its files' thumbnails each time (`directorythumbnail.json`, `CacheThumbnail` false) by `createSubThumbnail()`, which took a cached file thumbnail with no version check and crops a pair to its left view (our `stereo-thumbnails.patch`).

The patch applies KIO's file-view rule there and one case more: a thumbnail with no `Software` text is not current when the thumbnailer has a version, because `createSubThumbnail()` itself wrote its files' thumbnails without one; it now writes `Software` as KIO does. The file's time and size are still not compared in a folder's preview, as upstream never did.

**Outside this folder, not changed:** KIO's own file view takes a thumbnail with no `Software` text as current whatever its version (`isCacheValid()` checks the version only for "KDE Thumbnail Generator"), so a file thumbnail an older kio-extras wrote for a folder's preview, before this patch, is still shown by the file view until the file changes. That check is in kf6-kio.

## Where the layer's recipe lives, and its tests

Each generation of the layer is built from the folder of the row that made it, through the shared scripts of `../depth-source/`: 1.26.0 from `../wide-flat-1311/`, 1.26.3 from this folder. No layer recipe runs the tests in the package build (`nocheck`, as `../wide-flat-1311/README.md` says); the whole suite runs on the same commit outside the package build, in a container with the edition's KImageFormats, and so do the layer's mutations (`autotests/mutants.py`), each of which the suite must fail. The build record names the recipe commit that ran: commit this folder before the round.

## Files

- `round.sh WORK STEREO_LAYER_CLONE REV PUBLISHED_TREE GIVEN_STAGE [STEP...]`: row 1311's `round.sh` with a third and a fourth step; the layer and kio-extras succeed row 1311's stage (`GIVEN_STAGE`), dolphin and kphotoalbum the published tree; the link gate compares each with the generation it succeeds.
  The layer and kio-extras are gated against an edition snapshot without the published tree's stereo-layer and kio-extras, since their predecessors are the stage's: with both, the gate refused libstereo-av1 in two versions ("conflicting supplied package: libstereo-av1; provide one authoritative edition snapshot"); kio-extras' previous folder also holds the staged layer its +stereo3d6 depends on.
- `next-source-kio-extras.sh GIVEN.dsc OUT`: from +stereo3d6+lc1 only, the two patches appended to the series.
- `next-source-dolphin.sh GIVEN.dsc OUT`: from +stereo3d10+lc1 only, the patch appended and `libstereo-layer-dev (>= 1.26.3)` in Build-Depends (the layer with `unmarkedInPairShape()` and the `setFiles()` that takes the content and the pairs); `debian/rules` already requires the layer.
- `next-source-kphotoalbum.sh GIVEN.dsc OUT`: from +stereo3d4+lc1 only, the patch appended and `libstereo-layer-dev (>= 1.26.3)` in Build-Depends (`appliedOrientation()`).
- `retired-stereo-imports/dolphin`: the menu's `setContent()` and one-argument `setFiles()`, which one call replaces, and the old form of `DolphinView::stereoChoiceFiles()` (two arguments), which the patch replaces by the form that also gives the files shown as pairs and asks the shape only for the context menu; it is added after the given source's two lines to `debian/sparky-lean-retired-stereo-imports`, since the link gate blocks a lost stereo import the source does not declare (`lean/archive.md`; the first build of continuation 4 stopped on "/usr/bin/dolphin: stereo imports lost").
- `patches/`, `changelog/kio-extras.items`, `changelog/dolphin.items`, `changelog/kphotoalbum.items`.
- `archive-sources.json`: the link gate's archives, as row 1311's.

## No other program is rebuilt

1.26.3 adds exported symbols (`Stereo::Picture::unmarkedInPairShape()`, `Stereo::Picture::appliedOrientation()`, two `Stereo::Picture::load()` overloads and one of `loadPair()` with a `problem` argument, `Stereo::FileChoiceMenu::setFilesShownAsPair()` and a `setFiles()` with the content and the pairs) and changes none. What `load()` gives does change: an unmarked picture stored turned comes back turned. Every caller of it in the published sources was read for a turn of its own; only KPhotoAlbum had one. kio-extras is rebuilt for its sources and versions, Dolphin for the new calls, KPhotoAlbum for its turn.

## Dependencies added or changed

One relation is added: libstereo-layer1 Breaks kphotoalbum (<< 6.2.0-1+stereo3d5). No dependency is added or dropped, and no package name is new. kio-extras', Dolphin's and KPhotoAlbum's existing Depends on libstereo-layer1 rise to `>= 1.26.3` by the build (`dh_makeshlibs -V` in stereo-layer); Dolphin's existing Build-Depends on libstereo-layer-dev rises from `>= 1.18.1` to `>= 1.26.3`, KPhotoAlbum's from `>= 1.19.2`.
