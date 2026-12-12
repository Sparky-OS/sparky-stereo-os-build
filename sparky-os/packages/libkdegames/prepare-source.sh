#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Run in the build container with Debian's original source closure.
set -euo pipefail
pkg=${1:?source name}
inputs=${2:?Debian inputs}
work=${3:?empty work directory}
toolkit=$(cd "$(dirname "$0")/../.." && pwd)
: "${SOURCE_DATE_EPOCH:?set from recipe commit}"
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
epoch=4:
case "$pkg" in
  libkdegames) base=26.08.3-1; revision=7; sha=eee4a75b022d38a805005319ec5fc4a709162608dbabba85b7d8e7061fd00eff ;;
  kmines) base=26.08.2-1; revision=1; sha=19ccb9e31a7a65120c3da73f0ec27a6eb3411ee724b59a95f8938da6187efa44 ;;
  kdiamond) base=26.08.2-1; revision=1; sha=3c99ecba6f31600562fadb3e0db1f9ffc374ef7ee234f8470c4c5575364be5a1 ;;
  klickety) base=26.08.3-1; revision=1; sha=cbf99e216a7d73316d37a911e4ce3173cb161268fc0e12dd30ebae15a3f47d8d ;;
  katomic) base=26.08.3-1; revision=1; sha=53beec6197d415646d5a495fa2a657c5954551122ca116edacdd75a901d5497b ;;
  klines) base=26.08.3-1; revision=1; sha=7b7343b228046232ebf3a2f6b9faa57605f8c68a94a8b98b1566f447530b4413 ;;
  killbots) base=26.08.3-1; revision=1; sha=6792701f135b8b68691b4feec12d43d47863860fa56b40d00310fc5851204737 ;;
  kapman) base=26.08.3-1; revision=1; sha=22edd28bd7b0865579002f4fc8908a04a093da1596e8367bb401134e26b299d3 ;;
  bovo) base=26.08.3-1; revision=1; sha=8a6565ef80d2f32afd8c28f330a5972b3565dc60297f250882600069bda25be3 ;;
  skladnik) epoch=''; base=26.08.3-1; revision=1; sha=a20eba107fddbe7154ec879d4b8ec1b9231f73b80a08cc479e5eeb815899f75b ;;
  kgoldrunner) base=26.08.2-1; revision=1; sha=4924fc92017a14e4e4641f799bfb5156ed51d175952e2d0386dbe4c2c0c08096 ;;
  granatier) base=26.08.2-1; revision=1; sha=ffe5758ac6ab9a385705bc518f663daa28233acc48eb1f5fac45a64863620437 ;;
  ksquares) base=26.08.3-1; revision=1; sha=debce723aa11dc18eac14f2e5d4df73cb5450bada595cd42da51065fe3bdabe0 ;;
  kblocks) base=26.08.3-1; revision=1; sha=7d50d1f850b6f4edf09a96a4652318bcd1e21c29026134abb7f685177d2a9c26 ;;
  kbounce) base=26.08.3-1; revision=1; sha=0e5a44cf4cee0901a151a8119335f293b1bf2b095df884e119a471422cd9317b ;;
  kollision) base=26.08.3-1; revision=1; sha=60a5cd0b472e7f54a61aef4b195e4f2be07f640255855fdc901d8f343a76d829 ;;
  kspaceduel) base=26.08.3-1; revision=1; sha=0e05f33338243d1a2eb49aefa538e6c1e54d51ea6a418cb8c6a27fb3dc268cf9 ;;
  picmi) base=26.08.2-1; revision=1; sha=3c7f5859a911a81f75d828581731a16687b9f79218cb4c75fab6d1b62e662661 ;;
  bomber) base=26.08.3-1; revision=1; sha=7d76325de58f78f52cb80395ac05ce187a8b8e4d06fddf2b1ce999be790ec413 ;;
  ktuberling) base=26.08.3-1; revision=1; sha=d99dd7985e8e2452831889cf0b1e689480ef8a7f2f8e14f75e00cd75a4cbeec2 ;;
  kigo) base=26.08.2-1; revision=1; sha=41b5f2fd4011daa076888140454e5d4ac2daaeec162fea9855c13777b2b08760 ;;
  konquest) base=26.08.3-1; revision=1; sha=b82de584cc0d69b7741034d0ac5f5f3862aa42651699bf597ecd4406b67e2fac ;;
  kfourinline) base=26.08.2-1; revision=1; sha=1fb7d616fc544db62ae6235eef96f8b8c17df711beb72b4fa9a57a1c837f59db ;;
  kolf) base=26.08.3-1; revision=1; sha=39e4634f6f5ba716e046e4898e31b4360c65dfaded35d4d74bdcdccff014c92a ;;
  *) echo "Unknown source $pkg" >&2; exit 2 ;;
