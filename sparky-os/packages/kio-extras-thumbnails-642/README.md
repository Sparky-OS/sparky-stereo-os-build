# Thumbnails for a FLAC's picture of any type and for Radiance HDR (queue row 642)

kio-extras 4:26.08.3-1+stereo3d2+lc1, from the published +stereo3d1+lc1 (the newest generation on 2026-12-07: published in the round of 2026-12-04, in no stage).

On a fresh image Dolphin showed no thumbnail for two kinds that the image reads:
- a FLAC whose embedded picture has the type Other (0), which many taggers write, while the same picture as a front cover (3), an MP3's and an M4A's cover gave one;
- a Radiance HDR picture (`.hdr`, `image/x-hdr`), which Gwenview shows through KImageFormats' `kimg_hdr`.

## Design followed (Daniel's words, as recorded)

- Fix the engine, not per program (2026-10-24): the thumbnailers every file manager and picker use through KIO, never Dolphin alone.
- Search upstream first (2026-11-01): the FLAC fix is upstream's, carried as its own commits with their authors' names.
- Out of the box (2026-10-23): every picture type the image can show has a thumbnail where a reader exists.
- Nothing removed (2026-10-08): the five published patches stay, in their order; the package is compared file by file with the published one.

## Files

- `patches/kio-extras-audiocreator-any-flac-picture.patch`: Méven Car's bc8424f6 (KDE bug 460018), unchanged: the front cover first, else the first picture that loads, from the picture blocks and then from the Vorbis comment.
- `patches/kio-extras-audiocreator-invalid-flac.patch`: Albert Astals Cid's 59b0a050, unchanged. It is needed with bc8424f6: for a FLAC file TagLib 2.3.2 calls invalid, `hasXiphComment()` answers true and `xiphComment()` answers null, and bc8424f6's lookup would dereference it (measured with a small TagLib program on a file whose last metadata block runs past its end).
- `patches/kio-extras-radiance-hdr-thumbnail.patch`: our line, `image/x-hdr` in the image thumbnailer's types. Nothing upstream lists the type (master's `imagethumbnail.json`, the merge requests and KDE's tracker, searched 2026-12-07).
- `changelog/kio-extras.items`: the changelog item.
- `next-source.sh PUBLISHED.dsc OUT`: the next +lc1 source (`repo/lc-successor.py --in-place --overlay`): the published history stays a byte identical suffix of the new changelog.
- `round.sh WORK PUBLISHED_TREE ARCHIVE_DIR`: the build through `../depth-source/build.sh` (Lean Code, the link and start gate, `lean.release check-debs`).

## Not carried

- 2026-11-19, Jorrit Feldkemper, c5adfe96 (`image/x-dds` to `image/vnd.ms-dds` in the image thumbnailer): the image's MIME database names a DDS file `image/x-dds`, and DDS thumbnails work on it today.

## Thumbnailer versions

None changes: no thumbnail of these kinds was made before (KIO keeps no record of a failed one), so there is nothing stale to remake.

## Dependencies added or changed

None. Build-Depends and Depends are those of +stereo3d1.
