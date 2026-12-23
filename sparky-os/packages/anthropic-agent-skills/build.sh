#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/14
# Copyright 2026 under the GNU GPL3 License
# Builds anthropic-agent-skills (queue row 808): Anthropic's public Agent Skills (https://github.com/anthropics/skills) at the
# commit debian/pin names, unchanged, after the licence table in debian/skills.tsv.
# Step 1, with the network: the repository is cloned over HTTPS, the commit and its tree are checked against the pin (any
# other is refused), every skill folder's tree against debian/skills.tsv, and the original tarball is the commit's own
# `git archive` of the skills the table ships, and nothing else: a part with no stated licence is not redistributed, in the
# binary package nor in the source (the +dfsg repack; debian/copyright's Files-Excluded names what the commit has besides).
# Step 2, the network only for Debian's signed archive: the source package (3.0 quilt: the tarball and this folder's debian/),
# the Lean Code preparation (the skills are kept as authored, debian/sparky-lean-payload-preserve.json), dpkg-buildpackage
# with the link gate (it solves the package's Depends against Debian, the published edition tree and the sibling .debs), the
# build record, lintian.
# Usage: OUT=dir EDITION=published-tree SIBLINGS=dir-of-edition-debs [IMAGE=builder-image] ./build.sh
#   EDITION: the published repository tree (dists/, pool/, sparky-stereo-repo.asc), read as a file: archive
#   SIBLINGS: the sparky-stereo-skills and sparky-stereo-skills-engine .debs this package depends on, when newer than EDITION's
# The image needs Debian's packaging tools (dpkg-dev, debhelper, devscripts), git, xz-utils, python3, python3-yaml, nodejs,
# node-acorn, perl and gcc (the Lean Code gate), and lintian. Workstation paths come from sparky-os/config/build.conf.example.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
OUT=${OUT:?Set OUT to the output directory}
EDITION=$(realpath "${EDITION:?Set EDITION to the published repository tree}")
SIBLINGS=$(cd "${SIBLINGS:?Set SIBLINGS to the folder of the sibling .debs}" && pwd)
IMAGE=${IMAGE:-sparky-pkg-base:amd64}
# shellcheck source=/dev/null
. <(grep -E '^(URL|COMMIT|TREE|DATE)=' "$HERE/debian/pin")
UPSTREAM=0.0~git$(date -u -d "$DATE" +%Y%m%d).${COMMIT:0:7}+dfsg
REVISION=$(dpkg-parsechangelog -l "$HERE/debian/changelog" -S Version)
[ "${REVISION%-*}" = "$UPSTREAM" ] || { echo "debian/changelog names ${REVISION%-*}, the pin gives $UPSTREAM" >&2; exit 1; }
VERSION=$REVISION+lc1
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
sparky_provenance_init "$IMAGE"
CA=(-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro)

docker run --pull=never --ulimit core=1 --rm --cpus 4 --platform linux/amd64 --user "$(id -u):$(id -g)" -e HOME=/tmp \
	-e URL="$URL" -e COMMIT="$COMMIT" -e TREE="$TREE" -e UPSTREAM="$UPSTREAM" -v "$OUT":/out -v "$HERE/debian/skills.tsv":/skills.tsv:ro \
	"${CA[@]}" "$IMAGE" bash -c '
set -euo pipefail
export GIT_SSL_CAINFO=/run/host-ca.crt GIT_TERMINAL_PROMPT=0
cd /out && rm -rf fetch && mkdir fetch && cd fetch
git -c core.hooksPath=/dev/null clone -q --no-checkout "$URL" up
[ "$(git -C up rev-parse --verify "$COMMIT^{commit}")" = "$COMMIT" ] || { echo "the pinned commit is not in $URL" >&2; exit 1; }
tree=$(git -C up rev-parse "$COMMIT^{tree}")
[ "$tree" = "$TREE" ] || { echo "commit $COMMIT has tree $tree, the pin says $TREE: refused" >&2; exit 1; }
echo "anthropics/skills $COMMIT, tree $tree (as pinned)"
# every skill folder of the commit has its row, with the same tree
listed=$(grep -v "^#" /skills.tsv | cut -f1 | sort)
present=$(git -C up ls-tree --name-only "$COMMIT" skills/ | sed "s|^skills/||" | sort)
[ "$listed" = "$present" ] || { echo "skills.tsv and the commit name different skills:" >&2; diff <(echo "$listed") <(echo "$present") >&2; exit 1; }
grep -v "^#" /skills.tsv | while IFS="	" read -r name decision licence want reason; do
	have=$(git -C up rev-parse "$COMMIT:skills/$name")
	[ "$have" = "$want" ] || { echo "skills/$name has tree $have, skills.tsv says $want: refused" >&2; exit 1; }
