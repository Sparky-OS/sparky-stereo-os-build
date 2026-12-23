#!/bin/bash
# Sparky Stereo OS: sparky-stereo-browser 6.7.5-0+stereo3d6+lc1 through Lean Code, stating its true source (ORDER 193, 6a-2).
# Created by Daniel Ramos (Capitain Jack) 2026/11/05
# Copyright 2026 under the GNU GPL3 License
# The published stereo3d5+lc1 source package supplies the unchanged orig tarball (so no pool conflict); this recipe adds the quilt
# patches of the series (browser/0001: the site mark, Gecko commit 075e18be19 over the orig's b1d115f8d3; browser/0002: SOURCE.edition.json
# and so the source's own description name that commit), the new changelog entries, the Depends on libstereo-policy1 (>= 1.13.0), the
# MOZ_SOURCE_CHANGESET and the vendor baseline's commit; makes the new source package with dpkg-source -b and builds from it, with the
# build record's host facts (build-provenance.sh).
# Usage: build-browser.sh WORK PUBLISHED_DIR TOOLCHAIN_ROOT XITE_ARCHIVE
#   WORK: an empty job folder; PUBLISHED_DIR: the published pool folder of sparky-stereo-browser (dsc, debian.tar.xz, orig);
#   TOOLCHAIN_ROOT: the pinned compiler bundle.
#   XITE_ARCHIVE: sparky-stereo-browser_6.7.5.orig-xite.tar.xz.
# BROWSER_SOURCE_ONLY=1 makes the sealed source closure under WORK/plain without compiling.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd -P)
. "$HERE/../../repo/build-provenance.sh"
WORK=$(mkdir -p "$1" && cd "$1" && pwd -P)
PUBLISHED=$(cd "$2" && pwd -P)
TOOLS=$(cd "$3" && pwd -P)
XITE=$(realpath -e "$4")
if [ -n "${BROWSER_RESUME:-}" ] && [ -n "${BROWSER_SOURCE_ONLY:-}" ]; then
    echo "Source-only and resume are separate invocations" >&2
    exit 2
fi
[ -z "$(ls -A "$WORK")" ] || [ -n "${BROWSER_RESUME:-}" ] || { echo "$WORK is not empty" >&2; exit 1; }
# BROWSER_OBJ_DIR: the object folder on another disk (the LTO build's objects do not fit beside the source on a small build disk), mounted where
# the build looks for it. BROWSER_RESUME=1: a build stopped part way (a disk guard) goes on in the same WORK from its object folder, without
# unpacking the source again or cleaning; set SOURCE_DATE_EPOCH to the first run's value so the packages keep their date.
# A folder in memory is a volume of type tmpfs, not --tmpfs: the link gate runs in a second container (repo/as-build-user.sh),
# which sees this container's volumes and binds and never its --tmpfs. `docker rm -v` below gives the memory back.
in_memory() { printf '%s' "--mount=type=volume,dst=$1,volume-opt=type=tmpfs,volume-opt=device=tmpfs,\"volume-opt=o=size=$2,mode=0755\""; }
OBJ=()
[ -z "${BROWSER_OBJ_DIR:-}" ] || OBJ=(-v "$(cd "$BROWSER_OBJ_DIR" && pwd -P)":/work/build/source/obj-x86_64-pc-linux-gnu)
# BROWSER_RUST_DIR: the cargo target folder (about a third of the objects) on a third place, mounted inside the object folder.
rust_target=/work/build/source/obj-x86_64-pc-linux-gnu/x86_64-unknown-linux-gnu
[ -z "${BROWSER_RUST_DIR:-}" ] || OBJ+=(-v "$(cd "$BROWSER_RUST_DIR" && pwd -P)":"$rust_target")
# A resume can place the Rust products in a private tmpfs when the build disk is full.
# Mount the retained Rust target as a read-only seed and leave C++ objects on disk.
if [ -n "${BROWSER_RUST_TMPFS_BYTES:-}" ]; then
    if [ -z "${BROWSER_RESUME:-}" ] || [ -n "${BROWSER_RUST_DIR:-}" ] || [[ ! $BROWSER_RUST_TMPFS_BYTES =~ ^[1-9][0-9]*$ ]]; then
        echo "A Rust tmpfs requires a resume, an exact positive byte limit, and no Rust bind mount" >&2
        exit 2
    fi
    OBJ+=("$(in_memory "$rust_target" "$BROWSER_RUST_TMPFS_BYTES")")
    if [ -n "${BROWSER_RUST_SEED_DIR:-}" ]; then
        OBJ+=(-v "$(cd "$BROWSER_RUST_SEED_DIR" && pwd -P)":/browser-rust-seed:ro)
    fi
