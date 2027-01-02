#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright 2026 Daniel Campos Ramos
# Bundle the authored builder and engine, preserving their relative source layout.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
OUT=${OUT:?Set OUT to the source output directory}
VERSION=$(sed -n 's/^VERSION=//p' "$HERE/build.sh")
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
W=$(mktemp -d "$OUT/.dpkg-stereo-source.XXXXXX")
trap 'rm -rf "$W"' EXIT
S=$W/dpkg-stereo-$VERSION
P=$S/sparky-os/packages/dpkg-stereo
mkdir -p "$P" "$S/sparky-os/lean" "$S/sparky-os/repo" "$S/debian/source"
COPY="$HERE/../../../tools/copy-recipe.py"
python3 "$COPY" "$HERE" "$P"
mkdir -p "$S/tools"
cp "$COPY" "$S/tools/"
python3 "$COPY" "$ROOT/lean" "$W/lean-inputs"
cp "$W/lean-inputs/"*.py "$W/lean-inputs/JvmLexer.java" "$W/lean-inputs/ZigTokens.zig" "$S/sparky-os/lean/"
cp "$ROOT/repo/provenance.sh" "$S/sparky-os/repo/"
cp "$HERE/copyright" "$S/debian/copyright"
printf '3.0 (native)\n' > "$S/debian/source/format"
cat > "$S/debian/control" <<'EOF'
Source: dpkg-stereo
Section: System
Priority: optional
Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>
Build-Depends: git, sparky-stereo-problems (>= 0.1.0), gcc, node-acorn, nodejs, perl, python3, python3-yaml
Standards-Version: 4.7.4
Rules-Requires-Root: no
Homepage: https://sparkylinux.org

Package: dpkg-stereo
Architecture: all
Depends: dpkg, python3
Description: Lean Code for installed packages
 Qualified payload projection and recovery of matching authored source.
