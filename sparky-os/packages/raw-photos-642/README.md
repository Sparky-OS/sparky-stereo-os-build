# raw-photos-642: the edition's LibRaw consumers on libraw27 (queue row 642)

The two sources of the edition that link LibRaw, rebuilt on the edition's libraw27 ([../libraw](../libraw/)), so a Nikon High Efficiency raw photo opens in Gwenview and every Qt program:

- kf6-kimageformats 6.32.0-1+stereo3d2+lc1, from the published 6.32.0-1+stereo3d1+lc1: `kimg_raw.so`, the raw reader of every Qt program;
- libkdcraw 26.04.0-1+stereo3d2+lc1, from the staged 26.04.0-1+stereo3d1+lc1 (Canon CR3 in the raw list, continuation 12): Gwenview's raw loading and Dolphin's raw thumbnails (`rawthumbnail`).

There is no code change: `next-source.sh` raises each source's one `libraw-dev` build dependency to `libraw-dev (>= 0.23.0~)` (repo/lc-successor.py `--in-place --depends`), so a later rebuild cannot link Debian's libraw25 without saying so, and adds the changelog entry from `changelog/SOURCE.items`.
Both move together: Gwenview links libkdcraw and loads Qt's raw reader in one process, and LibRaw's unversioned symbols must come from one generation there (the libraw README says what was measured).

## Run

`round.sh WORK PUBLISHED_TREE ARCHIVE_DIR [libraw] [kf6-kimageformats] [libkdcraw]` with `LIBRAW_DEBS` (the `lc` folder of libraw's build) and `LIBKDCRAW_PREVIOUS` (the folder holding libkdcraw 26.04.0-1+stereo3d1+lc1's source closure).
Each build runs through `../depth-source/build.sh` with the link and start gate; the round's flat repository carries the edition's Origin so the build container takes libraw-dev from it.
A step names every source built before it in the round (`ROUND_SOURCES`), or the gate refuses two versions of one package (`conflicting supplied package: kimageformat6-plugins`).

## What changes for a person

Before: Gwenview says "Loading image failed." for a Nikon Z f High Efficiency NEF; after: the photo shows.
Every other raw, picture and stereo pair shows the same pixels, and thumbnails are unchanged (the High Efficiency file already had its embedded preview as a thumbnail).
LibRaw's master also shows a Canon EOS R10 or R50 photo 48 by 20 pixels larger (6048x4020 where 0.22.3 cut 6000x4000): upstream changed that camera's margins in snapshot 202611.

## Retirement

With the libraw source: when Debian ships LibRaw 0.23.0 or later and rebuilds its consumers, these two leave the round (libkdcraw stays ours while it carries the CR3 commit Debian lacks).
