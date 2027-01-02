# YouTube's yt3d marks, three packages (6a-2)

Three recipes, run in this order, each in the Lean Code migration container with the build record's host facts
(`sparky-os/repo/build-provenance.sh`), never on the host:

1. `build-stereo-layer.sh`: stereo-layer 1.13.0-1+lc1, the whole cohort (libstereo-av1, -layer1, -policy1, -dibr1, their -dev, -dbgsym
   and HR packages: 16 archives), from the release tag of the stereo-layer clone, whose own `debian/` is the packaging. libstereo-policy
   1.13.0 holds the one reader of the yt3d keywords (`stereo_policy_site_mark`, docs/yt3d.md). The link and start gate runs against the
   published 1.12.0-5+lc1 builds (`SPARKY_LC_ARCHIVE_DIR`: sources.json and its public keyrings, `sparky-os/lean/archive.md`).
2. `build-plasmatube.sh`: plasmatube 26.08.1-1+stereo3d5+lc1, the +stereo3d4 plain source plus `plasmatube/0006-...patch` (PlasmaTube calls
   the shared reader instead of keeping a table of the tags; the first form is right eye first and `swap` makes it left eye first, which
   fixes "3D Maestro" shown with its eyes swapped), `Build-Depends: libstereo-policy-dev (>= 1.13.0)`, `Depends: libstereo-policy1 (>= 1.13.0)`.
   The libstereo-policy 1.13.0 archives of step 1 are installed before the build dependencies and given to the gate as the siblings.
