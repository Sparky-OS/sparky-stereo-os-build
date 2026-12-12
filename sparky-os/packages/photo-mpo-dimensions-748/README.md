# Showfoto's "Dimensions 0x0" for an MPO (queue row 748)

digikam 4:9.1.0-1+stereo3d6+lc1 (with showfoto), from the published 4:9.1.0-1+stereo3d5+lc1.

## What a person saw

With ExifTool installed (libimage-exiftool-perl comes with the designer role), Showfoto's Item Properties said "Dimensions 0x0 (0.0Mpx)", and the same text again as the aspect ratio, for a picture that carries no Exif, IPTC, XMP or comment.
Measured: the MPO sparky-stereo-align writes (JFIF and MPF only), the stereo layer's test pair and a JPEG Pillow wrote; the edition's KImageFormats MPO writer, which Qt and KDE programs save MPO through, writes no Exif or comment either (read in its source).
An MPO from a camera (Exif in its first picture) and any file with a comment showed their size.

## Why

`DMetadata::load()` reads a picture with Exiv2 first.
When Exiv2 reads it without an error but finds no metadata, it gives ExifTool a second chance (`DMetadata::loadUsingExifTool()`).
ExifTool answers with an EXV container (`-o -.exv`), which holds metadata only: 27 bytes for such a file, and Exiv2 reports it as `ImageType::exv`, 0x0, `image/x-exv`.
`MetaEngine::loadFromData()` took that size and type as the picture's.
The file sidebar prints any `QSize` that `isValid()`, and `QSize(0, 0)` is valid, so it printed 0x0; the database sidebar prints "Unknown" for a zero size, and digiKam's database scanner takes the size from the decoded picture, so digiKam's album views were not affected.

## The change

`patches/digikam-keep-picture-size-after-exiftool.patch`, ours (upstream's default branch has the same code; no merge request or report was found):
- loading an EXV container keeps the size and type read from the picture, as the sidecar merge (`MetaEngine::loadFromSidecarAndMerge()`) always did;
- `MetaEngine::load()` starts from no size and no type, so a size read from an earlier file never stays with one Exiv2 cannot read (ExifTool's answer then leaves the size unknown, and the sidebar says "Unknown").

It goes into the series before the translation catalogue, which stays last (`../../translations/README.md`).

## Files

- `next-source.sh GIVEN.dsc OUT`: the next +lc1 source (`repo/lc-successor.py --in-place --reapply-patches --overlay`: the new patch is not last in the series).
- `build.sh WORK REPO [IMAGE]`: the source where dpkg-source and quilt are (the migration image has no quilt), then `release/build-from-lc-dsc.sh` with the link and start gate against the published +stereo3d5+lc1 packages; `WORK` needs about 35 GB.
- `archive-sources.json`: the gate's archives (Debian testing, deb-multimedia, the edition's tree), as gimp's and krita's.
- `changelog/digikam.items`, `patches/`.

## Dependencies added or changed

None.
