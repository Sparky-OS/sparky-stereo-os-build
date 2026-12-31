# blender

Blender 5.2.3+dfsg-1+stereo3d1+lc1: Debian testing's own source; a window of a scene with stereoscopy on hands the desktop both views in a quad buffer, which the edition's Mesa (GLX, EGL multiview) packs and declares as full side by side.

- `stereo3d-egl-multiview-window.patch`: GHOST's Wayland EGL window as a two-view multiview window.
- `stereo3d-quad-buffer-right-eye.patch`: the right back buffer drawn for every region, and only when a window draws a right eye.
- `stereo3d-glx-mono-fallback.patch`: GLX without a stereo visual gives a mono window.
- `stereo3d-edition-quad-buffer-windows.patch`: every window asks for quad-buffer stereo; the window's own anaglyph, interlace, side-by-side and top-bottom outputs go, because the desktop makes every display format. The image and movie formats keep every stereo format.
- `prepare.py`: the companion of `blender-data` breaks and replaces `blender-lc-hr` of the versions whose scripts were in `blender`, and an empty `blender-lc-hr` brings it at an upgrade.
- `lean-preserve.json`: the node sources keep their comments, which Blender's `discover_nodes.py` reads.

Blender's OpenGL backend draws the stereo pair; it is the default backend of this version.

Build: as [glib2.0's](../glib2.0/README.md), with this folder and `SPARKY_DEB_BUILD_OPTIONS=nocheck`.

Test: `release/blender-installed-check.py` in the installed Blender (node registry and a stereo render on the processor), and a stereo window captured in the proof rig.
