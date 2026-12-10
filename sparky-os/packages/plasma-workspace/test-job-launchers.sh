#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
# libtaskmanager's tests from the patched tree in /work/source, which build-job-launchers.sh built the packages from
# (Debian builds with BUILD_TESTING=OFF). Run at the end of that job, or alone in a fresh container by test-launchers.sh
# on a finished WORK (STANDALONE=1: the sources and build dependencies are set up again as the job sets them).
# Each test's exit status goes to /work/tests.tsv; the script's own status is tasksmodeltest's, which holds the
# hidden-launcher test.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
if [ "${STANDALONE:-0}" = 1 ]; then
    cp /archive/sparky-stereo-repo.asc /usr/share/keyrings/sparky-stereo-repo.asc
    cp /archive/deb-multimedia-keyring.pgp /usr/share/keyrings/deb-multimedia-keyring.pgp
    printf 'Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /usr/share/keyrings/sparky-stereo-repo.asc\n' >/etc/apt/sources.list.d/sparky.sources
    printf 'Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /usr/share/keyrings/deb-multimedia-keyring.pgp\n' >/etc/apt/sources.list.d/multimedia.sources
    printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' >/etc/apt/preferences.d/edition
    apt-get --error-on=any update >/work/test-apt-update.log 2>&1
    apt-get -y --allow-downgrades --no-install-recommends build-dep /work/source >/work/test-deps.log 2>&1
    id -u builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
fi
# BUILD_TESTING=ON also configures the shell's mock Wayland server, which needs wayland-protocols (not a build dependency)
# and test_moveBug444816 makes two windows, which an X11 tasks model sees only through a window manager's client list
apt-get -y --no-install-recommends install xauth xvfb wayland-protocols openbox >>/work/test-deps.log 2>&1
# dpkg-buildpackage's after-build step unapplies the patches: apply them again and check the three changed places
(cd /work/source && runuser -u builder -- dpkg-source --before-build . >/work/test-patches.log 2>&1)
grep -q launcherProgramMissing /work/source/libtaskmanager/tasksmodel.cpp
grep -q test_hideLaunchersOfMissingPrograms /work/source/libtaskmanager/autotests/tasksmodeltest.cpp
grep -q sparky-stereo-browser.desktop /work/source/kcms/componentchooser/components/componentchooserbrowser.cpp
runuser -u builder -- cmake -S /work/source -B /work/test-build -DBUILD_TESTING=ON -DWITH_X11=ON -DQT_QML_NO_CACHEGEN=ON \
    >/work/test-configure.log 2>&1
runuser -u builder -- cmake --build /work/test-build -j4 --target tasksmodeltest launchertasksmodeltest tasktoolstest \
    >/work/test-build.log 2>&1
cd /work/test-build
: >/work/tests.tsv
# On Qt's offscreen platform TasksModel makes no window model (windowtasksmodel.cpp asks for X11 or Wayland), so no
# launcher row reaches it and upstream's own tests fail with the original model too (measured 2026-12-10); they run on
# Xvfb with openbox as the window manager (without one, test_moveBug444816 fails on the original model as well)
for t in tasksmodeltest launchertasksmodeltest tasktoolstest; do
    set +e
    runuser -u builder -- env QT_QPA_PLATFORM=xcb xvfb-run -a -s '-screen 0 1280x1024x24' \
        sh -c 'openbox >/dev/null 2>&1 & sleep 2; exec "$0"' "bin/$t" >"/work/$t.log" 2>&1
    printf '%s\t%s\n' "$t" "$?" >>/work/tests.tsv
    set -e
done
cat /work/tests.tsv
grep -qx $'tasksmodeltest\t0' /work/tests.tsv
