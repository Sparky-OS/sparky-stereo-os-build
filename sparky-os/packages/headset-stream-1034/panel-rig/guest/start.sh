#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
: "${WORK:?fresh workspace}" "${GUEST_IMAGE:?API 28 image}" "${CONFIG:?API 28 config}" "${OLD_APK:?13510}" "${NEW_APK:?13517}" "${RUNNER:?runtime wrapper}"
export RIG_SCRIPTS=$(cd "$(dirname "$0")" && pwd)
umask 077
mkdir "$WORK"
cp "$NEW_APK" "$WORK/13517.apk"
deadline=2400 bash "$RUNNER" emu --network none --device /dev/kvm --group-add "$(stat -c %g /dev/kvm)" --user "$(id -u):$(id -g)" -e HOME=/work/home \
    -v "$WORK:/work" -v "$CONFIG:/config.ini:ro" -v "$OLD_APK:/13510.apk:ro" "$GUEST_IMAGE" bash /scripts/emu6.sh
