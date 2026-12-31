# kicad

KiCad 10.0.9+dfsg-1+stereo3d1+lc1: Debian testing's own source, with the 3D viewer's OpenGL view drawn as a stereo pair.

Design followed:
- Every source hands Stereo KWin full side by side, declared once (here a quad buffer, which the edition's Mesa packs and declares); a program's 3D options are only Enable 3D, render resolution per eye and a shortcut to Display Settings; a program that renders its own 3D scene offers no swap.
- One separation, one place: the separation is the person's depth limits from the desktop, never scaled by the view's width in the program (libstereo-declare 1.11 converts them to the view's pixels).
- Scenes where we add the two cameras are fitted to the limits: the separation is the largest for which every pixel of the 3D area stays inside them. KiCad upstream draws no stereo pair (10.0.9 has none).
- Enable 3D is on by default; a screen with no stereo visual gives one view and nothing is said; a person who ticks Enable 3D there is told.

## Patches (`patches/series`, paths under `sparky-os`)
1. Add a stereo eye to the 3D camera (our fork gitlab.com/danielcamposramos/kicad, branch stereo3d).
2. 3D viewer: render the OpenGL view in stereo.
3. 3D viewer: light the navigator gizmo from the camera between the eyes.
4. 3D camera: the stereo disparity of a distance, and the separation that fits limits (the orthographic eyes become a shear).
5. 3D viewer: the stereo separation is the person's depth limits (a first pass from the camera between the eyes reads the nearest and farthest pixel; the limits are read again four times a second; Enable 3D and the Display Settings button are the options).
6. 3D viewer: a translucent model counts in the depth fit by its share of each pixel (that first pass is drawn into an off-screen float framebuffer; the transparent models are drawn there as the eyes draw them, with each fragment's colour its distance, so every pixel ends as the contribution-weighted mean distance of what it shows).
Then `translations/kicad-3d-viewer-stereo.po.patch`: the seven new sentences in pl, pt_BR, fr, de, es, ja, ko, zh_CN and zh_TW (the three "3D depth" sentences are CloudCompare's, "3D display settings..." is PyMOL's).

Rule of the fit: every pixel of the 3D area stays inside the person's limits, a translucent pixel's depth being its contribution-weighted mean.

Debian's wxWidgets 3.2 is built without its EGL GL canvas, so KiCad runs on Xwayland (it sets GDK_BACKEND=x11 itself) and the 3D view is a GLX child window: Stereo KWin's declared X11 child, with the limits written on it (KWin +stereo3d59, support 11).

## What KiCad 10.0.9 changed under the patches
- `EDA_3D_CANVAS::DoRePaint` also loads a raytracing hit test (`m_reload_raytracing_hit_test`): the reload stands before the loop over the eyes, once for both (patch 2).
- `OGL_ATT_LIST::GetAttributesList` first asks for a swap-copy visual on Windows: both tries carry the stereo attribute (patch 2).
- `ORPHANED_GL_OBJECTS` skips every OpenGL delete when the context is already lost: the framebuffer of patch 6 is under the same guard.
- Debian's packaging is unchanged but for nng 2 (`fixes/nng2.patch`): KiCad 10.0.6 needs libnng1, which Debian testing no longer has.

## Build
`prepare.py` makes the changes in Debian's packaging and says why at each one: `libstereo-declare-dev`, no fakeroot, no QA test programs (with them the build tree reached 31.5 GB), the debug information compressed in the build tree.

The source and the build are two steps, so that a rebuild starts from the one `.dsc`:

```sh
packages/debian-successor/make-source.sh packages/kicad DEBIAN_SOURCE_DIR SOURCE_OUT
SPARKY_LC_ARCHIVE_DIR=GATE SPARKY_LC_PREVIOUS_DIR=PUBLISHED_DEBS SPARKY_DEB_BUILD_FLAGS=-B SPARKY_DEB_BUILD_OPTIONS=nocheck \
	release/build-from-lc-dsc.sh SOURCE_OUT/kicad_10.0.9+dfsg-1+stereo3d1+lc1.dsc amd64 sparky-lc-migration:20261020 PUBLISHED_TREE OUT
```

`-B` builds the architecture-dependent packages alone: kicad-demos, kicad-libraries and the kicad-doc-* packages are Debian's, unchanged.