esac
dsc="$inputs/${pkg}_$base.dsc"
printf '%s  %s\n' "$sha" "$dsc" | sha256sum -c
mkdir -p "$work"
cd "$work"
cp "$inputs/${pkg}_${base%-*}".orig.tar.xz{,.asc} .
dpkg-source --skip-patches -x "$dsc" source
cd source
mkdir -p debian/patches
for patch in "$toolkit/packages/$pkg/patches/"*.patch; do
    cp "$patch" debian/patches/
    basename "$patch" >> debian/patches/series
done
if [[ $pkg == libkdegames ]]; then
    cp "$toolkit/translations/libkdegames-board.po.patch" debian/patches/
    echo libkdegames-board.po.patch >> debian/patches/series
    cat "$toolkit/packages/libkdegames/packaging/stereo.symbols" >> debian/libkdegames6-6.symbols
    python3 - <<'PY'
from pathlib import Path
control = Path("debian/control")
data = control.read_text()
pivot = "               gettext,"
assert data.count(pivot) == 1
control.write_text(data.replace(pivot, pivot + """
               libkscreen-dev (>= 4:6.7.4-1+stereo3d12+lc1),
               libstereo-declare-dev (>= 1.12.2),
               libwayland-bin,
               libwayland-dev,
               pkgconf,
               qt6-base-private-dev,
               wayland-protocols,"""))
PY
else
    # Some of these single-binary packages already declare their substvars.
    if grep -q '^Depends: ' debian/control; then
        sed -i 's/^Depends: /Depends: kscreen, libkf6kcmutils-bin, /' debian/control
    else
        grep -Eq '^Recommends: (gnugo, )?khelpcenter,$' debian/control
        sed -i '/^Recommends: /i Depends: kscreen, libkf6kcmutils-bin,' debian/control
    fi
    case "$pkg" in
        katomic|klines|killbots|kapman|bovo|skladnik) abi=4 ;;
        kgoldrunner|granatier|ksquares|kblocks|kbounce|kollision|kspaceduel|picmi) abi=5 ;;
        bomber) abi=6 ;;
        ktuberling) abi=6 ;;
        kigo) abi=6 ;;
        konquest) abi=6 ;;
        kfourinline) abi=6 ;;
        kolf) abi=7 ;;
        *) abi=3 ;;
    esac
    python3 - "$abi" <<'PYABI'
from pathlib import Path
import sys
control = Path("debian/control")
data = control.read_text()
old, = [s for s in ("libkdegames6-dev (>= 4:6.0.0~)", "libkdegames6-dev (>= 4:24.08.2~)") if s in data]
control.write_text(data.replace(old, f"libkdegames6-dev (>= 4:26.08.3-1+stereo3d{sys.argv[1]}+lc1)"))
PYABI
fi
PYTHONPATH="$toolkit" python3 -m lean.debian_prepare . "${epoch}$base+stereo3d$revision+lc1" --toolkit "$toolkit"
dpkg-source --before-build .
if [[ $pkg == libkdegames ]]; then
    for lang in de es fr ja ko pl pt_BR zh_CN zh_TW; do
        msgfmt --check "po/$lang/libkdegames6.po" -o /dev/null
    done
fi
python3 "$toolkit/repo/reproducible.py" normalize-tree "$SOURCE_DATE_EPOCH" .
dpkg-buildpackage -S -d -nc -us -uc -sa
