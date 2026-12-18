#!/bin/bash
# Created by Paweł "pavroo" Pijanowski and Daniel Ramos (Capitain Jack) 2026/10/03
# Copyright 2026 under the GNU GPL3 License
# Last update 2026/12/18 (0.1.57)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:?Set OUT to the workspace output directory}
VERSION=0.1.58+lc1
PACKAGE=sparky-stereo-hardware
mkdir -p "$OUT"
W=$(mktemp -d "$OUT/.sparky-stereo-hardware.XXXXXX")
trap 'rm -rf "$W"' EXIT
RECIPE=$HERE
COPY="$RECIPE/../../../tools/copy-recipe.py"
python3 "$COPY" "$RECIPE" "$W/authoring"
mkdir -p "$W/authoring/build-tools"
cp "$COPY" "$W/authoring/build-tools/"
# The payload's lib/* and lang/* globs must use the same bounded inputs.
HERE=$W/authoring
D=$W/sparky-stereo-hardware
mkdir -p "$D/DEBIAN" "$D/usr/share/doc/sparky-stereo-hardware"
install -m644 "$HERE/copyright" "$D/usr/share/doc/sparky-stereo-hardware/copyright"
source "$HERE/payload.sh"
SIZE=$(du -sk --exclude=DEBIAN "$D" | cut -f1)
cat >"$D/DEBIAN/control" <<EOF
Package: sparky-stereo-hardware
Version: $VERSION
Architecture: all
Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>
Installed-Size: $SIZE
Depends: sparky-stereo-problems (>= 0.2.5), libkf6config-bin, apt, bash, ca-certificates, coreutils, curl, grep, isenkram-cli, kmod, laptop-detect, libkscreen-bin, libnotify-bin, libpcsclite1, lm-sensors, pciutils, pcscd, plasma-keyboard (>= 6.7.4-2+stereo3d1), power-profiles-daemon (>= 0.30), python3, sed, sparky-remsu, sparky-xterm, udev, usbutils, util-linux, yad
Recommends: sparky-aptus-stereo-appcenter (>= 0.1.29), sparky-stereo-cuda-repo
Breaks: sparky-aptus-stereo-appcenter (<< 0.1.29)
Section: System
Priority: optional
Homepage: https://sparkylinux.org
Bugs: https://github.com/Sparky-OS/sparky-stereo-os/issues
Description: Detect and configure matched hardware for Sparky Stereo OS
  Hardware support selected by sparky-stereo-hardware after detection.
  APT preferences for the GPU vendors' repositories: their compute stacks
  (CUDA, ROCm) update, the display driver and graphics stay the edition's.
  The system default for OpenGL stereo, from the card the desktop runs on.
  The system's PKCS#11 library, chosen from the tokens and readers connected
  and the libraries installed, for pkcs11-daemon and p11-kit.
EOF
printf '%s\n' /etc/apt/preferences.d/sparky-stereo-gpu-nvidia /etc/apt/preferences.d/sparky-stereo-gpu-amd \
	/etc/xdg/autostart/sparky-stereo-live-gpu.desktop /etc/xdg/autostart/sparky-stereo-openrgb.desktop /etc/xdg/plasma-workspace/env/sparky-stereo-primary-gpu.sh \
	/etc/xdg/plasma-workspace/env/sparky-stereo-opengl.sh /etc/xdg/plasma-workspace/env/sparky-stereo-tablet-mode.sh\
	/etc/dpkg/dpkg.cfg.d/sparky-stereo-hardware /etc/default/grub.d/zz-sparky-stereo-known-machines.cfg >"$D/DEBIAN/conffiles"
# the OpenGL stereo default: written at install, at boot (the service) and by udev on GPU changes
install -m755 "$HERE/debian-scripts/postinst" "$HERE/debian-scripts/postrm" "$HERE/debian-scripts/prerm" "$D/DEBIAN/"
# the initramfs carries the live session's NVIDIA choice
cat >"$D/DEBIAN/triggers" <<'EOF'
activate-noawait update-initramfs
interest-noawait /usr/lib/firmware/regulatory.db-upstream
interest-noawait /usr/lib/firmware/regulatory.db.p7s-upstream
EOF
(cd "$D" && find usr -type f -print0 | sort -z | xargs -0 md5sum >DEBIAN/md5sums)
PYTHONPATH="$RECIPE/../..${PYTHONPATH:+:$PYTHONPATH}" python3 -m lean.standalone "$D" "$OUT" --authoring "$HERE" --build-dependency sparky-stereo-problems --build-dependency acpica-tools
