#!/bin/bash
# Export only the reviewed release. The caller supplies a clean tag checkout.
set -euo pipefail
name=${1:?package}
repo=${2:?upstream checkout}
out=${3:?new output directory}
case "$name" in
    plasma-widget-panel-colorizer)
        tag=v8.3.0
        commit=5219ce67e1d40aca7089c6a00486b1c474461150
        tree=d6b2a984bf01907b27c436041b6abdefa45d7edc
        digest=29bce34ff76b8716a67cd6cbb511c12c636928586f7a27710160ef054e9eb78a ;;
    plasma-widget-radioglobe)
        tag=v0.3.1
        commit=af4282daf219a16274fa34e7e6d32524980aaba4
        tree=c12d2e69810c1ac06341a96f1e5362f916425ae3
        digest=0a60af09e6b77e445eef43b6ff3a11be18b885053885edf4ba3a14b1cac83c33 ;;
    *) echo "Unknown applet: $name" >&2; exit 2 ;;
esac
export GIT_NO_REPLACE_OBJECTS=1
head=$(git -C "$repo" rev-parse HEAD)
actual=$(git -C "$repo" rev-parse "$tag^{commit}")
root=$(git -C "$repo" rev-parse "$tag^{tree}")
changes=$(git -C "$repo" status --porcelain --untracked-files=all)
if [[ $head != "$commit" || $actual != "$commit" || $root != "$tree" || -n $changes ]]; then
    echo "Expected clean $tag at $commit with tree $tree, got HEAD $head, tag $actual, tree $root, changes: $changes" >&2
    exit 1
fi
mkdir "$out"
archive="${name}_${tag#v}.orig.tar"
git -C "$repo" archive "$tag" > "$out/$archive"
(
    cd "$out"
    printf '%s  %s\n' "$digest" "$archive" | sha256sum -c
    xz -T1 "$archive"
    printf '%s %s %s %s\n' "$tag" "$commit" "$tree" "$digest"
)