EOF
cat > "$S/debian/changelog" <<EOF
dpkg-stereo ($VERSION) unstable; urgency=medium

  * --verify reads a package whose record of retired stereo imports names an
    import as the linker writes it, a symbol bound to a versioned library
    (Mesa's libgallium is named after the package version). 0.1.48 answered
    each such package with an LCMARKER row and checked none of its files.
    Carries the build tree's Lean Code toolkit as it stands (still 0.1.33,
    the renderer's identity unchanged). The program's code is 0.1.48's.
    The package's CHANGELOG has the details.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Sat, 02 Jan 2027 13:30:00 +0000

dpkg-stereo (0.1.48) unstable; urgency=medium

  * A byte-compiled file of an interpreter that is not installed is not a
    failed refresh: it waits in
    /var/lib/dpkg-stereo/bytecode-waiting.tsv, is said by --verify and
    --repair one line per interpreter, and is refreshed by the first run that
    finds the interpreter. The upgrade moves such items of a kept 'bytecode'
    problem there once, and clears the problem when nothing else is left.
    Carries Lean Code 0.1.33 (0.1.47 carried 0.1.31). Versions 0.1.43 to
    0.1.47 are described in the package's CHANGELOG.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Mon, 30 Nov 2026 06:30:00 +0000

dpkg-stereo (0.1.42) unstable; urgency=medium

  * Carry Lean Code 0.1.30 (main's toolkit): the Go adapter for build inputs
    (installed Go files stay as authored). The renderer's identity moves with
    it; nothing else in the toolkit is changed here.
  * Fix: the conffile verifier is refused on a machine that an early dpkg-stereo
    upgraded. Versions 0.1.0 to 0.1.7 were built with the build
    user's umask and shipped /usr/lib/dpkg-stereo and its lean folder writable
    by their group; dpkg keeps the mode of a folder it finds, and dpkg's native
    caller and the verifier trust the verifier only from folders and files that
    root alone can write, so every projected conffile an upgrade changed was
    handled by dpkg's conflict rules ("the verifier is missing or its
    executable or library is not trusted"). The check is right and stays.
  * The package sets its own folders: the preinst of an upgrade and the postinst
    take the group and other write permission off what root owns under
    /usr/lib/dpkg-stereo, and nothing outside it. Every folder the recipe ships
    is 0755 whatever the umask of the machine that builds it.
  * The refusal names the path and the failed check (which folder, its mode or
    owner) in the ten languages, and what to do.
  * dpkg-stereo --problems prints each refused conffile as one sentence (it
    used the message of another problem, so the line showed unfilled %s).
  * dpkg-stereo --repair sets the same folders right when they are not, says
    what it set, and then rechecks each conffile: a file that is its package's
    bytes, or the exact projection of its package's original (what the
    post-invoke makes of a conffile dpkg installed while the verifier was
    refused), settles. A file the person edited, or one whose package version
    waits as .dpkg-dist, stays named. No conffile is ever written.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Wed, 18 Nov 2026 17:30:00 +0000

dpkg-stereo (0.1.41) unstable; urgency=medium

  * Qualify literal diversion destination directories without running preinst.
    A mkdir is accepted only for the exact parent of a declared destination,
    before that diversion; dynamic and unrelated commands remain refused.
  * Retain the standalone source rebuild, buildinfo and changes before recording
    the package group. Install-time projection is unchanged.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Sun, 15 Nov 2026 17:21:00 +0000

dpkg-stereo (0.1.40) unstable; urgency=medium

  * Carry Lean Code 0.1.29: the Rust adapter, which projects Rust
    build inputs of a source tree under a language plan. An installed Rust
    file stays as authored.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Thu, 12 Nov 2026 16:00:00 +0000

dpkg-stereo (0.1.39) unstable; urgency=medium

  * debsums is a Depends of dpkg-stereo: dpkg-stereo --debsums is
    one of its commands, and a dependency a designed feature needs is a
    Depends, not a Suggests.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Fri, 06 Nov 2026 21:00:00 +0000

dpkg-stereo (0.1.38) unstable; urgency=medium

  * dpkg-stereo --debsums: Lean Code's front for debsums. The
    projected files are checked by their lean hashes, every other file
    through debsums, which alone calls each projected file changed. A file
    debsums finds changed or missing is a problem; debsums missing or not
    finishing is an incomplete check (exit 2), never a clean one.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Fri, 06 Nov 2026 19:00:00 +0000

dpkg-stereo (0.1.37) unstable; urgency=medium

  * dpkg-stereo --verify --deep exits 0 on a healthy system:
    a file an earlier renderer projected, which restore takes back from its
    original, and a file dpkg-stereo did not project that a maintainer
    script rewrote after the install, are information with their own
    labels and counts and no longer problems. Real damage stays counted.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Wed, 04 Nov 2026 14:00:00 +0000

dpkg-stereo (0.1.36) unstable; urgency=medium

  * Carry Lean Code 0.1.28: every Lean Code build leaves a build record
    beside its .deb files. Includes 0.1.35's alternative-policy
    ordering.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Wed, 04 Nov 2026 12:00:00 +0000

dpkg-stereo (0.1.35) unstable; urgency=medium

  * Carry Lean Code 0.1.27: a case under an alternative APT policy is
    ordered by that policy's own records, as on an installed system, and
    must install under every coinstallable policy when its plan uses a
    name a policy pins. Includes 0.1.34's restore fix.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Wed, 04 Nov 2026 01:40:00 +0000

dpkg-stereo (0.1.33) unstable; urgency=medium

  * Carry Lean Code 0.1.26: qualify conflicting APT policies only with
    their coinstallable owners selected, preserving strict edition pins
    and both NVIDIA driver stacks.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Wed, 04 Nov 2026 01:40:00 +0000

dpkg-stereo (0.1.32) unstable; urgency=medium

  * A configure with no pending conffile needs no native-capability subprocess;
    use the existing package snapshot to return before querying dpkg.
  * Reconcile 0.1.31 orphan recovery; apply exact independent reproduction
    to older-dpkg pre-invoke and explicit restore before writing a file.
  * Skip pre-invoke conffile restoration only when the running dpkg and
    its installed Provides advertise conffile capability 2.
  * Keep native refusals in the problems engine with their package, path,
    reason and candidate file; repair rechecks without replacing edits.
  * Retain pending conffile records across unpack/configure, cleaning them
    when the unpacked owner is purged before configuration.
  * Share exact original-to-projection validation with the read-only
    conffile verifier for the edition's dpkg.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Wed, 04 Nov 2026 12:00:00 -0300

dpkg-stereo (0.1.31) unstable; urgency=medium

  * The records dpkg-stereo 0.1.28 and older lost come back, once: a lean
    file left without its record is recorded again when it is exactly the
    projection of its package's own file at the installed version; any
    other file stays the person's; what cannot be judged yet, because its
    package's .deb is nowhere at hand, is kept as a problem until a later
    run or the person's --repair gives it its record.
  * A removed package's lean conffiles go back to its package's bytes, so
    installing it again is quiet and projects them again.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Tue, 03 Nov 2026 23:30:00 -0300

dpkg-stereo (0.1.30) unstable; urgency=medium

  * Carry Lean Code 0.1.25 and recheck recorded Perl quote refusals once,
    keeping user edits, holds and already qualified projections.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Tue, 03 Nov 2026 22:00:00 -0300

dpkg-stereo (0.1.29) unstable; urgency=medium

  * A dpkg run that changes nothing costs the hooks almost nothing: the
    program is byte-compiled and imports what it needs when it needs it;
    a configure run gets back only the conffiles of the packages it
    configures; a run that finds dpkg's database and its file lists as
    they were reads no package's fields or list.
  * A package with its trigger pending, or deconfigured, keeps its records.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Tue, 03 Nov 2026 21:00:00 -0300

dpkg-stereo (0.1.28) unstable; urgency=medium

  * --restore fetches the exact version from snapshot.debian.org when no
    cache or configured source has it, checked by SHA-1, control fields and
    every file; what cannot come back is said with the one thing that brings
    it back; --restore --deb FILE.deb takes a person's file of exactly the
    installed version.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Tue, 03 Nov 2026 18:00:00 -0300

dpkg-stereo (0.1.27) unstable; urgency=medium

  * Pre-depends on the edition's dpkg, which recognizes the Lean Code
    projections of a Multi-Arch: same package's shared files.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Tue, 03 Nov 2026 15:00:00 -0300

dpkg-stereo (0.1.26) unstable; urgency=medium

  * Use the shared tracked-input copier for recipe and engine inputs; stop on git errors.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Tue, 03 Nov 2026 12:00:00 -0300

dpkg-stereo (0.1.25) unstable; urgency=medium

  * Nothing fails silently (U19, U20, U57 and U58 of the no-fallbacks test): a step
    that cannot do what it is for says what failed, why and what to do, in
    the nine languages, and keeps it in /var/lib/dpkg-stereo/problems until
    it next succeeds; --problems, --repair, --dismiss and --notify (a
    session unit shows each problem once). dpkg's and APT's hooks still
    return 0, because dpkg and APT stop when a hook fails.
  * --verify --deep exits 2 and names the reason when a file could not be
    compared with its package's .deb; --restore, --hr and --fetch-hr name
    the same reasons.
  * A Python bytecode cache that cannot be refreshed is kept with its file
    and interpreter, and the records are saved before the refresh.
  * The lean toolkit's link gate blocks when readelf or nm cannot read an
    ELF file's inventory; the renderer identity stays as it was.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Mon, 02 Nov 2026 12:00:00 -0300
EOF
cat > "$S/debian/rules" <<'EOF'
#!/usr/bin/make -f
binary binary-indep:
	OUT=$(CURDIR)/.. bash sparky-os/packages/dpkg-stereo/build.sh
	dpkg-distaddfile dpkg-stereo_$$(dpkg-parsechangelog -S Version)_all.deb System optional
	if test -f ../dpkg-stereo-lc-hr_$$(dpkg-parsechangelog -S Version)_all.deb; then dpkg-distaddfile dpkg-stereo-lc-hr_$$(dpkg-parsechangelog -S Version)_all.deb doc optional; sed -i '/^dpkg-stereo-lc-hr_/s/$$/ automatic=yes/' debian/files; fi
binary-arch build build-arch build-indep clean:
.PHONY: binary binary-arch binary-indep build build-arch build-indep clean
EOF
chmod +x "$S/debian/rules"
# A native package is dated by its own newest changelog entry; the tree is normalized so the checkout time and the umask stay out
REPRO="$HERE/../../repo/reproducible.py"
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$REPRO" changelog "$S/debian/changelog")}
export SOURCE_DATE_EPOCH
python3 "$REPRO" normalize "$SOURCE_DATE_EPOCH" "$S"
(cd "$W" && dpkg-source -b "$S")
cp "$W/dpkg-stereo_$VERSION.dsc" "$W/dpkg-stereo_$VERSION.tar.xz" "$OUT/"
