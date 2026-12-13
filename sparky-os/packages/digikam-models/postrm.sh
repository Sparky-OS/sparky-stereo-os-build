#!/bin/sh
# Created by Daniel Ramos (Capitain Jack) 2026/12/12
# Copyright 2026 under the GNU GPL3 License
#
# Removing the package removes the model files it downloaded (they are data, not settings) and the problem it kept.
# model-profilectl removes only the files its receipt names for this package, never a file another package's receipt
# names, and refuses a symbolic link on the way.
set -eu
case "${1:-}" in
remove|purge) ;;
*) exit 0 ;;
esac
PKG=${DPKG_MAINTSCRIPT_PACKAGE:?}
CTL=/usr/lib/sparky-stereo-apt/model-profilectl
# model-profilectl says a failure itself, in the person's language; apt removes this package before sparky-stereo-apt
# (a Depends), so the program is there
if [ -x "$CTL" ]; then
	"$CTL" purge "$PKG" || true
fi
if command -v sparky-stereo-problems >/dev/null 2>&1; then
	sparky-stereo-problems clear "$PKG" download >/dev/null 2>&1 || true
fi
exit 0
