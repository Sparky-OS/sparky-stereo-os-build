# Kamoso stereo viewfinder

The recipe preserves the session default camera patch and adds a viewfinder that reads the Camera page's packing choice.
The edition's stereo layer separates the views, and Qt Multimedia places their native sample grids in a declared child surface.
Enable 3D uses the shared action; the settings drawer links to Camera Settings and Display Settings.
The original GStreamer viewfinder remains the 3D-off path.

The recipe requires the exact stereo-layer siblings in `layer-1.24.0.sha256` through `LAYER` (the published layer since +stereo3d3; +stereo3d2 was built with 1.23.2).
Install those siblings before installing build dependencies, and keep the same packages available to the link gate.
`build.sh` verifies their checksums and installed version and passes their paths to the gate.
The existing Lean Code preparation and release checks remain in place.
The binary dependencies explicitly require stereo-layer and stereo-policy 1.23.2 or later.

With `BUILD_TESTING=ON`, CTest checks native eye sizes and pixels through GStreamer's appsink and Qt's video sink, caps declarations, both eye orders, and temporal gaps and discontinuities.

Fresh stereo photos use the edition KImageFormats MPO and JPS writers, which call the layer's descriptor writers. MPO is the study's first/default choice; JPS is selectable. The original JPEG path remains with 3D off. The destination is committed only after the writer succeeds.

Pass the checked declaration-library siblings through DECLARE as well as LAYER. +stereo3d2 entered its round with layer 1.23.2 and stereo-declare 1.12.2, +stereo3d3 is built against the published layer 1.24.0; layer source closure remains row 742b's matter.

The source-ordinal sequence pairing remains local pending row 839, which will provide shared pairing and AVStereo3D mapping in the layer. This recipe does not build row 839.


Stereo recording feeds normalized native-size pairs to x264 with multiview caps and muxes Matroska or MP4 with the owning elements. The source is timestamped on the recording pipeline's clock, shared with automatic audio capture; no frame scaling or finished-file fixup occurs. MP4 requires the qtmux writes-st3d capability and the packaged plugin successor. The 3D-off camerabin recording path remains unchanged. VA-API and NVENC H.264/HEVC are named and refused before starting until their GStreamer elements pass the SEI gate.

The recording is finalized on EOS before moving to the destination. An existing destination is refused. A failed destination transfer retains the completed temporary recording and says its location. Incomplete encoding is not published as a finished recording. Native tests exercise both containers, four hardware refusals and destination preservation.

The effects sample keeps camerabin's asynchronous file lifetime: its temporary placeholder is removed before the fresh flat sample is written. Gallery pipelines create their GL sink on the render thread and remove bus watches before replacing or destroying their owner. Config's sample binding depends on Kamoso's value, not on itself. The Qt GStreamer plugin minimum also carries upstream's recreated-material caps fix; frei0r-plugins supplies the four original gallery effects that otherwise disappear. The original 2D gallery and filter route remain available.

For repeated MP4 starts/stops, acknowledge the existing recording action before expecting a file.
Fixed screen coordinates can stop reaching the toolbar after notifications or layout changes.
Keep the request, finalization, temporary path, destination and filesystem move events together.
The diagnostic messages do not claim to repair the two earlier uninstrumented missing-recording observations.
A reproduction uses two pinned CPUs and work in Kamoso's own main thread; no additional host load is needed.

The 31 existing effects now run as two independent ordinary GStreamer pipelines, one per native eye, with separate filter history and identical input timestamps.
The application polls complete pairs without blocking its GUI thread or queuing unbounded work.
Effects feed the declared viewfinder, photos and recordings.
A missing or failed filter is named in the picker and viewfinder; the camera is explicitly shown without that effect.
The picker retains failed stereo previews as named choices instead of silently removing them.
No packing or output-format list is added.
Native tests enumerate the QML list itself, probe each eye's unmodified input samples and dimensions, check history over three frames, and compare a spatial effect with independent per-eye controls.
Camera sequence pairing still belongs to the future shared engine route, row 839.

The processed pair is also published as a PipeWire Video/Source camera through pipewiresink, with media.role Camera, side-by-side mode, two views and no half-aspect or right-first flag.
It keeps the native RGBA sample grid and clock timestamps.
Enable 3D off, a flat source, source replacement and program exit remove the node.
Kamoso excludes its output nodes from its camera inputs so publication cannot feed back into capture, including across instances.
A publication failure is shown without stopping the viewfinder or recording.
No separate depth or output-format option is introduced.

