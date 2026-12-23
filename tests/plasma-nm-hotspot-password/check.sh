#!/bin/bash
# Row 1016, continuation 7: plasma-nm's hotspot password as the network applet and the settings dialog see it, through
# the real libplasmanm_editor of a plasma-nm package, on fresh accounts (two processes on one session bus, hashes only).
# usage: check.sh PLASMA_NM_DEB [RUNS]   (DOCKER_HOST set; images: a Qt 6 build image and a KDE runtime image)
# Red: plasma-nm 4:6.7.4-2+stereo3d4+lc1 (two passwords in A, B and C). Green: +stereo3d5 (one password everywhere).
set -euo pipefail
deb=$(readlink -f "${1:?the plasma-nm package}"); runs=${2:-5}
here=$(cd "$(dirname "$0")" && pwd)
BUILD_IMAGE=${BUILD_IMAGE:?an image with g++ and qt6-base-dev}; RUN_IMAGE=${RUN_IMAGE:?an image with plasma-nm installed and dbus}
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
dpkg-deb -x "$deb" "$w/x"; mkdir -p "$w/bin"
lib=$w/x/usr/lib/x86_64-linux-gnu
docker run --pull=never --rm --ulimit core=1 --cpus 2 --network none --user "$(id -u):$(id -g)" -v "$here":/src:ro -v "$lib":/lib-under-test:ro \
	-v "$w/bin":/out "$BUILD_IMAGE" sh -c 'g++ -std=c++20 -fPIC -O1 /src/probe.cpp $(pkg-config --cflags --libs Qt6Core) -L/lib-under-test -lplasmanm_editor -Wl,--allow-shlib-undefined -o /out/probe'
for n in $(seq 1 "$runs"); do
	docker run --pull=never --rm --ulimit core=1 --cpus 1 --network none -v "$w/bin":/probe:ro -v "$here":/src:ro -v "$lib":/lib-under-test:ro "$RUN_IMAGE" \
		dbus-run-session -- bash /src/run.sh /lib-under-test 2>/dev/null >"$w/run$n.txt"
	python3 -I "$here/judge.py" "$w/run$n.txt" | sed "s/^/run $n: /"
done
