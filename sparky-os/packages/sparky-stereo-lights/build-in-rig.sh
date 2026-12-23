#!/bin/bash
# A core limit of exactly 1 suppresses the piped core helper; a zero limit does not.
# build-in-rig.sh IMAGE WORK: configure, build, test and install (DESTDIR) the Lights entry in a throwaway container of the rig image
# (the edition's Qt, KDE Frameworks and Plasma), as the calling user, network off. WORK gets build/, install/ and the logs.
# The catalogues are made first from tools/make-po.py, and the template extracted from the sources is checked against them.
# Env: DOCKER_HOST, CONTAINER_IDS (a file the container's ID is added to before it is removed).
set -euo pipefail
IMAGE=${1:?rig image}; WORK=${2:?work folder}
: "${CONTAINER_IDS:?a file to record the container ID in}"
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$WORK"
python3 -I "$HERE/tools/make-po.py" "$HERE/po"
c=tray602-build-$$
docker create --pull=never --name "$c" --ulimit core=1 --cpus 4 --network none --user "$(id -u):$(id -g)" -e HOME="$WORK" \
	--mount "type=bind,src=$HERE,dst=/srcl,readonly" --mount "type=bind,src=$WORK,dst=$WORK" "$IMAGE" bash -c "
set -e
rm -rf '$WORK/build' '$WORK/install'
cd /srcl && xgettext --from-code=UTF-8 -C --kde -ci18n -ki18n:1 -ki18nc:1c,2 -ki18np:1,2 -ki18ncp:1c,2,3 -kI18N_NOOP:1 \
	-ki18nd:2 -ki18ndc:2c,3 -ki18ndp:2,3 -o '$WORK/plasma_applet_org.sparky.stereo.lights.pot' src/*.cpp src/qml/*.qml applets/*/qml/*.qml
# every string of the QML is in the one catalogue: a call without the domain would look in the applet's own (none)
if grep -n -E '\bi18n[cp]?\(' src/qml/*.qml applets/*/qml/*.qml; then echo 'QML string without the domain'; exit 1; fi
python3 /srcl/tools/make-po.py --check /srcl/po '$WORK/plasma_applet_org.sparky.stereo.lights.pot'
cmake -S /srcl -B '$WORK/build' -G Ninja -DCMAKE_INSTALL_PREFIX=/usr -DBUILD_TESTING=ON > '$WORK/cmake.log' 2>&1 || { tail -30 '$WORK/cmake.log'; exit 1; }
ninja -C '$WORK/build' -j4 > '$WORK/ninja.log' 2>&1 || { grep -E 'error|FAILED' -A3 '$WORK/ninja.log' | head -40; exit 1; }
grep -c -i 'warning' '$WORK/ninja.log' | sed 's/^/compiler warnings: /'
QT_QPA_PLATFORM=offscreen ctest --test-dir '$WORK/build' --output-on-failure
DESTDIR='$WORK/install' ninja -C '$WORK/build' install > '$WORK/install.log'
find '$WORK/install' -type f | sed 's#^$WORK/install##' | sort > '$WORK/files.txt'
wc -l < '$WORK/files.txt' | sed 's/^/installed files: /'" > /dev/null
docker inspect -f '{{.Id}}' "$c" >> "$CONTAINER_IDS"
status=0; docker start -a "$c" || status=$?
docker rm -f "$c" > /dev/null
exit "$status"
