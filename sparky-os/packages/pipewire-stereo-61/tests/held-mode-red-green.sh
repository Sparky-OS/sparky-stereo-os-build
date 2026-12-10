#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# Red and green for patch 0004 (the V4L2 source offers the mode the device holds first): the first format each plugin offers a
# client that lists none, on a user-space camera (fake-v4l2.c) holding MJPG 1920x1080 at 15, then YUYV 1280x720 at 10.
# Red: a plugin without the patch offers the driver's first mode, YUYV 640x480 at 30, in both cases.
# Green: a plugin with it offers the held mode at the held rate.
# Usage: held-mode-red-green.sh STOCK_PLUGIN PATCHED_PLUGIN WORK   (in a container with gcc and libspa-0.2-dev; never on a desktop)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
STOCK=$(readlink -f "${1:?the libspa-v4l2.so without patch 0004}")
PATCHED=$(readlink -f "${2:?the libspa-v4l2.so with patch 0004}")
WORK=$(mkdir -p "${3:?a work folder}" && cd "$3" && pwd)
cc -shared -fPIC -Wall -Werror -o "$WORK/fake-v4l2.so" "$HERE/fake-v4l2.c" -ldl
# shellcheck disable=SC2046
cc -Wall -Werror -o "$WORK/held-mode-first" "$HERE/held-mode-first.c" $(pkg-config --cflags libspa-0.2) -ldl
failed=0
check() { # check NAME PLUGIN HELD EXPECTED
	local got
	got=$(FAKE_V4L2_HELD=$3 LD_PRELOAD="$WORK/fake-v4l2.so" "$WORK/held-mode-first" "$2" 2>"$WORK/$1-$3.err") || got="error $?"
	if [ "$got" = "$4" ]; then
		echo "PASS $1 held $3: offers $got first"
	else
		echo "FAIL $1 held $3: offers [$got] first, expected [$4]"
		failed=1
	fi
}
check stock "$STOCK" mjpg "YUYV 640x480 30"
check stock "$STOCK" yuyv "YUYV 640x480 30"
check patched "$PATCHED" mjpg "MJPG 1920x1080 15"
check patched "$PATCHED" yuyv "YUYV 1280x720 10"
exit $failed
