# ffmpeg-dmo 10:9.1-dmo1+stereo3d19

The published +stereo3d18 source with two changes: it is built against shine 4 (`libshine4`), and Fraunhofer's AAC and
xHE-AAC encoders (`libfdk-aac`, `libfdk-xhe-aac`) are part of the normal build, as in deb-multimedia's own `ffmpeg-dmo`.
The patch series, the side data values and the libraries' exports are +stereo3d18's: see `../stereo3d18/README.md`.

- `sources.sha256`: the two sources `packages/ffmpeg-dmo/make-source-stereo3d19.py` reads. The published one is the base;
  deb-multimedia's 10:9.1-dmo5 is read to check that its rules and control name the two libraries the same way.
- `fraunhofer-licences.copyright`: the two libraries' licences, complete, as `debian/copyright` paragraphs. The texts are
  the files `NOTICE` and `xhe-aac/NOTICE` of deb-multimedia's source `fdk-aac-dmo` 3.0.0.

No patch is needed for shine 4: it keeps the 3.x names, and the encoder returns every frame it buffered. FFmpeg's master
moves to shine's new names (1a54c7b714e1, Romain Beauxis); FFmpeg 9.1 builds on the old ones.

    make-source-stereo3d19.py PUBLISHED18_DSC DMO5_DSC WORK/source
    build-stereo3d19.sh amd64 sparky-lc-migration:20261020 WORK PUBLISHED_REPOSITORY
    build-stereo3d19.sh i386 sparky-lc-migration:20261020-i386 WORK PUBLISHED_REPOSITORY
