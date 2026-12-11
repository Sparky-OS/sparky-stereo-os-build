# speed-dreams (queue row 706)

Speed Dreams `2.4.2+git20261122.15454c9-0+stereo3d1+lc1`: upstream's main (forge.a-lec.org, speed-dreams-code `15454c90c`, 2026-11-22) with the two submodules that commit pins (speed-dreams-data `d0096d94`, freesolid `2c007192`), packaged for the edition with the stereo work of Sparky-OS/speed-dreams-code (branch `order706-stereo`) and a data patch.

## Why this source

Daniel, 2026-11-18: "that font issue is known and I think it was solved. keep the game original settings, we keep the package only up until they accept our upstream, if not accepted, then it ours to change the fonts".
The held 2.4.2-1+stereo3d1 (row 16, 2026-10-15) carried ten GLF font textures; five (Droid Sans bold and normal, Jura normal, Liberation Sans bold and normal) had no record of the fonts they were made from.
Upstream answered it in its own tree: data commits `3f25099`, `69a169f` and `2576822` (2025-11-17) add Droid Sans, Jura and Liberation Sans as TrueType fonts with their licence files, code commit `76dc8890` draws the text with SDL_ttf, and data commit `c1c9e02` (2025-11-18) removes all ten textures.
No release carries it yet (v2.4.2 is the newest tag), so the source is main at a pinned commit.
The game's fonts and settings are upstream's; nothing of the game's art or defaults is replaced.

## Version

`2.4.2+git20261122.15454c9-0+stereo3d1`: above 2.4.2 (and the never-published 2.4.2-1+stereo3d1), below upstream's next release 2.4.3; Debian revision `0` below a Debian packaging of the same snapshot.

## Source

`prepare-source.sh OUTDIR [CODE DATA FREESOLID]` makes `speed-dreams_2.4.2+git20261122.15454c9.orig.tar.xz` (sha256 491b0cee...4bf72, the same bytes on every run): `git archive` of each commit, checked against the commits recorded in the script and the code commit's submodule pointers.

## Patches (`patches/`, in series order)

1. Detect stereo buffers and retain the tested stereo mode (fork commit b6e49935e of 2026-10-15, carried onto main).
2. filesetup: keep the saved display choices when a newer shipped `screen.xml` replaces the account's copy (upstream's rule: a higher params version replaces the whole file).
3. guiscreen: with no window size saved, the screen's current mode, full screen; Enable 3D (yes by default) asks for a stereo drawable in the compatible and resizable paths.
4. tgfclient: the 3D options' sentences in ten languages (`stereotext.h`, the same wording as TORCS's), a Noto Sans CJK face where the game's fonts cannot draw them, Display Settings opened in a process of its own.
5. displayconfig: Enable 3D and 3D display settings... in Options, Display.
6. osggraph: the race in two eyes, OpenSceneGraph's own quad-buffer pair fitted each frame to the person's depth limits; the HUD once for both eyes; failures said on the picture.
7. filesetup: Enable 3D is carried only from a file written under a build that offers it (1.24 and later).
8. stereotext: the game's English (saved by its first start for everyone, and its fallback for the languages it lacks) takes the session's language; the game's French and Spanish decide.
9. tgfclient: the CJK face at the line height in pixels of the font it stands in for.
10. osggraph: the limits read on SDL's Wayland surface too (SDL takes Wayland on a Plasma session, a two-view EGL window there), after `stereo_declare_wayland_init` on SDL's display; "not offered" said only after two seconds (the first answers can come before the compositor's globals).
11. speed-dreams-data: the shipped `screen.xml` names no size and has Enable 3D on; the Display page's rows.

## Design followed

- A stereo program the edition ships starts in stereo; Enable 3D in its own options is the off switch (Daniel, 2026-11-18).
- With no saved choice a game takes the screen's current mode, full screen; a saved choice is kept (Daniel, 2026-11-18).
- One separation, in one place, the person's (Daniel, 2026-11-19); for a scene where we add the cameras, the largest offset for which every pixel stays inside the limits (Daniel, 2026-11-18). Upstream Speed Dreams draws no pair of its own (its stereo check is hard-coded off, no menu offers it, no code sets OpenSceneGraph's stereo), so the edition asks OpenSceneGraph for the pair and fits it; with the screen plane free too, the largest offset puts the nearest pixel on the popped limit and the farthest (or the sky) on the sunk limit.
- Speed Dreams' NOAI.md strictly rejects genAI/LLM-generated contributions: nothing of this goes to the project.

## Build

`prepare-source.sh`, then `build.sh ORIG_DIR WORK POOL IMAGE ARCHIVE` (see the script's header), then `lean.release check-debs`.
