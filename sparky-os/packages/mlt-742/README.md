# MLT 7.42.0-1+stereo3d1+lc1 (queue row 1121)

Debian testing replaced `libsox-ng3` with `libsox-ng5` (sox-ng 14.9.0.1+ds1-1) and rebuilt its `mlt 7.42.0-1` as `7.42.0-1+b1`.
The published `7.40.0-1+stereo3d13+lc1` then could not be installed fresh, and through `libmlt7` neither could Kdenlive and Krita.
This recipe follows Debian testing's source the same day, with every edition change kept.

| Part | What it is |
|---|---|
| `source.sha256` | Debian's `mlt_7.42.0-1` source, taken through apt's signed testing index |
| `predecessor.sha256` | the published `mlt_7.40.0-1+stereo3d13+lc1.dsc` (round r1204b), whose edition changelog entries are carried |
| `edition-debian.patch` | the edition's packaging over Debian's: build dependencies on the media GPU route and the stereo layer, `libmlt7`'s Depends, the Perl and Ruby bindings of `+stereo3d6` (`-DSWIG_PERL=ON`, `-DSWIG_RUBY=ON`, `libmlt-perl`, `libmlt-ruby`) |
| `patches/` | the published series rebased onto 7.42.0 with git's three-way merge |

## Each patch's fate

- `0001` (build the consumer against FFmpeg 8 and later): taken upstream. MLT 7.42.0 carries the same change at all four places (`pick_sample_fmt` twice, `add_video_stream`, `open_video`) as commit 06c4785f by Dan Dennedy, "Fix #1280 support for FFmpeg 9 (#1281)". No later patch used its two helper functions.
- `0014` (the frame packing SEI of an HEVC stream): kept; only its context moved, past upstream's new "finished processing" log line.
- `0002` to `0013` and `0015` to `0025`: kept, the same text on the new base (`git range-diff` shows each as equal).
- `0022` to `0025` (upstream's pull request 1366) were merged upstream after v7.42.0, so they stay carried.

## Build

```sh
bash make-source.sh DEBIAN_SOURCE_DIR /path/to/published/mlt_7.40.0-1+stereo3d13+lc1.dsc OUT BUILD_IMAGE
SPARKY_LC_ARCHIVE_DIR=... SPARKY_LC_PREVIOUS_DIR=PUBLISHED_MLT_DEBS bash ../../release/build-from-lc-dsc.sh OUT/mlt_7.42.0-1+stereo3d1+lc1.dsc amd64 BASE_IMAGE PUBLISHED_TREE BUILD_OUT
```

## Credits

MLT is by Dan Dennedy, Brian Matherly and the MLT contributors; the carried commits of pull request 1366 are by Erich Seifert, tydude001 and Brian Matherly. The Debian packaging is by Patrick Matthäi. Daniel Ramos designed the edition's stereo changes.
