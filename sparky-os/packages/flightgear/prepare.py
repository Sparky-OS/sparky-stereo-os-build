#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: the changes FlightGear's stereo pair needs in Debian's packaging, and the edition's data files (files/).
Each replaces one exact text; a packaging that no longer has it stops the recipe."""
from pathlib import Path
import shutil
import sys

debian = Path(sys.argv[1]) / 'debian'
here = Path(__file__).resolve().parent


def replace(name, old, new):
    text = (debian / name).read_text()
    if text.count(old) != 1:
        sys.exit(f'debian/{name} has {text.count(old)} times, not once: {old!r}')
    (debian / name).write_text(text.replace(old, new))


# SimGear is a static library with C++ headers: this FlightGear is built from the edition's SimGear of the same release
replace('control', ' libsimgear-dev (<= 1:2024.1.999),\n libsimgear-dev (>= 1:2024.1.8~),\n',
        ' libsimgear-dev (= 1:2024.1.8+dfsg-1+stereo3d1+lc1),\n')
# the OpenSceneGraph whose stereo visual, eye buffers and draw order the patches use
replace('control', ' libopenscenegraph-dev,\n', ' libopenscenegraph-dev (>= 3.6.5+dfsg1-11+stereo3d3),\n')
# headset output through the osgXR FlightGear bundles
replace('control', ' libopenal-dev,\n', ' libopenal-dev,\n libopenxr-dev,\n')
replace('rules', '\t-DENABLE_QT=ON \\\n', '\t-DENABLE_QT=ON \\\n\t-DENABLE_VR=ON \\\n\t-DSYSTEM_OSGXR=OFF \\\n')
# the data release of the same version, fetched and checked at install time
replace('control', ' flightgear-data-all (>= 1:2024.1.8~),\n',
        ' libopenscenegraph161 (>= 3.6.5+dfsg1-11+stereo3d3),\n flightgear-data-installer (>= 2024.1.8-1),\n')
# the depth defaults per view, the 3D view dialog and its sentences
for name in ('sparky-stereo.nas', 'stereo-managed.xml', 'stereo.xml'):
    shutil.copyfile(here / 'files' / name, debian / name)
with (debian / 'install').open('a') as stream:
    stream.write('debian/sparky-stereo.nas    usr/share/games/flightgear/Nasal\n'
                 'debian/stereo.xml           usr/share/games/flightgear/Translations\n'
                 'debian/stereo-managed.xml   usr/share/games/flightgear/gui\n')
with (debian / 'copyright').open('a') as stream:
    stream.write('''
Files: 3rdparty/osgXR/*
Copyright: 2021, 2022, 2024 James Hogan
License: LGPL-2.1-only
 The bundled osgXR sources identify LGPL-2.1-only in their SPDX headers.
 The complete licence is in /usr/share/common-licenses/LGPL-2.1.

Files: 3rdparty/osgXR/src/projection.cpp
Copyright: 2019-2021 Collabora, Ltd.
           2017 The Khronos Group Inc.
           2016 Oculus VR, LLC.
License: Apache-2.0
 The source identifies Apache-2.0 and its adaptation chain.
 The complete licence is in /usr/share/common-licenses/Apache-2.0.
''')
