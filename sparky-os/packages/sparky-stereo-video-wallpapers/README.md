# sparky-stereo-video-wallpapers: Jeromy Streets's 3D loop clips

The recipe of `sparky-stereo-video-wallpapers`: the two looping side-by-side 3D clips (particles, waves) and the scripts that make them, by Jeromy Streets, made with Claude (Anthropic), public domain (CC0 1.0), release [v1.0](https://github.com/halverneus/stereo-wallpapers/releases/tag/v1.0) of [halverneus/stereo-wallpapers](https://github.com/halverneus/stereo-wallpapers) (commit `ac2812feb8701b8ee9a438d48f02c31ca08a656e`), packaged unchanged (queue row 635).
They are the first video wallpapers of the edition, for the video wallpaper and lock screen plugin `org.kde.video` (`qml-module-org-kde-video-wallpaper`, recipe `../video-wallpaper`).
The package Depends on that plugin: it is the one program on the edition that shows these clips (Plasma's Image wallpaper and Stereo Variety take pictures only), so installing the clips brings it.

- `make-source.sh CLONE WORK [ASSETS]` makes the source from a clone of the repository and the release's files, and refuses any other commit, tree or file: the commit, its tree, the SHA-256 of `git archive` and of each release file are pinned in the script. The clips are fetched by name when the source is made and are never committed to a repository; a folder that already holds the release's files (`ASSETS`) is checked against the same pins.
- What the package installs:
  - `particles-sbs.mkv` and `waves-sbs.mkv` in `/usr/share/wallpapers/stereo-wallpapers/`, the folder where KDE keeps the system's wallpapers (one of the places Debian and KDE put wallpapers, which Stereo Variety reads too); byte for byte as released;
  - `README.md` in `/usr/share/doc/sparky-stereo-video-wallpapers/`, and `build.sh`, `make-particles.py`, `make-waves.py` in its `examples/`: the formulas, to copy and render again or change.
- Not shipped: the release's red-cyan previews (`*-anaglyph.mp4`); a red-cyan screen gets its picture from Stereo KWin's output.
- The build checks the two clips against the release's own `SHA256SUMS`, carried in the source (`debian/rules`).
- Build: `release/build-dh-lean.sh WORK source 1.0-1+lc1 REPO`, with `SPARKY_LC_ARCHIVE_DIR` a folder holding `archive-sources.json` as `sources.json` and the three keyrings it names (Debian's, deb-multimedia's from the edition's `deb-multimedia-keyring` package, the edition's repository key). deb-multimedia is there because the plugin the package Depends on reaches Qt Multimedia and the edition's FFmpeg, built on deb-multimedia's; without it the link gate stops at `libavcodec63 ... Depends libaom3 (>= 1:3.15.3)`.
