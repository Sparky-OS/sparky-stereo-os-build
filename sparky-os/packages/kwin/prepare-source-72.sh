#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# kwin 4:6.7.4-2+stereo3d72: the one successor of the staged +71 (rows 1001 and 1092), for rows 1098 and 1097.
# Row 1098: every screencast of +70 and +71 gets about 55 of 60 pictures a second (measured by row 1034: KWin's pacer counts a
# frame interval from the time the last frame finished being sent, exact to the nanosecond since the edition's patch
# "screencast: render native panel eyes and preserve fractional refresh"). Upstream's 3fad2bbc (fililip s., BUG 524129, merge
# request 9736, KWin master and Plasma/6.8) counts from a deadline instead; screencast-pacing/ carries it, adapted to the
# edition's nanosecond interval (its header says how), after the upstream commit it follows, cf504925 (David Weber, "Timestamp
# frames at capture time"): with the deadline alone a frame recorded before the output presented it kept the previous
# presentation's time and KPipeWire dropped it as a duplicate.
# Row 1097: kwin-dev Depends on extra-cmake-modules and libdrm-dev, which KWinConfig.cmake finds (the same versions as the
# source's Build-Depends); KWinConfig.cmake finds Qt6Widgets and Qt6DBus, which KWin::kwin links (dev-config/); and
# stereo-capture.patch gets its DEP-3 header (dev-config/stereo-capture.dep3), its diff unchanged (checked below).
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
input=$(realpath -e "${1:?the staged +71 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kwin_6.7.4-2+stereo3d71+lc1.dsc"
printf '%s  %s\n' 7a30f6ede3c9063a76baeb3b251eb6274a95c14a08a079ea9e553f8e92d6afce "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-72.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
stamps=r1098-0000-screencast-timestamp-frames-at-capture-time.patch
pacing=r1098-0001-plugins-screencast-make-screencasts-smoother.patch
config=r1097-0001-cmake-find-Qt6Widgets-and-Qt6DBus-for-KWin-kwin.patch
for name in "$stamps" "$pacing" "$config"; do
    grep -qx "$name" "$work/base/debian/patches/series" && { echo "+71 already carries $name" >&2; exit 1; }
done
grep -q '^Description:' "$work/base/debian/patches/stereo-capture.patch" && { echo "+71's stereo-capture.patch already has a description" >&2; exit 1; }
overlay="$work/overlay"
mkdir -p "$overlay/patches"
# kwin-dev: the two packages KWinConfig.cmake finds and nothing installs, at the versions the source builds with
python3 - "$work/base/debian/control" "$overlay/control" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
stanzas = text.split('\n\n')
done = 0
for i, s in enumerate(stanzas):
    if not re.match(r'Package: kwin-dev\n', s):
        continue
    old = 'Depends: kwin-common (= ${binary:Version}),\n         libepoxy-dev (>= 1.3),\n'
    new = ('Depends: extra-cmake-modules (>= 6.26.0~),\n         kwin-common (= ${binary:Version}),\n'
           '         libdrm-dev (>= 2.4.118~),\n         libepoxy-dev (>= 1.3),\n')
    assert s.count(old) == 1, 'kwin-dev Depends changed'
    stanzas[i] = s.replace(old, new)
    done += 1
assert done == 1
for dep in ('extra-cmake-modules (>= 6.26.0~)', 'libdrm-dev (>= 2.4.118~)'):
    assert re.search(r'^Build-Depends:(.|\n )*' + re.escape(dep), stanzas[0], re.M), dep + ' is not a Build-Depends of this version'
open(sys.argv[2], 'w').write('\n\n'.join(stanzas))
PY
cat "$here/dev-config/stereo-capture.dep3" "$work/base/debian/patches/stereo-capture.patch" > "$overlay/patches/stereo-capture.patch"
cmp <(tail -n +"$(( $(wc -l < "$here/dev-config/stereo-capture.dep3") + 1 ))" "$overlay/patches/stereo-capture.patch") "$work/base/debian/patches/stereo-capture.patch"
cp "$here/screencast-pacing/$stamps" "$here/screencast-pacing/$pacing" "$here/dev-config/$config" "$overlay/patches/"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
printf '%s\n' "$config" "$stamps" "$pacing" >> "$overlay/patches/series"
# the provenance list names our own patches only; cf504925 and 3fad2bbc stay their authors' (Origin: backport)
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
printf '%s\n' "debian/patches/$config" >> "$overlay/sparky-provenance-files"
[ "$(tail -n 1 "$overlay/patches/series")" = "$pacing" ]
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d72 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'Screencasts are paced from a deadline instead of from the time the last frame finished being sent, and each frame carries the time it was captured, so a 60 Hz screencast gets every refresh: upstream cf504925 by David Weber and 3fad2bbc by fililip s. (BUG 524129), adapted to the nanosecond interval of +70 (row 1098).' \
    --item 'kwin-dev Depends on extra-cmake-modules and libdrm-dev, and KWinConfig.cmake finds Qt6Widgets and Qt6DBus, so a program that finds only KWin configures (row 1097); stereo-capture.patch has its DEP-3 header.' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then
        cp "$input/$archive" "$out/"
    fi
done