The published GStreamer PipeWire adapter loses the layout in both directions.
The pipewire-stereo-61 recipe owns that repair; its new gstreamer1.0-pipewire package is a dependency, alongside the already pinned layer/declaration and GStreamer good successors.
Independent native PipeWire parsing and ten exact frames establish the output camera, separately from compositor rendering.

The clean replay exposed frei0r's shared C++ parameter metadata being rewritten by simultaneous eye-instance construction (Cartoon aborted with a double free).
The frei0r-stereo-61 recipe owns the immutable-metadata fix; the camera requires that successor too.
The same 31 effects remain available and the per-eye pipelines and algorithms are unchanged.
A deterministic overlapping-construction control fails before the header fix and passes after it.

Recording retains quality-based encoding: the original camerabin profile is Ogg/Theora (quality 48) and Vorbis (quality 0.3), despite its .mkv filename.
Stereo uses H.264 for frame-packing SEI and Matroska/MP4 for their stereo marks; Ogg/Theora cannot supply that mandated combination.
H.264 uses constant-quality mode with x264enc's own default quantizer and medium preset, without the quality-changing zerolatency tune.
These codec quality scales are different; Theora 48 is not claimed numerically equivalent to x264's quantizer 21.
The RGB source retains 4:4:4 chroma through encoding.
Matroska keeps the ordinary Vorbis quality default.
MP4's muxer cannot carry Vorbis, so that choice uses AAC at the encoder's default; there is no invented cross-codec quality mapping.
No audio resampler or rate/channel restriction is added.
A multiqueue joins the branches without disabling x264 lookahead to avoid an audio/video queue stall.

If encoding falls behind, the source queue drops a complete stereo pair and reports it once per recording, retaining the original timestamps of later pairs.
It does not discard the recording.
A blocked-source-pad test forces repeated drops without artificial CPU load and proves finalization and the notice reset for the next recording.
This does not explain the earlier missing MP4 reports.

Constant-quality x264 still applies a 2,048 kbit/s VBV ceiling by default.
Set vbv-buf-capacity=0 to disable that ceiling, matching the ordinary Theora quality route's absence of a bitrate ceiling.
Verify rc=crf, lookahead and the absence of vbv_maxrate in the encoder options written inside the actual film.

Enable 3D does not make a mono camera stereo.
After a frame identifies the source as mono, photos and films keep camerabin's ordinary writers, filename choice, effects and mirroring.
The preview retains its mono frame for readiness and never publishes it as a pair.
Source-filter transitions discard the frame that still carries the preceding filter; recording stop follows the recorder actually started, independently of the Enable 3D setting.

The compositor fixture under tests/compositor-fixture enumerates the installed policy list, checks native samples and child-only declarations, and compares both rendered eyes with one output resize.
A nested 2D compositor supplies an actual output witness; an ordinary ScreenShot2 pair alone cannot do that.
The ordinary-control fixture fixes Qt's hash seed equally on both builds and uses zero differing pixels.
Fifty hide/show rounds invoke the shared action and wait for the real child lifecycle; they load the repaired Qt GStreamer dependency.

## Building the five-package set

Prepare authenticated source downloads and build dependencies before the isolated build.
The four upstream-source recipes accept SOURCE_INPUT, a folder containing their original descriptor and every archive it names, so the build can consume those retained inputs without downloading again.
The Camera page is a native source recipe.
The outer driver supplies build-provenance.sh's facts from a clean commit and the signed runtime archive configuration; all ordinary Lean Code, link and start checks remain in the recipes.

SPARKY_LC_SIBLINGS_FILE may supply the accepted round and earlier successors in this set.
Kamoso and Camera retain that universe while adding their checksum-pinned layer and declaration inputs.
A duplicate filename must have identical bytes.
Build every frei0r plugin, PipeWire's full source and the good-plugin source before Kamoso, whose build dependencies require those repaired binaries.
Retain each source closure, binary build metadata, clean recipe record and install/path comparisons before considering the set packaged.

## Effect previews of removed rows (patch 0003)

In 2D a failed effect preview removes its row from the delegate's own `onFailed` handler, as upstream Kamoso does.
The removed row's delegate lives on until its deferred deletion, with `index` -1 and `model.filters` undefined; when the drawer opened again before that deletion, its description became `... ! undefined name=last` and `gst_parse_launch()` logged `error: no element "undefined"` (16 of 20 runs of the rig's `switch` session).
A delegate without its row now builds no pipeline and removes nothing.
`configgrid-test` loads the real `src/qml/Config.qml` with stand-ins for the types Kamoso registers in C++; it fails on the old file with that description and passes on the new one.
Its QML modules are Build-Depends with `<!nocheck>`, and the recipe removes the leading `-` from Debian's `override_dh_auto_test`, so a failing test stops the package build.

