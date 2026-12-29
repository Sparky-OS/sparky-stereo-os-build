## A depth group says which output it is about (6.7.4-3+stereo3d3)

`kde_stereo_depth_v1` version 9 has one more event, `selected_output`: it opens every group with the client's own `wl_output` objects for the output the group describes, one event for each object the client has bound, as `wl_surface.enter` does.
A window can lie across several outputs. The group names the kind, the width and the limits of one of them, and a program that also needs a fact the group does not carry, such as the physical size, had to guess which: a change of the limits while the window lies across two, two outputs of one width and three outputs each broke a guess.
`StereoDepthStates::update()` knows the output (`window->output()`), and `StereoDepthSurfaceV1::nameOutput()` sends it. A client that binds the output after its group gets the group again, whole. A group without `selected_output` is about no output the client has bound.
Objects of version 8 and older hear what they heard: the resource's version guards the event and the comparison that decides whether a group is sent.
`testSelectedOutput`, `testSelectedOutputBoundLater` and the rows of `testResourceVersion` in testStereoDepthExchange hold this.
KWin's top CMakeLists.txt takes the installed plasma-wayland-protocols only when its kde-stereo-content-v1.xml has `selected_output`; until then the build uses the copy in the source.

This version also carries the kind of display, which no published build had:

A screen is the kind it is, not the format it is driven in.
`StereoDepth::displayKind()` is the one place that decides, for `kde_stereo_depth_v1` (`display_kind`, version 8, with libstereo-policy's numbers; the depth and element limits), the X11 property and the wallpaper cut:

1. A mode that shows the eyes in colours: anaglyph, on any output.
2. An output that is worn, in every mode, an HDMI 3D mode and 2D included: headset. Two facts say so: `BackendOutput::stereoGlasses()` (the table of glasses by EDID in outputconfigurationstore.cpp, or the person's switch in Display Settings, saved per output) and `isSplitEyeDisplay()` (a network panel's own declaration, the phone worn as a headset).
3. Every other output: framed, in every 3D format: HDMI and DisplayPort 3D modes, half and full side by side, top and bottom, rows, columns, checkerboard and frame sequential packed by KWin, a stereo pair of two outputs, a network screen that declares no split eyes (a thrown television).

What moves against 6.7.4-3+stereo3d1, in pixels of a view 1920 wide (sunk/popped): a 24 inch monitor in a hand-chosen format 21.96/8.78 to 10/4, a 46 inch television in one 11.45/4.58 to 11.80/4.72, glasses on a real HDMI 3D mode or in 2D 13.25/5.30 to 5.16/2.06, their values in the formats KWin packs. Screens in their own HDMI 3D modes, screens in colours, glasses and split-eye panels in KWin's formats, and outputs without a size keep their numbers.
When the switch changes, the programs that follow the depth are told the kind and the limits again and the scene is painted again.
An output replicated into a headset keeps the kind of the output that is replicated, as before.
The distance between the eye cameras per kind is libstereo-policy's (`stereo_policy_scene_eye_distance`, 1.27), never KWin's or a program's.

Use `prepare-source-6.7.4-3+stereo3d3.sh PUBLISHED_DIR OUT` with SOURCE_DATE_EPOCH from the recipe commit, then `build-6.7.4-3+stereo3d3.sh WORK OUT ROUND ARCHIVE PUBLISHED_DIR`; `test-element-limit.sh` builds and runs testStereoDepthExchange alone.

## Reconnecting a headset replica (+stereo3d82)

A returning headset can have a restored desktop larger than its stream. Check the transmission bound when admitting a split-eye panel. Automatic mode selects the replica size after the initial mirror scale and offset were calculated. Render that desktop at the source scale with zero offset so that only the stream fit scales the picture. Other virtual panels still have to match the requested mode.
Exercise the reconnect case in `../headset-stream-1034/panel-rig` with a source larger than one eye.
Use `prepare-source-82.sh PUBLISHED_81_DIR OUT` with SOURCE_DATE_EPOCH from the recipe commit, then `build-82.sh WORK OUT ROUND ARCHIVE PUBLISHED_81_DIR` with the +81 binaries in that same directory.

## Zoom and the Magnifier in stereo (+stereo3d81)

Zoom has a magnifier mode ("Lupa", "Bring up") whose area comes toward the viewer; plain zoom keeps constant parallax.
Until +80 Zoom enlarged an offscreen picture of the scene in which every window was already moved by its eye's share of its level, so a level was multiplied by the zoom (4 px became 8 at 2x and 16 at 4x); the Magnifier drew its glass and frame at the same place in both eyes (at the screen) while the windows in it showed twice or four times their parallax.
`overlay-stereo3d81/patches` r824-0001 adds `testZoomMagnifierStereo`, r824-0002 the change: a `RenderViewport` knows how many output pixels one of its pixels becomes (`setStereoMagnification`), and the scene draws each level's eye shift and the shear of the effects' depth that many times closer.
Zoom's offscreen pass is the eye's camera with the zoom as its magnification: every level is kept to within half the zoom in each eye (a level's shift rounds to a whole pixel of the picture the zoom enlarges; exact would need the eye drawn at the zoomed resolution, which Zoom's pattern upscaler and pixel grid cannot take, an open point).
The Magnifier paints each eye's source area again directly at the glass's resolution and places the glass at the person's popped limit, or at the part of it `[Effect-magnifier] Depth` says (0 to 100, default 100); the windows in it keep their parallax on its plane exactly.
r824-0005 and r824-0006: Zoom draws every screen's offscreen picture where the enlargement moves it, and took each from that screen's own last pass, which beside a 3D output holds one eye; a picture now keeps the eye it was drawn for, and a pass whose eye differs draws the other screen's area again where it shows part of it (a 2D output: no eye shift; a 3D output: its own levels). Where every output is 2D nothing changes.
r824-0003 and r824-0004: with no output in 3D, ScreenShot2's `CaptureWorkspace` of stereo content is a left-first pair and says `stereo` (before, a picture of two views said it was not); `testScreenshotReply` covers it.
`RenderViewport` grows by two members at its end; no package outside KWin's own binaries builds one (plasma-stereo-vr-home was read).

Run `prepare-source-81.sh STAGED_80_DIR OUT` with SOURCE_DATE_EPOCH from the recipe commit; it checks the staged +80 descriptor and keeps the complete patch series.
Run `build-81.sh WORK OUT ROUND ARCHIVE PREVIOUS` as `build-80.sh`, with PREVIOUS the staged +80 binaries (the previous family of the link and start gate).

## Captions at the screen plane (+stereo3d80)

A caption or subtitle shown over the desktop in a layer surface (Kaption's overlay, namespace `kaption-overlay`) is one picture drawn the same in both eyes.
Until +79 it was a window of the pile: inactive and not over the whole output, `StereoDepth::roleOf` made it sunk at the first layer, 2 px between the eyes at the default limits.
Over the active window it also put that window in the pile under it: measured on +79 at the default limits, caption -2, active window -4 and inactive windows -6 and -8, against 0, -2 and -4 without a caption.
The two patches in `overlay-stereo3d80/patches` add `testStereoDepthCaptions` and the role: a layer surface whose namespace is one of `[StereoDepth] CaptionScopes` (a kwinrc list, default `kaption-overlay`) is at the screen and asleep, and no window of the pile.
wlr-layer-shell's namespace is the purpose a client states for its layer surface; layer, anchors and keyboard interactivity are shared with notices of other programs (KRdp's `krdp-headset` line has Kaption's shape), so the namespace is what tells a caption apart.
The new member of `Options` is its last one, so libkwin's layout before it does not move.

Run `prepare-source-80.sh PUBLISHED_79_DIR OUT` with SOURCE_DATE_EPOCH from the recipe commit.
It checks the published +79 descriptor (round r1214a) and keeps the complete patch series.
Run `build-80.sh WORK OUT ROUND ARCHIVE` as for +79: SPARKY_BUILD_IMAGE a local amd64 image with the build dependencies, quilt and bubblewrap installed, BUILD_NAME_PREFIX the container name prefix, WORK empty and writable by uid 1000, ROUND the published tree containing +79 and ARCHIVE the signed offline mirror made with `repo/link-gate-offline-archive.py`.
Run `testStereoDepthCaptions` with the other stereo depth tests; on the +79 tree with only the test patch it fails.

## Eye swap on a phone display (+stereo3d79)

The split-eye virtual panel already exchanges the eyes in the stream when the output setting is on.
Display Settings needs the StereoSwapEyes capability to show the switch.
The two patches in `overlay-stereo3d79/patches` add the check to `splitEyePanelModeList` and grant that capability in `BackendOutput::initializeVirtualOutput`.
The scene renderer and the buffer copy keep their existing eye selection.

Run `prepare-source-79.sh PUBLISHED_78_DIR OUT` with SOURCE_DATE_EPOCH from the recipe commit.
It checks the published +78 descriptor and keeps the complete patch series including colour intensity.
Run `build-79.sh WORK OUT ROUND ARCHIVE` with SPARKY_BUILD_IMAGE set to a local amd64 image with the build dependencies, quilt and bubblewrap installed, and BUILD_NAME_PREFIX set to the container name prefix.
WORK starts empty and writable by uid 1000.
ROUND is the published tree containing +78 and ARCHIVE the signed offline mirror made with `repo/link-gate-offline-archive.py` for the six main KWin binaries.
The build runs offline, with the published tree mounted at /round and the mirror at /archive.

## How intense a screen's colours are (+stereo3d78)

`prepare-source-78.sh STAGED_77_DIR OUT` takes the staged +77 source (the stage, its .dsc checked by hash) and adds the nine patches of `overlay-stereo3d78/patches/`, made from the lane's KWin branch `order687-colour-intensity` (bundle in the lane folder) and checked to rebuild it from the +77 tree.
Display Settings gets a colour intensity for each output, what other systems call "digital vibrance".
r687-0001 to r687-0005 (the probe): a per-output `colorIntensity` (1 as the picture is, 0 grey, up to 2) applied once when the shadow buffer is drawn into the scanout buffer, the chroma of each colour scaled in Oklab (Björn Ottosson) in the blending space, lightness, hue and greys kept (an Oklab chroma under 2e-5 is left as it is), above 1 the largest scale that keeps the colour inside the screen's range (ten bisection steps); in every 3D layout's output shader before the eyes are mixed or woven, never on depth samples; the deepest shadow buffer and the primary plane only while it is not 1; `testOutputIntensity` compares it with the same arithmetic in double at 8, 10, 12 and 16 bits.
r687-0006: `kde_output_device_v2` 33 (capability, event `color_intensity`, sent rounded) and `kde_output_configuration_v2` 31 (`set_color_intensity`, 0 to 20000), the in-tree copies following plasma-wayland-protocols +stereo3d16 and the feature string `color_intensity` in the top CMakeLists.txt; the management global at 31.
r687-0007: a DRM output offers it unless the software (QPainter) renderer draws it; the two outputs of a stereo pair keep one value (a value changed on one is set on both; otherwise the left or back output's).
r687-0008: the iZ3D pair gets it on each eye before the panel formula (`ized3d.frag` decodes and encodes the blending space's own encoding); `testOutputIntensity ized3d()` checks both panels.
r687-0009: `kwinoutputconfig.json` keeps the value rounded to four decimals (the setting is a float).
A step looked up in a 3D table was measured against the shader and not taken (the report: the 16-bit ramp collapses to 257 levels on both cards, up to 52 8-bit levels and 1.8 degrees of hue off above 100 %, and no cheaper on llvmpipe at or below 100 %).
`build-78.sh` is `build-77.sh`'s route for this source (seven arguments, the staged +77 binaries as PREVIOUS_DIR).

## The notice for a profile the person fetches says it plainly (+stereo3d77)

`prepare-source-77.sh STAGED_76_DIR OUT` takes the staged +76 source (its .dsc checked by hash) and replaces `debian/stereo-replica-lang` with `overlay-stereo3d77/stereo-replica-lang`, where only LOCAL11 differs, in the ten languages; no patch, no code.
Symptom it fixes: the notice read "A colour profile measured for this screen is known, and getting it needs you: Get the profile starts it." (pt_BR "obtê-lo depende de você: Obter o perfil começa."), which reads badly.
Now: "%s declares no colours of its own, so it shows the standard sRGB colours. A colour profile measured for this screen is known, but you have to fetch it: press Get the profile to start."; each translation names the button exactly as LOCAL12 has it in that language.
`build-77.sh` is `build-76.sh`'s route for this source, with the staged +76 binaries as PREVIOUS_DIR.

## A screen's first colour profile: its own colours, then a saved profile, then sRGB (+stereo3d76)

`prepare-source-76.sh PUBLISHED_75_DIR OUT` takes the published +75 source (round r1208a, its .dsc checked by hash) and adds the three patches of `overlay-stereo3d76/patches/` with the messages LOCAL10 to LOCAL16 of `stereo-replica-lang` and their subjects in `rules`.
Symptom it fixes: every new screen started on KDE's sRGB, also a screen whose EDID declares its colours (the iMac14,1's panel: red 0.6533 0.3339, green 0.2998 0.6201, blue 0.1464 0.0498, white 0.3125 0.3291), so its built-in profile had to be chosen by hand in Display Configuration.
`r688-0001` is Xaver Hugl's upstream change (master 8de14844, merge request 10234, 2026-10-27, not in Plasma/6.7 or 6.8), adapted: only an output with no saved colour profile source, only when the EDID's own chromaticity passes KWin's `Colorimetry::isReal()` (`Edid::hasDeclaredColorimetry()`; the sRGB flag's stand-in primaries do not count), and without upstream's exception for software rendering; the new flag is `Edid`'s last member, in the padding after `m_isValid`, so `Edid` and `BackendOutput` keep their layout for code built against the +75 headers (plasma-stereo-vr-home accepts any libkwin6 from +71; abidiff showed `Edid` 64 bits larger with the flag among the colorimetry members).
`r688-0002`: a screen that declares none gets the profile a record of the hardware layer saved for it (`sparky-stereo-hardware/display-profiles/*.json` in the configuration folders, then the data folders, first match wins; the format is in `src/utils/displayprofilerecords.h`); a record whose profile needs the person's action is offered through the problems engine with its command, never run; a profile that is missing or unreadable keeps sRGB and is said there.
`r688-0003` is the test (`testMockDrmColourProfile`, on the mock DRM GPU with made EDIDs: the kinds of colour data, a saved source kept, a known output in a new setup, the records).
`build-76.sh` is `build-75.sh`'s route for this source (seven arguments, the published +75 binaries as PREVIOUS_DIR, an empty EXTRA folder and PREVIOUS_SIBLINGS_FILE).

## A phone's stream shrunk by area integration (+stereo3d75)

`prepare-source-75.sh STAGED_74_DIR OUT` takes the staged +74 source (the stage, its .dsc checked by hash, the orig tarball and its signature beside it) and adds two patches of `headset-stream/`.
Symptom it fixes: a phone's stream sent at a smaller transmission size than its desktop took one bilinear sample per sent pixel (the canvas fit of +stereo3d73, `glBlitFramebuffer` with `GL_LINEAR`), so at a third each sent pixel was the middle pixel of a 3x3 block and at two thirds a quarter of a quarter of a lone pixel; a still photograph at 640x360 counted 62.7 % of its blocks off an area-averaged reference.
KWin integrates the area for any shrink.
`r1034-0006` draws an eye that is made smaller through the area filter the scene already draws a declared window's eyes with (`base.frag` `stereoAreaSample`, `ShaderTrait::StereoAreaFilter`, each eye in its own texels): the fitted canvas, a network screen's half formats, and a replicated output's eyes, which now go straight into a fitted stream, scaled once; a picture at 1:1 or enlarged keeps the blit.
`r1034-0007` is its test (`testPanelTransmissionShrink`: a desktop of one white pixel in every 3x3 block, at its own size, a third, a half, two thirds and enlarged; `KWIN_PHONE_SHRINK_PROOF` keeps the pictures) and the cost case `testStereoDownscale streamShrinkCost`.
Upstream KWin has no shrink of a screencast into a smaller canvas (master at 020cc30 renders a virtual output at the size its consumer asks, merge request 10190), so both patches are ours; the filter is the edition's own (lane 501's per-eye weights).
`build-75.sh` is `build-74.sh`'s route for this source (seven arguments, the staged +74 binaries as PREVIOUS_DIR, an empty EXTRA folder and PREVIOUS_SIBLINGS_FILE).

## A window that resizes itself stays where the person can reach it (+stereo3d74)

`prepare-source-74.sh STAGED_73_DIR OUT` takes the staged +73 source (the stage, its .dsc checked by hash, the orig tarball and its signature beside it) and adds the 29 patches of `window-inside-screen/` in the order of its `series`.
Symptom it fixes: a program that makes its own window larger after it opened (VLC Stereo sizing its window to a film) grew from the window's top-left corner, so on a 1920x1080 screen a 1713x1074 window stood at (660, 316) and reached 453 pixels past the right edge and 310 below the bottom.
KWin 6.7 kept such a window's top-left corner and did not keep it inside the work area (its X11 path does, `keepInArea` after `resizeWithChecks`; its xdg-shell path did not).
Upstream fixed it for 6.8: Vlad Zahorodnii's 1073df28 ("Center xdg-toplevel surfaces when they resize by themselves": a resize the client makes without a configure grows about the window's centre) and 18b044c2 ("Confine xdg-toplevel surfaces when the window geometry changes": the result is kept where the person can reach it, as an interactive move is).
They stand on upstream's reworked geometry code, so twenty more of upstream's commits come with them, each its own patch with its DEP-3 header, in upstream's order (s74-0001..0024, with upstream's two test fixes made for them): the xdg window geometry from 6f25aac272 to its revert b392271a18 and its replacement 17b2f8f865 with 36cdac60ff; the move resize tracking without configure flags (287299af11, 89fc6ba5d6); the gravities (43e1f4ee28, 81300c5ff2); the interactive move and resize confinement (4f0ffc6f3f, ccc5a81e23, 1ac1bd1833, 4e852428cd, ca4bd9d09f, c9ba0758cc, c414af3758, 51f4ae1115); the geometry moved into each window type (c28e4338ee, 7ccfa8f0e5); four test fixes (7dce91a6a3, 6602f26c2c, daf8542e7e, 0cfda9431a: a test client that renders a configured size without acknowledging the configure now resizes on its own, about its centre).
Two are adapted, each saying how: 287299af11 removes the function where the edition's +stereo3d49 change lived, and 1073df28 is carried without its hunk in `installPlasmaShellSurface()`, because upstream's acd1262777, which moved that function to `XdgToplevelWindow`, is not carried: it removes the xdg-popup path the edition's popup border (s44-0001) extends.
s74-0025..0027 are Plasma/6.7's fixes on the same files after 6.7.4 (17b4440514, 706e4892c6, b0474eae4c).
s74-0028 is ours: +stereo3d49's `m_configureRequestsSize` over upstream's new gate in `XdgToplevelWindow::handleRoleCommit()` and `XXPipV1Window::handleRoleCommit()` (a configure about to go out holds the committed size back only when it asks for a size), and 1073df28's gravity reset where 6.7.4 has `installPlasmaShellSurface()`.
s74-0029 is ours too: testInputMethod's testOnScreenKeyboardKeepsFieldInView (s67-0002) acknowledges the configures it follows, as upstream's 7dce91a6a3 does for testGrowShrink, since its window otherwise moved to y 150.
Upstream's test changes come with their commits (testXdgShellWindow, in `test-in-container.sh`'s list), and s49-0002's three tests still run there; the row's other geometry tests (testMoveResize, testPlacement, testQuickTiling and the rest) are named in the record.
`build-74.sh` is `build-73.sh`'s route for this source (seven arguments, the staged +73 binaries as PREVIOUS_DIR, an empty EXTRA folder and PREVIOUS_SIBLINGS_FILE).
Credits: Vlad Zahorodnii for the geometry commits, Yifan Zhu as co-author of 1ac1bd1833; zhang shoucheng (17b4440514, 706e4892c6) and Xaver Hugl (b0474eae4c) for the stable fixes.