done
mapfile -t ship < <(grep -v "^#" /skills.tsv | awk -F"\t" "\$2 == \"ship\" {print \"skills/\" \$1}")
git -C up archive --format=tar --prefix="anthropic-agent-skills-$UPSTREAM/" "$COMMIT" -- "${ship[@]}" | xz -T1 -6 >"../anthropic-agent-skills_$UPSTREAM.orig.tar.xz"
echo "original tarball: ${#ship[@]} skills of the commit"
cd .. && rm -rf fetch
sha256sum "anthropic-agent-skills_$UPSTREAM.orig.tar.xz"
'

# the network is used only for Debian's signed archive over HTTPS, which the Lean Code link gate reads (the edition's hosts map to nothing)
docker run --ulimit core=1 --rm --cpus 4 --platform linux/amd64 --add-host repo.sparkyos.org:127.0.0.1 \
	--add-host d2server:127.0.0.1 "${SPARKY_PROV_ARGS[@]}" "${CA[@]}" -v "$EDITION":/repo:ro -v "$SIBLINGS":/siblings:ro \
	-e HOST_UID="$(id -u)" -e UPSTREAM="$UPSTREAM" -e VERSION="$VERSION" -e DEBFULLNAME='Daniel Ramos (Capitain Jack)' \
	-e DEBEMAIL=Capitain_Jack@yahoo.com -v "$OUT":/out -v "$HERE/debian":/debian-ours:ro -v "$HERE/../..":/toolkit:ro "$IMAGE" bash -c '
set -euo pipefail
export LC_ALL=C.UTF-8
trap '"'"'chown -R "$HOST_UID:$HOST_UID" /out'"'"' EXIT
cd /out && rm -rf work && mkdir work && cd work
cp ../anthropic-agent-skills_$UPSTREAM.orig.tar.xz .
tar -xJf anthropic-agent-skills_$UPSTREAM.orig.tar.xz
S=anthropic-agent-skills-$UPSTREAM
cp -a /debian-ours "$S/debian"
python3 "$S/debian/skills-check.py" check "$PWD/$S"
gpg --dearmor </repo/sparky-stereo-repo.asc >/out/work/edition.gpg
printf '"'"'[{"uri": "https://deb.debian.org/debian", "suite": "forky", "components": ["main"], "keyring": "/usr/share/keyrings/debian-archive-keyring.gpg"},\n {"uri": "file:/repo", "suite": "mashtabba", "components": ["main"], "keyring": "/out/work/edition.gpg"}]\n'"'"' >/out/work/archive.json
ls /siblings/*.deb | grep -v -- -lc-hr_ >/out/work/siblings.txt
export SPARKY_LC_ARCHIVE_CONFIG=/out/work/archive.json SPARKY_LC_SCRATCH=/out/work/link-scratch SPARKY_LC_SIBLINGS_FILE=/out/work/siblings.txt
# the source projection reads compiled languages only, so nothing of the skills is eligible there; their installed files are
# kept as authored by debian/sparky-lean-payload-preserve.json
PYTHONPATH=/toolkit python3 -m lean.debian_prepare "$S" "$VERSION" --toolkit /toolkit
python3 /run/reproducible.py normalize "$SOURCE_DATE_EPOCH" "$S/debian"
(cd "$S" && dpkg-buildpackage -us -uc -sa >../build.log 2>&1) || { tail -60 build.log; exit 1; }
tail -6 build.log
PYTHONPATH=/toolkit python3 -m lean.release check-debs ./*+lc1_all.deb
lintian -I --pedantic ./*.changes >lintian.txt 2>&1 || true
grep -E "^(E|W):" lintian.txt | head -40 || true
rm -rf "$S" link-scratch edition.gpg archive.json siblings.txt
ls -la /out/work
'
