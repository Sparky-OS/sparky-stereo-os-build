# libsdl3

libsdl3 3.4.22+ds2-1+stereo3d1+lc1: Debian testing's own source with the edition's EGL stereo windows and four patches for the Linux joystick, for amd64 and i386.

- `stereo3d-egl-multiview-window.patch` (ours): `SDL_GL_STEREO` with EGL, which is SDL's OpenGL route on Wayland.
- `prepare.py`: `libsdl3-0` Breaks the KWin and the Mesa that still map the two views of a stereo window with a viewport of their own.
- `0001`, `0002`: the two commits of SDL pull request 14758 (Tomasz Pakuła): the kernel's `EV_BTN` event. SDL 3.4.22 does not have them.
- `0003`, `0004` (ours): the real `EVIOCGBTNCNT` number, and a log line when buttons can be missing.

Proof of the joystick patches: skill gamecontroller, references/ev-btn.md.
Build: as [glib2.0's](../glib2.0/README.md), with this folder and `SPARKY_DEB_BUILD_OPTIONS=nocheck`.
