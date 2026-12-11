# TORCS in stereo: it starts in stereo, "Enable 3D" is its off switch, the separation comes from the person's depth limits

The source producer starts from the published TORCS 1.3.7+dfsg-5+stereo3d4+lc1 and verifies its descriptor.
That source already carries the screen planes by camera mode, the libtgfclient Xrandr link correction, the stereo drawable asked for only where the display offers one, and the launcher of row 693's first step.

## What +stereo3d5 adds (queue row 693)

Daniel, 2026-11-18: a stereo program the edition ships starts in stereo, and "Enable 3D" in the program's own options is its off switch; with no saved choice a game takes the screen's current mode; and (CLAUDE.md, 2026-11-19) one separation setting, the person's, in one place.

- `setup-keeps-the-persons-screen-and-graph-files.patch`: `setup_linux.sh` copied a newer shipped `screen.xml` or `graph.xml` over the account's own at the next start (the person's went to `FILE.old`); those two are now copied only into an account that has none.
- `enable-3d-display-settings-and-first-start.patch`: "Enable 3D" (Yes by default) and "3D display settings..." in Options, Display, kept in `~/.torcs/config/screen.xml` and applied by Apply (which restarts the game); the launcher no longer sets `PLIB_SSG_STEREO` (set by hand it still decides one run). A new account's `screen.xml` names no size, and the game starts at the screen's current mode, full screen, without a mode change; a saved size is kept, and a saved full screen at the screen's own size also opens without GLUT's game mode (its unmanaged window is not a declared window for Stereo KWin).
- `separation-fitted-to-the-depth-limits.patch`: no separation of the game's own (it was 0.065 m driver, 0.10 m chase); the main view's separation is the largest that keeps every pixel inside the person's limits (libstereo-declare on the game's X11 window), from a depth pass of the camera between the eyes at a quarter of the view's size; the sky at infinity; the screen plane of each camera mode kept; limits not offered, late or unreadable are said on the picture.
- `3d-sentences-in-ten-languages.patch`: the fonts hold ASCII only; the renderer reads UTF-8 and draws the person's language from glyph files made at build time (`make-glyphs.py`, DejaVu Sans Bold and Noto Sans CJK Bold by region).
- `debian/control` and `debian/rules`: made by `prepare-source.py` from the published ones (no copy lives here): Build-Depends libstereo-declare-dev, python3-pil, fonts-dejavu-core, fonts-noto-cjk; the glyph files are made before the data is installed.

`build.sh PUBLISHED.dsc WORK POOL IMAGE ARCHIVE EXTRA_DEBS`: EXTRA_DEBS holds the published plib packages and libstereo-declare1, the link gate's siblings outside Debian; the published version is qualified with them and its own torcs-data (`SPARKY_LC_PREVIOUS_SIBLINGS_FILE`: unset, the gate now reads an empty previous universe and refuses the published package's edition plib).

Upstream searched first (TORCS master, 1.3.9-test1, 2026-09-30): no stereo, no first start at the screen's mode; Bernhard Wymann's longer resolution list (46731dcca84b, b2b180bc2b47) is the `#else` branch of `USE_RANDR_EXT`, which Debian's build defines, so it is not carried (the Display options list RandR's sizes, and the patch adds the screen's mode when RandR lacks it). plib's ssg.cxx last changed upstream in 2012 (r2171).

## +stereo3d4 (queue row 693, first step)

Daniel, 2026-10-10: stereo by default. Until +stereo3d3 the game drew in stereo only when the person set `PLIB_SSG_STEREO=ON` by hand.

- `launcher-starts-in-stereo.patch`: `/usr/games/torcs` sets `PLIB_SSG_STEREO=ON` when the environment does not set it. `PLIB_SSG_STEREO=OFF torcs` starts the game in 2D; a value the person set is kept.
- `stereo-drawable-only-where-offered.patch`: before the game picks its video mode it tests whether the display offers a stereo drawable. Where it does not, the game prints one line ("This display offers no stereo drawable: TORCS draws in 2D.") and goes on in 2D with its usual video mode, so the default never stops the game from starting.

Proof (2026-11-23, a throwaway container with the published repository against Debian testing of 2026-11-18, llvmpipe; rows in the stage's `proof/`):

| Display | Package | Started with | The launcher hands the game | Result |
| --- | --- | --- | --- | --- |
| plain X display, no stereo drawable | +stereo3d4 | nothing set | `PLIB_SSG_STEREO=ON` | runs in 2D, the line is printed |
| plain X display, no stereo drawable | +stereo3d4 | `PLIB_SSG_STEREO=OFF` | `OFF` | runs in 2D, nothing printed |
| plain X display, no stereo drawable | +stereo3d3 | `PLIB_SSG_STEREO=ON` | `ON` | stops: freeglut "FBConfig with necessary capabilities not found" |
| Stereo KWin, Xwayland | +stereo3d3 | nothing set | nothing | runs, stereo not asked for |
| Stereo KWin, Xwayland | +stereo3d4 | nothing set | `ON`, as +stereo3d3 started with `ON` | runs, the 2D line not printed |
| Stereo KWin, Xwayland | +stereo3d4 | `PLIB_SSG_STEREO=OFF` | `OFF` | runs |

Not captured again: the two eyes inside a race. That code is +stereo3d3's, unchanged and measured there.
Trap for the next proof: under Stereo KWin the game's window has a stereo-capable visual in every case, also with `OFF`, so the window's visual does not tell whether a program draws a pair; and a killed game loses its buffered output (run it under `stdbuf -oL`).

Still open in row 693: an "Enable 3D" entry in the game's own options as the visible off switch, and the same default for the other programs built on plib.

## The screen planes (+stereo3d3)

The driver profile uses a 1.8 m screen plane and 0.065 m separation; chase uses 2 m and 0.10 m.
The sky uses the world camera's infinity disparity.

`build.sh PUBLISHED.dsc WORK POOL IMAGE ARCHIVE PLIB_DEBS` prepares the source and builds it with the current toolkit and the new plib packages supplied to both APT and the archive gate.
The plib folder's README describes the shared arguments.
This recipe needs plib 1.8.5-15+stereo3d3+lc1 or newer for its additive per-draw interfaces.

The Graphic section of a person's ~/.torcs/config/graph.xml accepts stereo cockpit convergence, stereo chase convergence, stereo cockpit eye separation and stereo chase eye separation.
Package defaults and code fallbacks agree; existing personal files are left alone.
Explicit PLIB_SSG_CONVERGENCE and PLIB_SSG_EYE_SEPARATION settings override both profiles.
The existing PLIB_SSG_STEREO option enables native rendering; do not also enable a second camera-injection layer.
