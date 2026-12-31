# flightgear

FlightGear 1:2024.1.8+dfsg-1+stereo3d1+lc1: Debian unstable's own source (testing has had none since its data package was removed over font licences, Debian bug 1146394) with the edition's stereo series.

The scene is drawn once per eye into the quad buffer that the edition's Mesa packs and declares as full side by side; the 3D view dialog has Enable 3D, the render resolution per eye and Display Settings.

- `patches/`: 0012 to 0016 the stereo visual, the overlay per eye, the desktop's private eye buffers, the input of a split window and the resize; 0017 the osgXR context; 0018 and 0022 to 0028 the edition's output policy and its dialog; 0019 to 0021 the compositor passes and eye masks.
- `files/`: the depth defaults per view (`sparky-stereo.nas`), the dialog (`stereo-managed.xml`) and the sentences (`stereo.xml`).
- `prepare.py`: Debian's packaging: SimGear pinned to the edition's exact version (a static library), osgXR's headset output, the data installer.

## Build

After `packages/simgear-stereo`. Until they are published, its packages and the data installer's are given as siblings; only `libsimgear-dev` is installed for the build, because installing the data installer downloads the data (1.75 GiB); the link gate reads the installer's package without running it.

```sh
packages/debian-successor/make-source.sh packages/flightgear DEBIAN_SOURCE_DIR SOURCE_OUT
SPARKY_LC_SIBLINGS_DIR=SIMGEAR_AND_DATA_INSTALLER_DEBS SPARKY_LC_INSTALL_SIBLINGS=libsimgear-dev SPARKY_DEB_BUILD_OPTIONS=nocheck SPARKY_DEB_BUILD_PROFILES=nocheck \
	SPARKY_LC_ARCHIVE_DIR=GATE SPARKY_LC_PREVIOUS_DIR=PUBLISHED_DEBS release/build-from-lc-dsc.sh SOURCE_OUT/*.dsc amd64 IMAGE PUBLISHED_TREE OUT
```

`nocheck`: Debian's test run needs the data packages, which the edition fetches at install time.