## Every screencast at the output's rate, and a kwin-dev that configures alone (+stereo3d72)

`prepare-source-72.sh STAGED_71_DIR OUT` takes the staged +71 source (the stage, its .dsc checked by hash, the orig tarball and its signature beside it) and adds, after `vrhome-0008`:

- `dev-config/r1097-0001`: KWinConfig.cmake finds Qt6Widgets and Qt6DBus, which `KWin::kwin` links publicly (no upstream commit or merge request exists for these two, searched 2026-12-05);
- `screencast-pacing/r1098-0000`: upstream cf504925 ("screencast: Timestamp frames at capture time", David Weber, KWin master and Plasma/6.8, an ancestor of 3fad2bbc): each frame's PipeWire time is taken when it is recorded, not from the output's last presentation; the edition's output source reads the panel's own render loop, so its `clock()` is removed by hand;
- `screencast-pacing/r1098-0001`: upstream 3fad2bbc ("plugins/screencast: make screencasts smoother", fililip s., BUG 524129, merge request 9736, KWin master and Plasma/6.8), adapted: the edition's "preserve fractional refresh" patch already had the nanosecond interval, the precise timer and the millihertz maximum frame rate, so only the deadline (`m_nextDue`, `frameInterval()`) is carried, and the wait is exact in nanoseconds where upstream rounds up to milliseconds.

