#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# carried-present.sh SOURCE_DIR [PATCH...]: is each carried fix in a kernel source tree? (ORDER 636)
#
# For every patch (default: the files that series.txt lists from a *-security-beyond-* group, the security fixes no 7.3.y release
# has: group 47 in build 18, none since build 19, ORDER 606), "present" when the patch
# applies in reverse on SOURCE_DIR (its change is there), "MISSING" when it applies forward (its change is not), "UNCLEAR"
# when neither (the tree has other code there). Reads the tree only (git apply --check), builds nothing.
# A patch that builds on an earlier one of the list (build 19's 0004 on 0003, 0012 on 0011, 0015 on 0014) cannot be tested
# alone: when the test alone says neither, it is tested in a throwaway copy of the files the list touches: "present" when it
# reverses after every later patch is reversed there, "MISSING" when it applies after every earlier one is applied there.
# (git apply does not chain two patches to the same file within one call.) SOURCE_DIR itself is only read.
# Red: a pristine release tree says MISSING for each; green: the edition's tree says present for each.
# Exit status: 0 every patch present, 1 any missing or unclear, 2 usage or nothing to check (a check of no patch is not a pass).
set -eu
SRC=${1:?usage: carried-present.sh SOURCE_DIR [PATCH...]}
shift
HERE=$(cd "$(dirname "$0")/../../series" && pwd)
if [ "$#" -eq 0 ]; then
    # shellcheck disable=SC2046
    set -- $(grep -E '^[0-9]+-security-beyond-[^/]+/' "$HERE/series.txt" | sed "s|^|$HERE/|")
    [ "$#" -gt 0 ] || { echo "carried-present: series.txt lists no *-security-beyond-* group (none since build 19): give the patches to check" >&2; exit 2; }
fi
# chain_check DIRECTION PATCH LIST...: copy the files LIST and PATCH touch from SRC, apply LIST in DIRECTION there (-R or
# nothing), then check PATCH in the same direction; exit 0 when it would apply.
chain_check() {
    dir=$1; target=$2; shift 2
    w=$(mktemp -d "${TMPDIR:-/tmp}/carried-present.XXXXXX")
    rc=1
    for f in $(for q in "$@" "$target"; do git apply --numstat "$q" | cut -f3; done | sort -u); do
        if [ -e "$SRC/$f" ]; then mkdir -p "$w/$(dirname "$f")" && cp "$SRC/$f" "$w/$f"; fi
    done
    # shellcheck disable=SC2086
    if (cd "$w" && for q in "$@"; do git apply $dir "$q" || exit 1; done && git apply --check $dir "$target") 2>/dev/null; then rc=0; fi
    rm -rf "$w"
    return "$rc"
}
bad=0
i=0
for p in "$@"; do
    i=$((i + 1))
    name=$(basename "$p")
    before=""; after=""; j=0
    for q in "$@"; do
        j=$((j + 1))
        if [ "$j" -lt "$i" ]; then before="$before $q"; elif [ "$j" -gt "$i" ]; then after="$q $after"; fi
    done
    if (cd "$SRC" && git apply --check -R "$p") 2>/dev/null; then
        echo "present  $name"
    elif (cd "$SRC" && git apply --check "$p") 2>/dev/null; then
        echo "MISSING  $name"; bad=$((bad + 1))
    # shellcheck disable=SC2086
    elif [ -n "$after" ] && chain_check -R "$p" $after; then
        echo "present  $name (with the later patches of the list)"
    # shellcheck disable=SC2086
    elif [ -n "$before" ] && chain_check "" "$p" $before; then
        echo "MISSING  $name (with the earlier patches of the list)"; bad=$((bad + 1))
    else
        echo "UNCLEAR  $name"; bad=$((bad + 1))
    fi
done
echo "carried-present: $bad of $# not present in $SRC"
[ "$bad" -eq 0 ]