fi
# To move the complete object tree, seed this private mount using docker exec,
# then write WORK/obj-tmpfs-ready before the compiler resumes. The package
# is ready at WORK/obj-tmpfs-build-complete. Release the objects by writing
# WORK/obj-tmpfs-done after testing the installed package.
if [ -n "${BROWSER_OBJ_TMPFS_BYTES:-}" ]; then
    if [ -z "${BROWSER_RESUME:-}" ] || [ "${#OBJ[@]}" != 0 ] || [[ ! $BROWSER_OBJ_TMPFS_BYTES =~ ^[1-9][0-9]*$ ]]; then
        echo "The object tmpfs requires a resume, a byte limit, and no other object mount" >&2
        exit 2
    fi
    OBJ+=("$(in_memory /work/build/source/obj-x86_64-pc-linux-gnu "$BROWSER_OBJ_TMPFS_BYTES")"
        -e BROWSER_WAIT_OBJECT_TMPFS=1)
fi
# This resume uses a verified copy of the entire source and object tree in RAM.
# The sealed inputs and all produced packages are retained on disk in WORK.
if [ -n "${BROWSER_TREE_TMPFS_BYTES:-}" ]; then
    if [ -z "${BROWSER_RESUME:-}" ] || [ "${#OBJ[@]}" != 0 ] || [[ ! $BROWSER_TREE_TMPFS_BYTES =~ ^[1-9][0-9]*$ ]]; then
        echo "The build-tree tmpfs requires a resume, a byte limit, and no other object mount" >&2
        exit 2
    fi
    OBJ+=("$(in_memory /work/build "$BROWSER_TREE_TMPFS_BYTES")" -e BROWSER_WAIT_BUILD_TMPFS=1)
fi
if [ -n "${BROWSER_SOURCE_TMPFS_BYTES:-}" ]; then
    if [ -z "${BROWSER_SOURCE_ONLY:-}" ] || [[ ! $BROWSER_SOURCE_TMPFS_BYTES =~ ^[1-9][0-9]*$ ]]; then
        echo "The source tmpfs requires a source-only invocation and a byte limit" >&2
        exit 2
    fi
    OBJ+=("$(in_memory /work/plain "$BROWSER_SOURCE_TMPFS_BYTES")"
        -e BROWSER_SOURCE_TMPFS=1)
fi
sparky_provenance_init sparky-lc-migration:20261020
sparky_build_user_init
# The link gate (lean.release check-link) runs when SIBLINGS_DIR (the unpublished libstereo-policy debs, with siblings.txt),
# SPARKY_LC_ARCHIVE_DIR (the public sources.json and keyrings) and SPARKY_REPO_DIR (the published edition tree) are set.
GATE=()
if [ -n "${SIBLINGS_DIR:-}" ]; then
	: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate}" "${SPARKY_REPO_DIR:?the published edition tree}"
	GATE=(-v "$SIBLINGS_DIR":/sib:ro -v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro -v "$SPARKY_REPO_DIR":/repo:ro
		-e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch)
fi
launcher=("${GATE[@]}" "${OBJ[@]}" -e BROWSER_RESUME="${BROWSER_RESUME:-}" -e BROWSER_SOURCE_ONLY="${BROWSER_SOURCE_ONLY:-}" -e BROWSER_MOUNTED="${OBJ[*]:+1}" --name "${BROWSER_CONTAINER:-w196-browser}" --cpus "${BROWSER_JOBS:-4}" -e BROWSER_JOBS="${BROWSER_JOBS:-4}" --memory "${BROWSER_MEMORY:-32g}" --platform linux/amd64 \
	-v "$WORK":/work -v "$PUBLISHED":/in:ro -v "$HERE/browser":/patches:ro -v "$TOOLS":/browser-toolchains:ro \
	-v "$HERE/../..":/toolkit:ro -v "$XITE":/xite.tar.xz:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	sparky-lc-migration:20261020 bash -c 'sh /run/https-only-apt.sh && bash /toolkit/packages/waterfox-yt3d/build-browser-in-container.sh > /work/build.log 2>&1')
container_id=$(docker create --pull=never "${SPARKY_PROV_ARGS[@]}" --ulimit core=1 "${launcher[@]}")
if [ -n "${BROWSER_CONTAINER_IDS:-}" ]; then
    printf '%s\n' "$container_id" >> "$BROWSER_CONTAINER_IDS"
fi
trap 'docker rm -v "$container_id" >/dev/null' EXIT
sparky_build_serve docker start -a "$container_id"