3. `build-browser.sh`: sparky-stereo-browser 6.7.5-0+stereo3d6+lc1, the published stereo3d5+lc1 source package with its orig tarball
   unchanged (so no pool conflict) plus `browser/0001` (the site mark, Gecko commit 075e18be19 over the orig's b1d115f8d3) and `browser/0002`
   (SOURCE.edition.json names that commit), the changelog entries, `Depends: libstereo-policy1 (>= 1.13.0)`, `MOZ_SOURCE_CHANGESET` and the
   vendor baseline's commit; the new source package is made with `dpkg-source -b` and the build runs from it.

## Browser +stereo3d7 and KWin +stereo3d43 (2026-11-05)

4. `build-browser.sh` now makes sparky-stereo-browser 6.7.5-0+stereo3d7+lc1: the stereo3d5+lc1 source plus `browser/0001` and `0002` as
   before and `0003` (Gecko 075e18be19 to 81fecb57fb: the flat WebXR modes, the CSS depth property, the VR quit fix) and `0004` (the
   3D Display strings in the nine languages), `Depends: libstereo-policy1 (>= 1.15.0)`, `de` in the multi-locale package, the
   changelog entries for +stereo3d6 and +stereo3d7. `BROWSER_JOBS` (default 8) sets the threads. The patches were applied to the orig's
   own files and the result compared byte for byte with the Gecko commit's files (33 of 33 equal).
5. `../kwin/build-43.sh`: kwin 4:6.7.4-2+stereo3d43+lc1 from the +stereo3d42+lc1 source (`prepare-source-43.sh`, patches `s43-*`:
   the output's depth limits from libstereo-policy and protocol 5), Build-Depends libstereo-policy-dev (>= 1.15.0). The archive link
   gate needs libstereo-policy1 (>= 1.15.0) in an archive: until stereo-layer 1.15.0 is published, a fixture archive
   with a throwaway key holds the stereo-layer debs (SPARKY_LC_ARCHIVE_DIR with a second source in sources.json); rebuild the
   gate against the published library before publication.

## Browser +stereo3d7 again, the depth from KWin (2026-11-06)

`browser/0003` now runs to Gecko 73841dee65: the browser binds `kde_stereo_content_manager_v1` up to version 5 and follows
`kde_stereo_depth_v1` (awake, and the sunk and popped limits of the output the window mainly sits on, live); a click lands where a
depth element is drawn; scroll frames inside it move with it in both copies; a KWin whose protocol is older than 3 leaves the pages
on libstereo-policy's default with a console notice. The recipe is unchanged otherwise (`BROWSER_JOBS=4`, `SIBLINGS_DIR`).
The stage folder 414c-browser-7 supersedes 414b-browser-7.

## Browser +stereo3d8, the stereo window rule, popups as popups, about:support (2026-11-06)

`browser/0003` now runs to Gecko 9e5eab05c5: a popped element that touches the output's edge stays at the screen (KWin's
`output_edges`, the viewport's flush sides; a page in full screen), every popup (the `<select>` list, tooltips, form autocomplete, permission
prompts) is an xdg_popup of its own surface under Stereo KWin (`widget.wayland.popups-as-xdg-popups`), and about:support says that
DMABuf WebGL on NVIDIA is forced on by `widget.dmabuf-webgl.stereo-nvidia.enabled` (or blocked, saying the preference is false).
`build-browser.sh` makes 6.7.5-0+stereo3d8+lc1 (`browser/changelog8.top`, `0002` states the commit and the version). The call is as for
+stereo3d7: `BROWSER_JOBS=4 SIBLINGS_DIR=.../siblings-1171 SPARKY_LC_ARCHIVE_DIR=.../archive SPARKY_REPO_DIR=/var/tmp/sparky-repo-current`.

## Browser +stereo3d14, the camera hack from the person's depth limits (2026-11-10)

`browser/0013` is Gecko 6be1abb34e to ac402b8caa (branch order473u of the fork): a WebGL canvas drawn once out of view shows both eyes,
the left eye is the page's own camera (a 2D output shows what the page draws), the zero-parallax plane follows the scene inside the
person's popped limit (the camera hack and the flat WebXR display), the hack's separation is the sunk limit of the window's
`kde_stereo_depth_v1` depth_limits over 1920 pixels scaled by the 3D Canvas menu's Less, Normal, More and Most
(`webgl.stereo-camera.separation-from-limits`), and a depth buffer that cannot be read is said once on the page's web console.
`0014` states the commit and the version, `changelog14.top` the entry. The recipe starts from the +stereo3d13+lc1 source (the stage folder of
that build is the published folder), is called as for +stereo3d8 with `BROWSER_JOBS=4`, and names its container with `BROWSER_CONTAINER`.

The edition's browser has no setting for the depth of a 3D picture, the screen plane or the kind of device (a program's 3D options are only enabling 3D, the render resolution and a shortcut to Display Settings; the rest is KWin's). `browser/0013` now runs to Gecko 1981fbd3f7: the 3D Canvas and 3D Display menus' Less, Normal, More and Most, the screen plane choices and the Flat TV, Flat headset and VR over the phone modes are removed with their preferences, `FlatMode()`, the `stereo-camera-depth` permission and strings; `0015` removes the strings from the nine languages and adds the Display Settings item's label. The device chooser stays in the fork's branch `order473u-upstream-offer` (Gecko fe59fb1c3a), for an offer to Waterfox, not in this package.

`browser/0013` runs to Gecko 5f618506a2 and no longer carries the branding folder (it stays an untracked folder of the tree, as the build expects it). The browser makes up no separation: canvases in workers get the limits the process was told, a scene with no known limits stays flat, and the notification bar says why where the desktop has no Stereo KWin. The Display Configuration item runs `systemsettings kcm_kscreen` only and is labelled with KDE's own name for the page in KDE's own translations; `0015` carries the strings of eight languages, `0016` Spanish for es-ES, es-MX, es-AR and es-CL, and the recipe adds those four locales to `package-multi-locale` (German was already in it). The package then ships the locales en-US, pl, pt-BR, fr, de, ja, ko, zh-CN, zh-TW, es-ES, es-MX, es-AR and es-CL.

## ORDER 546 milestone 2 (2026-11-13), superseded by ORDER 616

Milestone 2 of ORDER 546 wrote `browser/0017` and `0018`: where the browser's own compositor runs in software, the camera hack and the flat WebXR display were turned off for the session and the notification bar said so.
They were never in a built series, and ORDER 616 replaced them (they stay in this repository's history, merged as e5960ea8).
The software compositor there is the browser's own (software WebRender), not Stereo KWin, and turning 3D off accepted a limit; a piece without stereo is work to build.

## Browser +stereo3d15, the two views declared under software WebRender (2026-11-16)

Under software WebRender (a computer or virtual machine without usable 3D, a blocklisted driver, `gfx.webrender.software`) the browser still uses its native Wayland compositor (`RenderCompositorNativeSWGL`, shared memory buffers), so a WebGL canvas keeps a surface of its own.
What was lost was the canvas's stereo mark: WebGL swaps through `SurfaceFactory_Basic` there (`TexTypeForWebgl` answers `Unknown` under software WebRender), and `SetStereoMode` wrote the mark only into a DMABuf, so the pair was read back into an RGB buffer without a mark and its surface was never declared.
`browser/0017` (Gecko 150684b3a7 and 5787349248, branch order616 of Sparky-OS/waterfox) carries the mark with the buffer read back into the remote texture's `BufferTextureHost` and its RGB image descriptor, which WebRender already passes to the compositor surface it draws the picture into; and, for a canvas WebRender draws into the page's tiles once per eye (a rounded clip), `brush_image`'s bounds for a rectangle texture start at the eye's part, so the right eye's view is not clamped to the canvas's background. `0018` states the commit and the version, `changelog15.top` the entry.
Nothing was measured impossible, so the package has no notice for this case: the camera hack and the flat WebXR display are declared full side by side on the canvas's own shared memory surface.
The recipe starts from the published +stereo3d14+lc1 source (its pool folder), with `BROWSER_JOBS`, `BROWSER_CONTAINER`, `SIBLINGS_DIR`, `SPARKY_LC_ARCHIVE_DIR` and `SPARKY_REPO_DIR` as for +stereo3d14, and the compiler bundle rebuilt with `debian/fetch-toolchains.py` when the earlier one is gone.

## Browser +stereo3d19, an immersive session's views fitted to the person's depth limits (2026-12-12)

On a flat 3D screen an immersive WebXR session draws the two views the browser gives it, so the browser adds the cameras, and they are fitted each frame so that every pixel stays inside the person's depth limits, the nearest pixel at the popped limit and the farthest at the sunk limit.
`browser/0027` (Gecko 5e96c6543b and 750c8c1483 on 1513cd0c6a, branch order760 of Sparky-OS/waterfox) decodes the session's depth with the projection its views carry (VRFieldOfView's, clip depth 0 to 1), reads every pixel of every presented frame, and fits the separation and the screen plane in `XRSession::FitFlatViews` and `FlatFit` with the window's limits from the compositor (`nsDisplayStereoDepth::LimitsFor`); a page that draws without depth is shown flat and the session's bar says so.
`0028` carries that sentence in the nine other languages (the Spanish text in es-ES, es-MX, es-AR and es-CL), `0029` states the commit and the version, `changelog19.top` the entry.
The recipe starts from the published +stereo3d18+lc1 source (its pool folder in the r1211a tree), with `BROWSER_JOBS`, `BROWSER_CONTAINER` and the compiler bundle rebuilt with `debian/fetch-toolchains.py`; the link gate runs after the build in the round's frozen archive view.

## Browser +stereo3d20

Use the same published +stereo3d18 inputs as for +stereo3d19.
The recipe replaces patch 0003 before applying the series, so the two CSS depth use counters never enter the new Debian patches.
Patch 0030 keeps Mozilla's generated YAML and C++ in step while preserving Servo's property indices.
Patch 0031 removes the two geometry overrides.
Patch 0032 extends the immersive fit to inline stereo using the canvas framebuffer and the same localized notice.
Patch 0033 records the engine revision.

## Browser +stereo3d21

Use the same published +stereo3d18 inputs as for +stereo3d20; the series is the same up to 0033.
Patch 0034 (Gecko 190dbff1af on 01392ecbee, branch order1207 of Sparky-OS/waterfox) is the camera route of an
orthographic camera gets its two views; one scene fit in the depth buffer's terms, P(d) = a d + b, taken by every recognised
camera through its own matrix (`StereoCameraRows`); the target chosen from each frame's draws; the depth reduced on the card
and read through a pixel pack buffer with a fence that is never waited for (the immersive route reads the same way); a page
that clears the canvas's depth after its scene read before that clear; draws without depth into the target as backgrounds
(perspective, before the scene) or 2D items (orthographic); the right eye's first frame with its depth.
Patch 0035 carries the 3D Canvas menu's flat sentences in the nine other languages, 0036 records the engine revision and the
version, `changelog21.top` the entry; the staged +stereo3d20 and +stereo3d19 entries stay in the chain with their dates.

## Browser +stereo3d22

Use the same published +stereo3d18 inputs as for +stereo3d21; the series is the same up to 0036.
Patch 0037 (Gecko 4c092853d7 on 190dbff1af, branch order1207 of Sparky-OS/waterfox) is the still-frame
rule: a frame left on screen with the fit of an earlier frame gets, once, the signal a real change of its window
gives (a resize event at the page's window, its size unchanged), unless the page draws by itself or the person interacts with
it; the answers are looked at between frames on the context's own timer; with no new picture and an end outside the person's
limits it is presented again with the left eye's picture in both eyes until the page draws (the swap chain's front buffer, no
copy held); the fit is made for the kind of camera that drew most of the read frame's scene into its target, and the other kind draws with the views together until a frame it draws most of is read.
Patch 0038 carries the 3D Canvas menu's sentence for that flat canvas in the nine other languages (the reason as the
item's label, the whole sentence as its tooltip), 0039 records the engine
revision and the version, `changelog22.top` the entry; the staged +stereo3d21, +stereo3d20 and +stereo3d19 entries stay in the
chain with their dates.

## Browser +stereo3d23

Start from the published +stereo3d22+lc1 source: its pool folder is `PUBLISHED_DIR` and its `orig-xite` tarball is the fourth argument.
The published series is the recipe's 0001 to 0039 byte for byte, so the recipe adds only patch 0040, which records the version (the engine commit 4c092853d7 is unchanged).
`browser/package-prefs-webgpu.js` goes into `debian/package-prefs.js` after the WebXR lines: `pref("dom.webgpu.enabled", true)`, a default a person's own value in about:config or in a profile overrides.
Measured in a session with a window (Stereo KWin in a container) on the published +stereo3d22: that one preference gives an adapter and a device on radv (AMD) and on NVIDIA 615 (its own EGL and Mesa's zink), and a fallback adapter on lavapipe; `gfx.webgpu.ignore-blocklist` changes nothing there, because Gecko's blocklist has no entry for these drivers.
Only a headless browser needs it: without a window the graphics probe does not run, the WebGPU feature is blocklisted with `FEATURE_FAILURE_GLXTEST_FAILED` and `requestAdapter()` resolves `null`.
`changelog23.top` is the entry.

## Browser +stereo3d30

`browser/0041` to `0096` are the engine's commits, one patch each (WebXR on the flat stereo display), `0097` and `0098` the strings of the session's bar in the nine languages, `0099` the engine commit and the version; `changelog24m1.top` to `changelog30.top` are the entries since the published +stereo3d23.
How far apart the two eye cameras of a real 3D scene stand is libstereo-policy's own number, by the kind of display: a program asks `stereo_policy_scene_eye_distance()` and holds no value.
`check-eye-distance.py LAYER PATCH...` reads the values from the layer's library or source and fails when an added, a context or a removed line of a patch, or its description, holds one, in micrometres, millimetres, centimetres, metres or inches, halved, signed, hexadecimal, in quotation marks, with its thousands set apart or without the zero before the point, gives one for a kind of screen, or says one kind of display's distance as a part or a multiple of another's; the name of each file is read too, and `--names LIST` takes the names of files without text. The build runs it first, on every patch and changelog entry of the series. What it does not find (numbers in words, sums, shifts) stands in its help text.
A search for the number with its unit misses `constexpr double kName = N;`, and a net diff misses a number that one patch adds and a later one removes, so it looks at every line of every patch. `test-check-eye-distance.py LAYER` plants each form in each place, a line per value, and eighteen look-alikes.
It passes over the two files that own the values (`src/policy/stereo-policy-display.c` and `autotests/policytest.c` of the stereo layer); everything else a merge publishes goes through it: files, patches and commit messages.
For a branch: `git log -p --format=%B BASE..TIP | python3 -I check-eye-distance.py LAYER -`.
`Breaks: kwin-wayland (<< 4:6.7.4-3+stereo3d3~)`: a scene is placed by the kind of 3D screen, which Stereo KWin says from that version on. `apt install sparky-stereo-browser` alone then brings KWin along, and a machine without KWin keeps none.