## Effect previews that a format stopped (patch 0004)

The grid joined each preview's filter to `glupload ! qml6glsink` with nothing that converts after the filter.
The effectv elements give only RGBx, xRGB, BGRx and xBGR, and qml6glsink takes RGBA, BGRA, RGB, YV12 and NV12 as GL memory, so twelve previews stopped: in 2D their rows left the grid, in 3D their tiles stayed black.
`linkEffectPreview()` in `src/video/effectpreview.h` puts one `videoconvert` between the filter and the upload, as one already stands before the filter.
Measured against `glcolorconvert` after `glupload`, which also passes all 31: preparing the whole grid once took 3.39 s of processor time against 4.01 s on llvmpipe and 4.59 s against 4.74 s on an RTX 3060 (median of five).
`effectpreview-test` joins every filter of Config.qml's model through that function to qml6glsink's own template in system memory; without the conversion the twelve fail.
The camera's own pipeline was not affected: camerabin's viewfinder bin converts by itself.

## A failed effect preview keeps its row and says so (patch 0005)

Upstream removed a row whose preview failed (in 2D) and our 3D route left its tile black without a word; a person lost the effect with nothing said.
Now the row stays in 2D and 3D alike, the tile shows "No preview for this effect" with the effect's name, the reason goes to Kamoso's log once per effect, and the effect can still be chosen.
When the chosen effect cannot start in the flat camera, the camera runs without it and the viewfinder says so; before, camerabin got a half-built description with only a debug line.
This is the edition's reading of Daniel's rules ("nothing we do should silently fail"; "do not remove functionality!"), not upstream's.
The two sentences come with translations in the nine languages Kamoso ships besides English; the translations are ours.
`configgrid-test` adds a row whose element does not exist and checks, in 2D and 3D, that the row stays, says so, can be chosen and is logged once; its stand-in PipelineItem asks GStreamer's own parser, as the real item does.


A refused video start (no camera frame yet, or a stereo encoder that cannot write the mark) is said once, and the action goes back to "Record a Video" (patch 0009, +stereo3d3).
Before, patch 0002 set the action back from inside its own checked change; Qt Quick Controls hands each button of the action the value it was sent, so every toolbar button set it again and the action toggled until QML's stack overflowed (46,817 "Recording action" lines, no photo and no video).
The rig's `kamosorefuse` row proves it every time (a side-by-side packing and VA-API chosen as the encoder: refused at each press); the rig's `kamosorepeat` count found it in 4 of 24 runs on the published set, at starts where Kamoso's window froze for 30 s, which PipeWire +stereo3d12 removes (pipewire-stereo-61, patch 0010: no loop and no freeze in 24 runs with both).
build-amd64.sh builds the package in a Debian testing container with the edition's published tree, the layer and declaration siblings and the link gate.

## Each effect's name shows in 2D too (patch 0010, 26.12.0-1+stereo3d1)

The name label under a gallery tile was shown only while a stereo preview was active, or when the tile's preview had failed (patch 0005); in 2D a working tile had no name.
The label's `visible` condition is removed, so the one label is shown always, with the same text, look and place in 2D and 3D; no second label exists.
The delegate also gets the same name as its accessible name, with the role of a button and a press action that chooses the effect as a click does (it had no accessible interface before).
`configgrid-test` adds `nameShowsIn2DAnd3D`: for the 31 tiles, in 2D and 3D, a visible label holds the translated name and the tile's accessible name equals it; it passes with 0010 (both rows, in the package's build). Its failure without 0010 was not run as a test; the same check made live on the published 26.04.0-1+stereo3d3 by the rig's probe gave 0 of 31 names visible in 2D and no accessible name.

## The move to Debian's 26.12.0-1 (row 873)

Debian's packaging of 26.12.0-1 differs from 26.04.0-1 in its changelog only; upstream's code between the two tags differs in translations, the version number and one CMake line (`ecm_find_qmlmodule(org.freedesktop.gstreamer.Qt6GLVideoItem)`, which the package's `gstreamer1.0-qt6` build dependency already satisfies).
Patches 0001 to 0009 apply to 26.12.0 without a failure; only 0002's last hunk in CMakeLists.txt moved by one line (the new `ecm_find_qmlmodule` line) and its line number is refreshed, so all ten apply with no offset and no fuzz.
`source.sha256` names Debian's 26.12.0-1 files; `apt-get source` takes them from testing, which carries 26.12.0-1 since 2026-12-17.
