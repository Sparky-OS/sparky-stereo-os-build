# libadlmidi

libadlmidi 1.6.2.1+stereo3d2+dfsg-2+lc1, amd64: Debian's own package (1.6.2.1+dfsg-2, Fabian Greffrath) with what the edition's earlier build had and Debian's leaves out: the Opal, Java OPL3, ESFMu and MAME OPL2 cores (`patches/restore-emulator-cores.patch`) and the zita resampler (`prepare.py`).

The edition's build had no embedded bank; Debian's embeds the banks its review accepted (`Files-Excluded` names the ones it refused), so `adl_setBank()` works without a file.
A bank file plays at the level of the earlier build: the file names its volume model. The new default model reaches only a bank a program builds through the API without naming a model.

The version: `1.6.2.1+dfsg` sorts below `1.6.2.1+stereo3d1`, so the upstream part is our own over Debian's unchanged tarball, and it returns to Debian's form with the next upstream release.

Build: as [glib2.0's](../../glib2.0/README.md), with this folder.
