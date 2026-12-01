#!/bin/bash
# What the build guest runs (buildguest-init.sh starts /tools/build-in-container.sh) for dh-lean-in-guest.sh (row 1012):
# the work folder from the src share copied onto the guest's own disk, then the same steps as build-dh-lean.sh's
# container (sparky-os/release/build-dh-lean-inner.sh, from the toolkit share), then the unpacked trees removed, so
# that what goes back to the host is out/ and the logs.
set -uo pipefail
cp -a /src/. /work/ || exit 1
bash /toolkit/release/build-dh-lean-inner.sh
st=$?
rm -rf /work/lean-source "/work/${SRC:?}" ${REAL_DIR:+"/work/$REAL_DIR"}
exit "$st"