It also gives kwin-dev the Depends `extra-cmake-modules (>= 6.26.0~)` and `libdrm-dev (>= 2.4.118~)` (the versions the source builds with), and gives `stereo-capture.patch` its DEP-3 header (`dev-config/stereo-capture.dep3`; the script checks the diff below it is +71's, byte for byte).
Measured (rig, 1920x1080 at 60 Hz, AMD, the same KRdp and KPipeWire in every row): before the change KWin delivered 54.7 (HEVC) and 56.45 (H.264) frames a second to the stream, with a frame two refreshes after the one before 161 and 106 times in 30 s; KPipeWire took every frame delivered.
With 3fad2bbc alone, a frame recorded before the output presented it kept the previous presentation's time and KPipeWire dropped it as a duplicate (156 and 376 in 30 s; 54.5 and 46.4 taken a second); with cf504925 before it, HEVC took 60.0 a second (KWin delivered 59.96), and H.264 took the same as without the change (52.3 to 52.8 against 52.5 to 53.7 on a loaded station), held by the rig's receiver, which decodes H.264 in software.
`build-72.sh` is `build-71.sh`'s route for this source. Credits: David Weber for cf504925, fililip s. for 3fad2bbc; the screencast stream's own lines name its authors.

## Plasma Stereo VR Home's KWin (+stereo3d71)

`prepare-source-71.sh PUBLISHED_70_DIR OUT` takes the published +70 source (its .dsc checked by hash, the orig tarball and its signature beside it), adds the recording patch and its `Provides: kwin-stereo-recording (= 1)`, then the eight patches of `vr-home/`, made on top of +70 with the recording patch applied:
- vrhome-0001: `WindowThumbnail.eye` draws one view of a window with two (the home's screens of stereo windows);
- vrhome-0002: `QuickSceneEffect.screens` (the outputs the effect draws on; every output until set, as before) and `QuickSceneEffect.exclusive` (true as before; false draws without grabbing the keyboard, intercepting the mouse or becoming the active fullscreen effect). Methods, signals and properties only: the class keeps its layout for effects built against +70, such as kdeplasma-addons' Cube;
- vrhome-0003 and 0004: KWin merge request 8671 by Stanislav Aleksandrov, carried as upstream wrote it (`InputDeviceHandler::setHoveredWindowFinder`, `PointerInputRedirection::setPositionLimiter`; an empty function gives KWin's own behaviour); 0004 keeps 6.7.4's `interactiveOutputAt()` in the default limiter. They add data members to the input classes, which only a plugin built outside KWin's source would see;
- vrhome-0005: `core/headsetview.h` and `scene/stereodepth.h` are installed with KWin's other headers;
- vrhome-0006: `SceneView`'s stereo limits take the output's display factor, as the surfaces' element limits do since +70;
- vrhome-0007 and 0008: testQuickStereo builds against libkwin's `StereoDepth`; testPointerHooks tests the finder and the limiter. testQuickScreens (in 0002) tests the outputs and input.
Measured on 2026-12-05 on the built tree against +70 with the same tests: testQuickScreens 6 of 6 (+70: three fail, every output by default passes), testQuickStereo's limits 3 of 3 (+70: testLimitsFollowTheDisplay fails), testPointerHooks 4 of 4 (+70: does not build, no setHoveredWindowFinder or setPositionLimiter), the two headers in `cmake_install.cmake` (+70: neither); the same on AMD and NVIDIA.
`build-71.sh` is row 1001's (build-70.sh's route for this source). Credits, as the changed files name their authors: QuickSceneEffect and SceneView (effect/quickeffect.cpp: Vlad Zahorodnii), the window thumbnail (scripting/windowthumbnailitem.cpp: Martin Gräßlin, David Edmundson, Vlad Zahorodnii), KWin's input (input.cpp and pointer_input.cpp: Martin Gräßlin, Roman Gilg, Vlad Zahorodnii, Harald Sitter), and Stanislav Aleksandrov's merge request 8671.

## Known USB-C glasses by their published EDIDs (+stereo3d68)

`prepare-source-68.sh STAGED_67_DIR OUT TOOLKIT` takes the staged +67 source (the stage, its .dsc checked by hash; the orig tarball and its signature beside it) and adds two patches.
s68-0001 gives mockGlassesTest the EDIDs other owners published for their glasses, as rows of hex in `autotests/integration/data/*.hex` with every source and SHA-256 in `usb-c-glasses-edids.txt` (linuxhw/EDID's probes, an owner's xrandr and edid-decode captures in the xrdome project, drm/misc issue 53, an NVIDIA forum attachment), and two controls: a 32:9 monitor (AOC AG493UG7R4) and an ordinary monitor with XREAL's PnP ID (MRG 0x2411).
s68-0002 adds their identities to `s_stereoGlasses`: the XREAL Air 2 Pro (MRG 0x3135) and the VITURE Pro XR (CVT 0x3132) keep their identity in Full SBS, one 3840x1080 at 60 Hz, and come up in the side by side (full) twin as the One Pro does; the Nreal Light (MRG 0x3131), XREAL Air (MRG 0x3132), VITURE Beast (VIT 0x0120), Rokid Air (LBT 0x4752), Rokid Max (LBT 0x4753) and TCL SmartGlasses (TCL 0x03D4, 0x03D5) are known by their 2D EDID only, so their option is on and the twin follows if their Full SBS EDID keeps the identity.
Measured on 2026-11-26: testMockDrmGlasses 26 of 26 on +68's built tree; with +67's table put back in that tree (the One Pro alone; the built tree is the Lean Code projection, so s68-0002 does not reverse with patch) 13 fail, the eleven glasses rows on their glasses option and the twin and both mode-following rows, while the controls and the One Pro's tests pass. In a VKMS guest on the published kernel 7.3.4-stereo3d18, one DisplayPort connector reading each real EDID, 30 rows as expected: on +64 every new pair comes up with its glasses option off and the two Full SBS EDIDs as a plain 3840x1080 desktop; on +68 the VITURE Pro XR and XREAL Air 2 Pro Full SBS EDIDs come up as the side by side (full) twin, each 1920x1080 eye's 2,073,600 samples at their place and the 2D desktop the same in both halves, the 2D EDIDs keep their 2D mode with the option on, the One Pro is unchanged and both controls stay 2D with the option off.
The identity table `sparky-os/data/stereo-glasses.json` lists the same glasses with every mode its sources show, and `sparky-os/tests/check-stereo-glasses-table.py --kwin SOURCE` checks it against the source's `s_stereoGlasses` and its EDID files.
Credits: the EDIDs' sources by name, in `usb-c-glasses-edids.txt` and ATTRIBUTIONS.md (the Linux Hardware Project and the users who uploaded probes to linuxhw/EDID, Nick Andrade's xrdome, Sefa Eyeoglu's drm/misc issue 53, pgratz's NVIDIA forum report, 8796n's obs-nyan-real-3dof, Kevin Durbin's xreal-linux); the output configuration store is Xaver Hugl's.
`build-68.sh` takes build-67.sh's seven arguments with the staged +67 binaries as PREVIOUS_DIR, an empty EXTRA folder (every build dependency of +67 is in r1123a) and an empty PREVIOUS_SIBLINGS_FILE; testMockDrmGlasses is already in `test-in-container.sh`'s list.

## A keyboard that is not the input method hears a second touch and keeps the field in view (+stereo3d67)

`prepare-source-67.sh STAGED_66_DIR OUT TOOLKIT` takes the staged +66 source (the stage, its .dsc checked by hash; the orig tarball and its signature from the published pool) and adds three patches, where Plasma Keyboard is the on-screen keyboard of Fcitx 5 in the Japanese, Korean and Chinese sessions: a second program with a layer-shell window, not KWin's input method.
s67-0001 carries Vlad Zahorodnii's merge request 9601 (master 296e7c17 and 5bc7c913) to 6.7.4's filter, where the check that keeps `zwp_input_method_v1` and `zwp_input_panel_v1` to KWin's own input method stood below the early "not blacklisted" return and never ran: a Fcitx 5 started by D-Bus activation in a Latin session took KWin's input panel.
s67-0002 adds `testShowRequestedOnFocusedField` and `testOnScreenKeyboardKeepsFieldInView` to testInputMethod (red on +66: 24 pass, these two fail; the mock input method's panel is an overlay there, as Fcitx 5's candidate popup is).
s67-0003: every request of a text field for the keyboard (text-input v2 and v3 `show_input_panel`, the internal context's request), also from a field that already has the focus, is said as the scriptable D-Bus signal `showRequested()` of `org.kde.kwin.VirtualKeyboard`, so a keyboard that is not the input method shows on a second touch as KWin's own does (KWin's own rule still decides: touch or pen, "Only when in Tablet Mode").
`setOnScreenKeyboardShown(bool)` on the same interface: the calling process's shown layer-shell window, found by the caller's process and never by coordinates it sends, is kept clear of as KWin's own input panel is (`Window::setVirtualKeyboardGeometry`: the focused window ends where the keys begin, full-screen and desktop windows and the "overlay" option as before) while KWin's own panel is not shown at the bottom, and text-input v2 hears the overlap in `input_panel_state`; the window gets its place back when the keyboard says it is hidden, its window closes or its program leaves the bus.
No protocol a client speaks changes.
`build-67.sh` takes build-66.sh's seven arguments with the staged +66 binaries as PREVIOUS_DIR and an empty PREVIOUS_SIBLINGS_FILE; testInputMethod joins `test-in-container.sh`'s list (and its session-bus list).

## A network screen is a screen like the others (+stereo3d66)

`prepare-source-66.sh STAGED_65_DIR OUT TOOLKIT` takes the staged +65 source and adds four edition patches and one catalogue patch (Throw to a Cast device).
s66-0001 adds the tests, red on +65: `networkedOutput` and `networkedChoiceKeptByIdentity` in test_virtual_output_properties, `testNetworkedOutput` in screencasting_test (every format the output offers, with and without its eye swap, and 2D) and the integration test testThrowToMenu.
s66-0002: an output the screencast protocol's version 7 request makes without the split-eye flag (`networked`, a Cast device) gets the VirtualStereo and StereoSwapEyes capabilities, so Display Settings offers its "Anaglyph" and "Other stereo formats" switches and its eye swap as for a monitor; `VirtualOutput` and `DrmVirtualOutput` make the format twins of its 2D mode from those switches as a monitor's are made, its mode being its native raster (side by side half, top and bottom, rows, columns and checkerboard left eye first, side by side full for a mode two eyes wide, the two anaglyph twins; never frame sequential, since a stream sends a frame on damage, not at every refresh), it arrives in 2D at the device mode, and the configuration store gives back the format, switches and swap the person chose for that device (by its name, the protocol's persistent identifier) when the saved mode is a twin of the device's current mode.
The headset's split-eye outputs keep every row they had.
s66-0003: the stream of such an output in a 3D format is that output's picture: each eye drawn at the device raster, squeezed into its half for side by side half and top and bottom, mixed with the Dubois matrices for the anaglyph twins (one copy now, `opengl/anaglyphmatrix.h`, which the DRM layer uses too), interleaved with the screen layer's own `opengl/stereopattern.frag` for rows, columns and checkerboard (the parity counted from GL's bottom row, since the stream's storage is mapped top-left first), each eye whole in its half for side by side full, the eyes in the order its swap gives; in 2D one view, as before.
A format or swap chosen while the screen streams repaints its whole picture and sends a frame (nothing in the scene is damaged by it), and the typed panel request accepts a network screen that comes back in its device's saved 3D format (it compares the split-eye flag with the panel's own instead of asking every non-split panel to have no eyes); the installed-package session found both, and `testNetworkedFormatChangeReachesStream` and `testNetworkedChoiceComesBack` hold them.
s66-0004: the window menu keeps "Move to Screen" for the computer's own screens and lists networked outputs under "Throw to" by their device names (the protocol's description); `kwin-throw-to-menu.po.patch` gives "Throw &to" in the nine catalogues by the names rule.
`build-66.sh` takes build-65.sh's seven arguments with the staged +65 binaries as PREVIOUS_DIR and an empty PREVIOUS_SIBLINGS_FILE; testThrowToMenu joins `test-in-container.sh`'s list.
testScreencasting needs a PipeWire and a WirePlumber of the container's own and is run apart from that list.
For the next rebase: upstream KWin's !10355 ported the screencast plugin away from OpenGL and !10427 (open) lets only the creating stream resize a virtual output; s66-0003 meets the first.

## A window that went with Xwayland (+stereo3d65)

`prepare-source-65.sh PUBLISHED_64_DIR OUT TOOLKIT` takes the published +64 source (r1123a) and adds three edition patches, a station where every selected window stayed translucent after Xwayland died. s65-0001 adds testTranslucencyXwayland and a check to testXwaylandServerCrash (both fail on +64). s65-0002: `Workspace::removeWindow()` makes "no window active" through `setActiveWindow(nullptr)`, so `windowActivated(nullptr)` reaches effects and scripts when the active X11 window goes with Xwayland (the shutdown path of `cleanupX11()` skips `activateNextWindow()`); the translucency effect forgets a deleted window and handles the newly active window before the previous one. s65-0003: when KWin finds the X11 connection broken it keeps one notice in the person's store of sparky-stereo-problems (messages LOCAL5 to LOCAL7 in `stereo-replica-lang`, ten languages, `--subject LOCAL5=LOCAL6` in `rules`); the notice stays until the person dismisses it, a later stop replaces it, and the engine is not called at KWin's start (such a call moved which of Xwayland's death signals KWin read first: testXwaylandServerRestart failed 4 runs in 5). `build-65.sh` takes build-64.sh's seven arguments with the published +64 binaries as PREVIOUS_DIR; its PREVIOUS_SIBLINGS_FILE lists only edition packages this build needs that are not published yet (none for +65: an empty file), since the build's own packages are already the gate's inputs and a second version of one of them stops it ("conflicting supplied package: kwin-common; provide one authoritative edition snapshot"). The build image needs the repository key in `/etc/apt/trusted.gpg.d/sparky-stereo-repo.asc` and a user with uid 1000. The new tests join `test-in-container.sh`'s list.


## Screenshot replies on the replica successor (+stereo3d62)

`prepare-source-62.sh STAGED_61_DIR OUT TOOLKIT` keeps the complete +61 descriptor source and adds only the accepted screenshot-plugin/test commits from order772-kwin (ScreenShot2 version 7 and stereoOutput). The two upstream context fixes retain their original authors. The existing screenshot suite and the new reply suite remain source tests; no tests are added to the installed package payload. `build-62.sh` follows build-61.sh's seven-argument form with a +61 previous directory and cohort, a clean recipe commit, native Lean Code and the archive link/start gate. Use an owned build image/container prefix and four CPU threads. No compositing, backend, protocol or package relation change is added by this successor.

## Phone output eye swap (+stereo3d63)

`prepare-source-63.sh STAGED_62_DIR OUT TOOLKIT` uses the accepted +62 descriptor source and adds one edition patch for the split-eye phone output: both the scene rendering and composed-eye copy select the eye from that output's swap setting. DRM conversion and ordinary output capture are unchanged. The existing screencasting fixture gains swapped native and mirrored rows. `build-63.sh` uses the same seven arguments and complete Lean Code/archive gate as +62, with +62 as the previous family.

## Paper depth

KWin +stereo3d70 sends the behind and in-front steps for the surface's selected output. Each step uses the global Element limit and its direction's display factor. The 3D Depth page writes `[StereoDepth] ElementLimit` with default 1 and minimum 0. Optional directional reference depths use `SunkLimit` and `PoppedLimit` under `[StereoDepth][<output UUID>]`. The output identifier is in `kwinoutputconfig.json`.

Prepare the source with `prepare-source-70.sh` from the +69 closure and build with `build-70.sh` against plasma-wayland-protocols +14. The sources used for initial qualification have `SOURCE_DATE_EPOCH=1795730457`. Run `testStereoDepthExchange` to check the wire group after moving a window, editing the element limit and overriding one display direction.

The edition's display and element depth work is by Daniel Ramos. KWin's options code credits Matthias Ettrich, Luboš Luňák and Martin Gräßlin. The surface code credits Martin Gräßlin and Vlad Zahorodnii. The display policy comes from libstereo-policy.
