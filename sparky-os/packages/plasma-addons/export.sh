#!/bin/bash
# Export only the reviewed release. The caller supplies a clean checkout of the reviewed commit.
set -euo pipefail
name=${1:?package}
repo=${2:?upstream checkout}
out=${3:?new output directory}
. "$(dirname "$0")/release.sh"
export GIT_NO_REPLACE_OBJECTS=1
head=$(git -C "$repo" rev-parse HEAD)
actual=$(git -C "$repo" rev-parse "$ref^{commit}")
root=$(git -C "$repo" rev-parse "$ref^{tree}")
changes=$(git -C "$repo" status --porcelain --untracked-files=all)
if [[ $head != "$commit" || $actual != "$commit" || $root != "$tree" || -n $changes ]]; then
    echo "Expected clean $ref at $commit with tree $tree, got HEAD $head, ref $actual, tree $root, changes: $changes" >&2
    exit 1
fi
mkdir "$out"
archive="${name}_${upstream}.orig.tar"
git -C "$repo" archive "$ref" > "$out/$archive"
(
    cd "$out"
    printf '%s  %s\n' "$digest" "$archive" | sha256sum -c
    xz -T1 "$archive"
    printf '%s %s %s %s\n' "$ref" "$commit" "$tree" "$digest"
)
