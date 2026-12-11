#!/bin/bash
# A package whose builds moved between Architecture: all and a native architecture (row 1159: plasma-wallpaper-stereo-image
# 0.1.1-2 all, 0.1.1-8 amd64): publish-tree's selection keeps only the newer side, so the tree offers one version of the name
# and the link gate's siblings hold one identity per package. Runs the exact selection phase of publish-tree.sh on fixture
# packages. Usage: run.sh [PUBLISH_TREE]   (default: ../../publish-tree.sh; give main's copy for the red run)
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
tree=$(realpath "${1:-$repo/publish-tree.sh}")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/input" "$work/sources"
deb() {
    local name=$1 version=$2 arch=$3 dir
    dir=$(mktemp -d "$work/pkg.XXXX")
    mkdir -p "$dir/DEBIAN"
    printf 'Package: %s\nVersion: %s\nArchitecture: %s\nMaintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>\nDescription: selection fixture\n' \
        "$name" "$version" "$arch" >"$dir/DEBIAN/control"
    dpkg-deb --root-owner-group --build "$dir" "$work/input/${name}_${version}_${arch}.deb" >/dev/null
}
deb moved-to-native 0.1.1-2 all       # the published Architecture: all build
deb moved-to-native 0.1.1-8 amd64     # its successor with a compiled plugin
deb moved-to-all 2.0-1 amd64
deb moved-to-all 3.0-1 all
deb two-natives 1.0-2 amd64           # an older arm64 build is not this rule's business
deb two-natives 1.0-1 arm64
deb plain 1.0-1 all
deb plain 0.9-1 all
sed -n "/^import hashlib, os, re, sys, subprocess$/,/^PY$/p" "$tree" | sed '$d' >"$work/choose.py"
grep -q '^from install_download_cohort import ' "$work/choose.py"
export PYTHONPATH="$repo:$repo/../packages/sparky-stereo-apt/install-downloads" PYTHONDONTWRITEBYTECODE=1 SOURCES_DIR="$work/sources"
python3 "$work/choose.py" "$work/input" "$work/selection.tsv" "$work/leftout.txt"
selected() { awk -F'\t' '{print $3" "$4" "$5}' "$work/selection.tsv" | sort; }
fail=0
expect() { if selected | grep -qxF "$1"; then echo "ok   selected: $1"; else echo "FAIL not selected: $1"; fail=1; fi; }
refuse() { if selected | grep -qxF "$1"; then echo "FAIL selected: $1"; fail=1; else echo "ok   left out: $1"; fi; }
expect 'moved-to-native 0.1.1-8 amd64'
refuse 'moved-to-native 0.1.1-2 all'
expect 'moved-to-all 3.0-1 all'
refuse 'moved-to-all 2.0-1 amd64'
expect 'two-natives 1.0-2 amd64'
expect 'two-natives 1.0-1 arm64'
expect 'plain 1.0-1 all'
refuse 'plain 0.9-1 all'
grep -qxF 'moved-to-native:all (0.1.1-2) left out: the package is built for amd64 at 0.1.1-8 now' "$work/leftout.txt" || { echo 'FAIL leftout.txt does not name the all build that left'; fail=1; }
grep -qxF 'plain (0.9-1) left out, newest is 1.0-1' "$work/leftout.txt" || { echo 'FAIL leftout.txt lost the ordinary line'; fail=1; }
[ "$fail" = 0 ] && echo 'PASS publish-tree selection: one side per package moved between all and native' || exit 1
