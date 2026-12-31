# blender

Blender 5.2.3+dfsg-1+stereo3d1+lc1: Debian testing's own source; a window of a scene with stereoscopy on hands the desktop both views in a quad buffer, which the edition's Mesa (GLX, EGL multiview) packs and declares as full side by side.

- `stereo3d-egl-multiview-window.patch`: GHOST's Wayland EGL window as a two-view multiview window.
- `stereo3d-quad-buffer-right-eye.patch`: the right back buffer drawn for every region, and only when a window draws a right eye.
- `stereo3d-glx-mono-fallback.patch`: GLX without a stereo visual gives a mono window.
- `stereo3d-edition-quad-buffer-windows.patch`: every window asks for quad-buffer stereo; the window's own anaglyph, interlace, side-by-side and top-bottom outputs go, because the desktop makes every display format. The image and movie formats keep every stereo format.
- `packaging/`: two changes of Debian's packaging, applied by `prepare.py`, so that `blender` brings the Python modules its own scripts import.
  `python3-cattr-requests.patch` is Viktor Pashaiev's [merge request 33](https://salsa.debian.org/multimedia-team/blender/-/merge_requests/33) for [Debian bug 1151174](https://bugs.debian.org/1151174): without `cattrs` and `requests` the extensions add-on does not load.
  `python3-numpy.patch` is Antoine Lassagne's line of Debian's 5.3.1+dfsg-1: the FBX and glTF importers and exporters need numpy.
  When Debian's own `blender` names the modules of one of them, the build stops and says that the file can go.
- `prepare.py`: applies them; the companion of `blender-data` breaks and replaces `blender-lc-hr` of the versions whose scripts were in `blender`, and an empty `blender-lc-hr` brings it at an upgrade.
- `lean-preserve.json`: the node sources keep their comments, which Blender's `discover_nodes.py` reads.

Blender's OpenGL backend draws the stereo pair; it is the default backend of this version.

Build: as [glib2.0's](../glib2.0/README.md), with this folder and `SPARKY_DEB_BUILD_OPTIONS=nocheck`.

Test: `tests/prepare-test.py` for `prepare.py`, with Debian's text as it is and with each module already named; `release/blender-installed-check.py` in the installed Blender (node registry and a stereo render on the processor), and a stereo window captured in the proof rig.
