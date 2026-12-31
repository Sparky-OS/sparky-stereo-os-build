# lc1 implementation and migration

**Main principle: [prepare ahead of consumption](../LEAN-CODE-POLICY.md#main-principle-prepare-ahead-of-consumption).** Keep the complete source for people and prepare the verified machine form upstream, reducing repeated reading, scanning and parsing in the consuming build or runtime path.

Daniel authorized build-time Lean Code for all packages and ISOs we publish, with an **lc** marker for clients, on 2026-10-18. The public contract is in the edition documentation, `docs/lean-code-packages.md`.

## Commands

From `sparky-os` (or set `PYTHONPATH` to that directory):

```sh
# Finish provenance before projection. STAGING is a disposable package tree.
repo/provenance.sh --tree STAGING
python3 -m lean.release build-tree STAGING OUTPUT

# Runtime archives AND their matching HR companions, before signing:
python3 -m lean.release check-debs OUTPUT/*.deb
python3 -m lean.release check-repo PUBLISHED_TREE

# Link and start gate (needs the package's runtime dependencies installed: build or throwaway container):
python3 -m lean.release check-link OUTPUT/*.deb --previous-dir DIR_WITH_KNOWN_GOOD_BUILDS

# Before an ISO upload:
python3 -m lean.release check-iso IMAGE.iso

# Local checks, no host package installation:
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s lean/tests -v
```

`build-tree` replaces the final `dpkg-deb` call. It never repacks an upstream archive, changes a version implicitly or overwrites an existing output. Its input is disposable: after any failed projection, rebuild staging from HR before retrying. Run it before generating `.changes`, `.buildinfo` checksums or signatures. The existing provenance helper now accepts staging trees and refuses to alter sealed packages.

The shared marker/manifest code is `package.py`; release commands are `release.py`. `dpkg-stereo` 0.1.7 reads this metadata, skips the renderer, verifies build-time files, fetches exact HR documentation and resolves locations. Build records are separate from local `records/` and `conffiles.tsv`. APT authenticates the archive normally; the marker is evidence of processing, not authentication. Older clients are excluded with `Breaks: dpkg-stereo (<< 0.1.6)` when dpkg-stereo is installed; the runtime packages remain installable on systems without it.

The package builder for dpkg-stereo is the first integration. `repo/publish-tree.sh` verifies the complete selection before modifying the pool or signing; `repo/sync-to-server.sh` verifies the final pool before rsync. The unsigned development index stays usable while packages are migrated. All public binary packages, including carried packages, must have a valid marker and their exact HR companions. A carried upstream archive must be rebuilt as a versioned edition package before publication under this rule; it is never silently rewritten under upstream's version.

The ISO entry point defaults to `LEAN=1`. `LEAN=0` needs `ISO_PURPOSE=benchmark` and a `-nolean-` name. The pre-squashfs hook now runs `--verify`, writes `lc-image.json`, and the packer seals the final ISO with a hash-bound `.lc1.json` attestation. Run `check-iso` before manual uploads as well; it checks evidence and hashes, not bootability. General remastering remains optional.

## Coverage and unfinished integration

The marker scope is `qualified-installed-payload`. Every regular payload file or link appears in the manifest, including unchanged files and unqualified formats with reasons. A failed consumer equivalence check blocks marking. Binary bytes are not rewritten. Maintainer scripts and other `DEBIAN/` metadata are not runtime payload projections. Native pre-compilation source processing is a separate requirement and is not certified by `lc1`.

Existing published versions are untouched. Remaining migration work: replace the final assembly step in the other package builders and native Debian packaging rules; rebuild selected packages at new versions with matching source and HR artifacts; carry the new client; rebuild and boot/install-test the ISO; measure client update costs and cold/warm starts on the A10. Publishing old unmarked packages with the updated scripts is intentionally blocked until that migration is complete. The 19 October development channel applies this to the Android companion packages and maintainer tooling. The final ISO and remaining repository are separate migration work.

External updater adapters (Discord's self-updated payload, npm helpers, vendor installers, Flatpak/Snap and container images) remain separate work. The workstation audit is in the private research folder `lean-code-external-2026-10-18`; it performed in-memory checks, not installed-file changes.

## Native and JVM development build adapters (19 October)

`source_tree.py` projects disposable native inputs before configuration and retains authored hashes/copies plus mtimes. `debhelper.py` restores installed headers from that exact source before the payload pass and registers ordinary, HR and automatic debug archives before `.changes`/`.buildinfo` checksums. Native `.dsc` inputs stay authored. KPipeWire 6.7.4-1+stereo3d7 and KRdp 6.7.4-1+stereo3d8 exercise this path.

Java and Kotlin adapters use real compiler lexers (qualified Android build: JDK 17, Kotlin 2.4.0). The compiler classpath is needed only where source is projected/resolved, not by ordinary binary clients. Flat Headset publishes its pre-compilation wrapper, per-component evidence and source resolver in its Android source tree. Its generator-read FreeRDP header remains authored. The `lc1` marker does not certify these separate pre-compilation checks.

## One label, one renderer; Zig; C-family modes (lean 0.1.24, ORDER 352)

`identities.py` is the version table: every renderer identity a release carried, each lean version with the code digest of `project.code_sha256()` (`project.RENDERER_FILES` and every `lang_*.py`). A change to any of those files moves the digest, so it takes the next `VERSION` and its row in the same change: `tests/test_identities.py` fails otherwise, and `build-tree` refuses to certify with a toolkit whose code is not its version's row. `check-debs` (so `check-selection` in `publish-tree.sh` and `check-repo` in `sync-to-server.sh`) refuses a package whose manifest pairs a label with a digest the table does not give it. `check-identity DEBS...` makes the same check on the control and manifest alone, in seconds, for the start of a publication round. Rows before 0.1.24 come from the published repository: 0.1.9 and 0.1.15 went out with several renderers each, before the identity carried its digest; 0.1.23's 0906d528 (ORDER 346c's Perl rule) was never released.

`lang_zig.py` qualifies Zig: `//` comments go (comment-only lines completely, the authored empty lines stay); doc comments (`///`, `//!`), `zig fmt: off|on`, notices and the pointer stay; strings, characters and `\\` lines are data. Zig's own tokenizer (`ZigTokens.zig`, built with the installed zig; `LEAN_ZIG` names it) must read the same tokens, doc comments and line relations, and `zig ast-check` must accept both texts. A file calling `@src()`, a template (`lib/init`, `templates/`) and any payload file another file reads with `@embedFile` stay as authored.

C-family files are checked in the mode their consumer reads them in: C or C++ by name, and GCC's `assembler-with-cpp` for `.S` and `.sx` sources, for code that tests `__ASSEMBLER__` or `__ASSEMBLY__`, and for a file GCC reads only in that mode (an assembler file has its lines compared too, and a removed comment there is one space). Where GCC's `-fpreprocessed` reading refuses only directives inside conditional groups (assembler immediates in a macro, `#error`, a misspelt directive, a `#pragma GCC target` of another architecture), clang's raw lexer proves the token and directive stream every consumer reads. A file no mode reads still stops.

An installed copy of a projected source is restored to its authored bytes before the payload pass, and a mapped copy that is neither the authored nor the projected form stops the build ("Mapped source copy changed during staging"). Where the package's own install step generates a file in a known form instead (Zig's writes every `*test.zig` as an empty placeholder: build.zig `blank_extensions`, lib/std/Build/Step/InstallDir.zig), the recipe declares it with `lean.debian_prepare --generated-output PATTERN FORM REASON`: an absolute installed pattern, `empty` or `sha256:HEX`, and why. The plan is retained in `debian/sparky-lean-payload-generated.json`. Each installed file matching it must be exactly that form and is recorded as generated (`.sparky-lc/payload-generated.json`, and the build log); a declared pattern that matches no installed file of the build's packages stops the build, and every other change is still refused. Empty files are never accepted in general.

## Files kept as their authors ship them (ORDER 354, 3 November)

A vendor's package carried through Lean Code can hold files its licence asks to stay unmodified. NVIDIA's user space is one: the NVIDIA Software License distributes its binary files only unmodified (1.1(d)(i) and 2.3), and asks that a modified file carry a prominent notice of the change (2.5).
`python3 -m lean.release build-tree STAGING OUTPUT --preserve-plan PLAN.json` takes a payload preservation plan, `{installed pattern: reason}` (absolute fnmatch patterns, the payload counterpart of `lean.debian_prepare --preserve-source`).
Every payload file a pattern names stays byte for byte as staged; its manifest row is `left`, with the reason `preserved as authored: REASON`, so `dpkg-stereo --status` says why, and the client, which skips lc1 packages after checking their manifests, never projects it either.
A pattern that names no payload file stops the build, so a stale plan cannot pass unnoticed; the HR companion takes no plan.
The files of ours in such a package (its control fields, a README, a changelog entry) are rendered as in every other package.
A Debian source built through `lean.debhelper` (the dh route) gives its plans in `debian/sparky-lean-payload-preserve.json`, `{binary package: {installed pattern: reason}}`; a package the file names that the build does not make stops the build.
Multi-Arch: same packages need it for a file every architecture ships (queue row 1119, December 2026): dpkg-stereo projects such a file on a machine with Debian's twin pair and records the authored original, and edition dpkg's shared-file check (`archives.c`, `tarobject_matches`) then wants that original from the second architecture of our build; shipped projected, the second architecture stops with "trying to overwrite shared". PipeWire's `pipewire.service`, `pw-jack`, `pw-v4l2` and `spa/utils/cleanup.h` are kept as authored that way since 1.6.12-1+stereo3d3+lc1.

## A companion whose texts another companion shipped before

When Debian moves files from one binary package to another (Blender 5.2's scripts, from `blender` to `blender-data`), their authored texts move from `blender-lc-hr` to `blender-data-lc-hr`.
The source declares the relations of the new companion in `debian/sparky-lean-companion-relations.json`, `{binary package: {"Breaks": LINE, "Replaces": LINE}}` (Debian Policy 7.6); a package the build does not make, one that gets no companion, and any other field stop the build.
Nothing depends on a companion, so an upgrade does not install the new one by itself: the source also keeps an empty package under the old name, `Section: oldlibs`, that depends on the new companion (`packages/blender/prepare.py`).

## Link and start gate (22 October)

`check-debs` proves archive bytes and HR companions, not that the programs still run. On 22 October 2026 torcs 1.3.7+dfsg-5+stereo3d1+lc1 was published although torcs-bin stopped with `undefined symbol: XRRConfigCurrentConfiguration`: libtgfclient calls libXrandr without listing it, torcs-bin had kept libXrandr only because the libglut it was linked against still listed it, and the lc1 rebuild of libglut no longer did.

`lean/linkcheck.py` (`release check-link`) runs `ldd -r` on every ELF of a rebuilt package with the package's own library directories on `LD_LIBRARY_PATH`, and blocks on any missing library or undefined symbol that the previous build of the same package resolved. Without a previous build it blocks on a missing library or an undefined symbol in a program. It also blocks when an ELF file no longer imports a symbol with "stereo" in its name that the previous build imported: a stereo feature behind an optional build dependency compiles and links cleanly without it (analitza's QML plugin lost `stereo_declare_wayland` in its lc1 rebuild because `libstereo-declare-dev` is not in its Build-Depends). It then starts the programs listed in `lean/smoke.tsv` with `LD_BIND_NOW=1` and no display, and blocks on a dynamic-loader error. Lost NEEDED entries and lost Depends names are printed as notes: a library nothing uses may legitimately disappear under `--as-needed`. An ELF file of another machine in an `Architecture: all` package under `/usr/share` is guest data, not a host object (ORDER 340, 1 November 2026): qemu-system-data ships QEMU's guest firmware there (`hppa-firmware.img`, `hppa-firmware64.img`, `openbios-ppc`, `openbios-sparc32`, `openbios-sparc64`, `palcode-clipper`, `s390-ccw.img`, `u-boot.e500`), QEMU's machine models read it with `load_elf()`, and no host loader ever loads it. This is Debian's own line: Lintian's `binary-from-other-architecture` has no architecture to compare in an `Architecture: all` package, its `arch-independent-package-contains-binary-or-object` asks for an override for "binary blobs for other purposes independent of the host architecture (such as BIOS updates or firmware)", and Debian's qemu-system-data overrides it for `usr/share/qemu`, with `arch-dependent-file-in-usr-share` and `statically-linked-binary` ("firmware files are arch-dependent binaries and can be statically linked"). Each such file is printed as a note. An ELF file of the host's machine is still traced wherever it is, and a foreign one anywhere else (a library directory, a module directory, a program directory, or an architecture-dependent package) still fails with "ELF machine does not match". The gate installs nothing and must run where the runtime dependencies are installed.

The gate runs by itself in two places. `debhelper.py` runs it on every package a source builds, after they are all packed: it fails the build and removes the archives unless they pass (set `SPARKY_LC_PREVIOUS_DIR` to a folder of known-good earlier builds). `repo/publish-tree.sh` runs it on every package that is new to the destination and runs on the machine, after `check-selection` and before anything is copied or signed. The predecessor of a package is the newest build below its version in the previous directory, and the packages given together supply each other's libraries (a plugin links the library its sibling ships). A path in `smoke.tsv` may use `{multiarch}` for the architecture's library triplet.
