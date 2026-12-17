
## Weather cohort build

Run `build-weather.sh WORK INPUT PREVIOUS ARCHIVE PUBLISHED` from a clean recipe commit.
Set `IMAGE` to the amd64 builder with the frozen build dependencies installed.
`WORK` is a new directory.
`INPUT` holds the pinned source descriptor and its files, the stereo-layer clone, or the generated `icons/` tree, according to the source being built.
For stereo-layer, `LAYER_REVISION` names the full source commit that is exported.
`PREVIOUS` holds the published predecessor binaries and `PUBLISHED` is the read-only edition tree.
`ARCHIVE` contains the signed snapshot configuration and package bytes for the link gate.
Set `PUBLISHED_SIBLINGS` to a list of baseline package files as seen below /round.
Set `SIBLINGS_DIR` to the local sibling packages grouped in directories named after their sources.
For the weather applet build, the isolated currency test needs iproute2 in the builder or its Debian archives in `IP_FIXTURE_DIR`.
The build records the committed recipe and leaves the descriptor, source files, binary packages, changes, buildinfo and build record in `WORK`.

## Native loop source

The 0.1.2 motion changes start from the 0.1.1 authored `icons/` export.
`tools/weak-native-loops.tsv` identifies the installed theme, icon and size of each revised loop.
Compile `tools/strengthen-weather-loop.cpp` against Qt 6 Gui, stereo-layer and libjxl.
Run `python3 tools/strengthen-weather-loops.py PREDECESSOR TARGET tools/weak-native-loops.tsv ENCODER PROOF`
with a copy of the predecessor export at TARGET. The driver replaces only the listed loop files.
The JPEG XL encoder keeps 16-bit RGBA, the ICC profile, frame delays and JXLStereo metadata.
The vector path keeps single-timeline SVGStereo and the original projected shapes.

## The Sun's states

The 0.1.3 states start from the 0.1.2 authored `icons/` export.
`tools/sun-states.py` makes `weather-clear-active` and `weather-clear-flaring` beside `weather-clear` in every size of `sparky-weather-real`, from the published pairs.
Quiet is the published sun. Active is the pilot approved on 2026-12-17 with its numbers. Flaring is active with a flash on the disc, stronger at 48 px and below so it reads at 16 to 24 px.
Each eye is changed from its own pixels: the corona about the disc's outline as that eye sees it, the flash on the disc's face. A state changes light and colour only, and the depth of every part stays the published pair's.
Compile `tools/weather-loop-frames.cpp` with `tools/CMakeLists.txt` against Qt 6 Gui, stereo-layer and libjxl, and run it with `QT_QPA_PLATFORM=offscreen`.
On a copy of the predecessor export, run `python3 tools/sun-states.py stills THEME`, then `python3 tools/sun-states.py loops THEME weather-loop-frames WORK`.
The loops take the approved loop's own frames, durations, colour profile and stereo packet; each frame gets its still's change.
`python3 tools/sun-states.py measure THEME` prints the disparity of the face, the outline and each change, state by state and size by size.
`python3 tools/sun-states.py sheet THEME OUT.pns` makes the review sheet.
