# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# The one place this recipe's versions are written; build.sh, build-amd64.sh and build-i386.sh source it.
# When Debian testing moves PipeWire: DEBIAN_VERSION here, source.sha256 from the verified new source, then each patch
# read against what upstream changed under it (README.md, "When Debian moves PipeWire").
DEBIAN_VERSION=1.6.12-1
# +stereo3d14 and +stereo3d15 are the published source rebuilt with one changelog entry, against libcamera 0.8
# (make-source-14.sh) and ONNX Runtime 1.32 (make-source-15.sh): the next generation this recipe builds of its own
# is +stereo3d16.
OUR_REVISION=stereo3d13
UPSTREAM_VERSION=${DEBIAN_VERSION%-*}
VERSION=$DEBIAN_VERSION+$OUR_REVISION
LC_VERSION=$VERSION+lc1
