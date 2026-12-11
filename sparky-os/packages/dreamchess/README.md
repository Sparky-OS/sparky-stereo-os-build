# dreamchess (queue row 692)

DreamChess 0.3.0-3+stereo3d1+lc1: Debian testing's own source, with the board drawn as a stereo pair on a screen in a 3D mode.

Design followed:
- /K3D/CLAUDE.md: every source hands Stereo KWin full side by side, declared once (here a quad buffer, which the edition's Mesa packs and declares); a program's 3D options are only Enable 3D, render resolution per eye and a shortcut to Display Settings; a program that renders its own 3D scene offers no swap.
- One separation, one place (Daniel, 2026-11-19): the separation comes from the person's depth limits on the desktop, never scaled by the window's width in the program (libstereo-declare converts them to the window's pixels).
- Scenes where we add the two cameras are fitted to the limits (Daniel, 2026-11-18): the separation is the largest for which every pixel stays inside them. DreamChess draws no pair of its own (upstream's tree has none).
- No silent fallbacks (Daniel, 2026-11-01): a screen with no 3D mode is not a failure (one view, nothing said); limits that are not offered, not delivered or not readable are said once, in the person's language.

## Patches (`patches/`, in series order)
1. Keep colourpicking FBO same size as window: upstream's c80bc87 by Walter van Niftrik (after 0.3.0), without its Unicode font calls; 0.3.0 kept the picking framebuffer at 1920x1080 whatever the window's size.
2. Read the interface's text as UTF-8, with glyphs for characters past Latin-1: the game's font is Latin-1 only, so the edition's sentences in Polish, Japanese, Korean and Chinese get their glyphs from a table made at build time (`dreamchess/stereo3d/make-glyphs.py`: DejaVu Sans for Latin, Noto Sans CJK in each language's regional face), drawn like the font's own glyphs; the ten languages en, pl, pt_BR, fr, de, es, ja, ko, zh_CN and zh_TW.
3. Draw the board in stereo on a screen in a 3D mode: the window asks for a quad buffer when Enable 3D is on; each in-game frame draws the colour-picking pass from the camera between the eyes (with the frame's and pieces' depth for the fit), then each eye into the game's framebuffer and its back buffer; parallel cameras, the plane through the board's centre at the screen, the stars at infinity, menus, panels and the pointer the same in both eyes; the separation is the largest that keeps every pixel inside the person's limits, read four times a second; Configuration has Enable 3D (on by default, applies at the next start, because the window's visual is chosen when it is made) and "3D display settings..." (`systemsettings kcm_kscreen`, else `kcmshell6 kcm_kscreen`).

The sentences reuse the edition's wording: "Enable 3D" is the stereo layer's, the display settings and the three depth sentences are KiCad's (PyMOL's and CloudCompare's), and "no quad buffer" is KiCad's with DreamChess named.

`DREAMCHESS_STEREO3D_TRACE=1` prints the limits and each new fit (nearest and farthest distance, separation, the nearest pixel's and infinity's disparity) to stderr.
`DREAMCHESS_STEREO3D_DUMP=FILE` writes the depth that fit read (from the camera between the eyes) with the separation, k, the board's centre distance, the limits and the projection, once a second, so a proof can predict every pixel's disparity in closed form.

## Build
`prepare-source.sh SOURCE_DIR` fetches Debian's source and checks it against `source.sha256`.
`build.sh WORK SOURCE_DIR REPO_DIR ARCHIVE_DIR PREVIOUS_SIBLINGS_FILE SIBLINGS_FILE` builds the source and every binary (dreamchess and dreamchess-data, which now carries the glyph tables) in a container from `build-in-container.sh`: the build dependencies gain libstereo-declare-dev (>= 1.12.2), libx11-dev, pkgconf, python3, python3-pil, fonts-dejavu-core and fonts-noto-cjk; `debian/rules` makes the glyph tables before configuring; Rules-Requires-Root becomes no (the Lean Code gate's bubblewrap cannot start under fakeroot); then Lean Code, the link gate and `lean.release check-debs`, which writes the build record.

## Credits
DreamChess is by Andrew Ball, Annie Kirkpatrick, Brandon May, Kris McAulay, Walter van Niftrik, Rogier van Schaijk, Lawrence Sebald and Matthew P. Smith (its AUTHORS.txt); the Debian package is the Debian Games Team's, with Barry deFreese and Markus Koschany as uploaders and Alexandre Detiste's last upload. The carried commit is Walter van Niftrik's. Daniel Ramos asked for the 3D chess in stereo.
