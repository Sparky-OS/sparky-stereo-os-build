# Archive-backed runtime qualification

`lean.release check-link` resolves Debian `Depends` and `Pre-Depends` with APT and executes the loader in a filesystem containing only those verified packages and the supplied edition packages.
It never installs a package or runs maintainer scripts.
It needs Python 3, APT, dpkg-deb, readelf, nm, bubblewrap and working unprivileged user namespaces.
Use a native runner for the package architecture.

```sh
export SPARKY_LC_ARCHIVE_CONFIG=/path/to/public-sources.json
export SPARKY_LC_SCRATCH=/path/to/private-link-scratch
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS
PYTHONPATH=sparky-os python3 -m lean.release check-link \
    --previous-siblings-file /path/to/previous-edition.txt \
    --smoke sparky-os/lean/smoke.tsv \
    candidate.deb sibling-library.deb
```

The equivalent CLI options are `--archive-config` and `--scratch`.
`archive.example.json` explicitly selects the public Debian Forky main archive and its public distribution keyring.
Copy and change that file to match the package's declared runtime archive.
Additional public archives need their own explicit public keyring and source entry.
Workstation APT sources, pins, authentication, trust stores, hooks and installed status are excluded by an early `APT_CONFIG` bootstrap.
Missing configuration blocks qualification.
The repository publisher inherits these two variables and runs this gate before copying or signing new native or architecture-independent packages.
Foreign packages retain the publication contract's native-execution exclusion and produce an explicit unqualified-execution message.
That message does not certify their runtime behavior.

The JSON file is a nonempty list of objects with `uri`, `suite`, `components` and `keyring`.
HTTPS public sources and explicit `file:` fixture archives are accepted.
A `suite` ending in `/` is an exact path, a flat repository such as NVIDIA's CUDA repository, and its `components` are empty, as [sources.list(5)](https://manpages.debian.org/testing/apt/sources.list.5.en.html) says; any other suite needs at least one component.
The optional `architectures` list limits a source to those architectures, as the Architectures option of sources.list does; a context with no source left is refused.
Credentials in URLs and arbitrary APT configuration directives are rejected.
For an immutable Debian snapshot use its timestamped URI, for example `https://snapshot.debian.org/archive/debian/20261025T000000Z`, the intended suite and `"check_valid_until": false` when the Release date has expired.
This option changes Release freshness checking only.
Signature and package hash checks remain mandatory.
The public keyring is copied into scratch and its hash is recorded.
No private key or workstation signing setup is needed.

APT starts from an empty scratch status database and solves the exact candidate with its explicitly supplied edition siblings available through a scratch-generated local index.
Its solver handles alternatives, epochs, Debian revisions, versioned Provides, architecture qualifiers, Architecture all, conflicts and Multi-Arch rules within the selected architecture.
Recommends and Suggests are excluded, but for one narrow case of the link gate: an ELF file whose every missing library is shipped by a package that its own package's Recommends names is resolved again with those Recommends installed, and noted (linkcheck.py; Debian Policy 7.2: Recommends lists "packages that would be found together with this one in all but unusual installations").
Local package versions are pinned and the candidate file is requested exactly, so archive packages cannot silently replace edition inputs.
The APT preferences that the supplied edition packages ship then apply, as on an installed edition, which has its policy packages before any other edition package (the image installs the NVIDIA driver lock first).
They are the files each supplied package ships directly in `/etc/apt/preferences.d`, as its control members name them: its conffiles ([deb-conffiles(5)](https://manpages.debian.org/testing/dpkg-dev/deb-conffiles.5.en.html); Debian Policy 10.7.3 makes every file shipped in `/etc` a conffile) and the files of its md5sums ([deb-md5sums(5)](https://manpages.debian.org/testing/dpkg-dev/deb-md5sums.5.en.html)), which list the others (sparky-stereo-apt before 20261031.1 shipped its pins without declaring them conffiles).
So the gate reads each input's small control member, lists the data of only a package without md5sums, and opens the data of only the packages that ship such a file.
APT parses `/etc/apt/preferences` first and then `preferences.d` in lexicographic order, and the first specific record that matches a version decides its priority ([apt_preferences(5)](https://manpages.debian.org/testing/apt/apt_preferences.5.en.html)), so the gate's exact pins, in the first file, still decide every supplied package.
The shipped files are copied under their own names, and APT ignores a name outside its naming convention, as it does on an installed system.
Two active policy packages shipping one file name are refused, as dpkg refuses the second.
Policy packages that conflict with another supplied package are alternatives, not universal edition policy.
The gate identifies those owners using binary Conflicts and Provides, in both directions, with version and architecture matching.
It tries conditional policy subsets in increasing size and deterministic package order; ordinary nonconflicting policy always applies.
For each attempt it explicitly requests every enabled policy package at its supplied version and forbids every disabled policy package in that solve.
APT then checks the candidate's complete dependency closure with strict pinning and Conflicts still enforced.
This makes a selected policy real: a pin cannot qualify a package while its owner cannot be installed with that package.
It also avoids a circular bootstrap: a module can require a firmware version that APT cannot select until its lock's pin is active.
An unrelated package takes no conditional policy unless its dependency solve needs one.
A failed subset is retained in `case-*/policy-attempts.json` with its solver log; failure of every subset refuses the case.
Space, timeout and other execution errors stop immediately, rather than being treated as a different policy choice.
Under a selected alternative policy the gate gives no pin of its own to a supplied package that policy's records name, so those records order it as they do on an installed system: the first specific record that matches a version decides its priority ([apt_preferences(5)](https://manpages.debian.org/testing/apt/apt_preferences.5.en.html)), and the other stack's supplied versions no longer outrank the lock.
The archive may then supply such a name, as on an installed system.
When the selected plan uses a name an alternative policy pins, the case is solved again under each other alternative policy it can be installed with, and every one must succeed (`case-*/policy-checks.json`).
A policy is skipped, with the reason recorded, when it conflicts with the candidate, with a package of the plan that is not a policy owner, or with a policy owner the plan needs in every case (a Depends group with one alternative).
A failure under any other policy is a failure of the case.
This is what lets an exact dependency take an archive version that is not the newest: APT's solver takes only the candidate for an exact dependency (apt 2.9.17, "Reject all non-candidates outright for strict pinning"), so `nvidia-kernel-open-dkms-stereo3d`'s `firmware-nvidia-gsp (= 615.71.09-2)` resolves from the CUDA repository only with sparky-stereo-nvidia-driver-lock's pin, as on an installed edition (ORDER 329).
APT's `--no-strict-pinning` would solve it without the lock, but an installed system does not, so the gate would pass what a person's APT refuses.
Each case records the files it applied, their packages and hashes, in `case-*/preferences.json` and in `resolution.json`.
Only siblings selected by the dependency solver contribute files, and those selected packages must be coinstallable and dependency-valid.
The scratch local index is trusted only for the explicitly supplied files whose identities and hashes are recorded; public archive indexes still require signature verification.
The publisher supplies the selected native and architecture-independent edition packages as that local universe, including libraries already present in the destination pool.
The optional `--siblings-file` accepts further authoritative edition `.deb` paths, one per line.
`--previous-siblings-file` supplies the previous edition snapshot, including its unchanged dependencies.
The publisher generates that file from the existing destination indexes and pool before any copying or signing.
For an indexed destination it checks prior package identities, byte sizes and SHA-256 against those indexes, and binds the indexes to the existing Release hashes.
Missing or changed prior archives, indexes or Release files block instead of silently omitting a known predecessor.
`--previous-dir` can instead supply a retained coherent previous cohort and still selects the newest lower candidate version with Debian version ordering.
Each side offers one authoritative version per sibling package; an ambiguous mixture of historical sibling versions is rejected with a request for a single snapshot.
Missing or incompatible previous inputs block qualification and are identified as a previous-edition dependency failure.
The candidate replaces only its own same-name entry in its side's universe.
Identical unchanged inputs share their verified content-addressed bytes across both sides.
A predecessor whose executable or runtime libraries do not resolve in the qualified environment cannot establish a passing baseline.

By default, each architecture gets separate APT state and one frozen signed-index view for candidate and predecessor comparisons.
The explicit [archive-transition rule](#a-dated-view-for-an-archive-transition) below is the only exception for a predecessor; the candidate always stays in its frozen view.
Downloads use APT's selected URL, signed size and SHA-256, then independently check the archive control identity against the signed index before extraction.
Each case asks APT for the signed records of all its downloaded identities together, `apt-cache show NAME:ARCH=VERSION ...`, at most 1024 identities and 128 KiB of arguments per call.
A record already read is reused for the rest of the run for the same identity and SHA-256 under the same local index digest: the public indexes are frozen for the architecture's context, and the local index is the only other source APT reads.
With several arguments apt-cache skips an absent one silently and exits 0 unless it finds none (exit 100, `E: No packages found`), and it retries an absent name containing `.` as an unanchored regular expression that prints other packages' records.
So every record is matched to its own Package, Version and Architecture, never by its position in the output, and only that exit 100 with no output counts as nothing found.
A download without a record of its identity is refused by name; a record whose SHA256, Size, Depends, Pre-Depends, Provides, Conflicts, Breaks or Multi-Arch differs from the downloaded control is refused; a disk floor reached while asking APT remains a space refusal.
When a later solver line fails, the downloads before it are checked first, so the refusal reported is the first one in solver order.
Supplied archive identities and hashes are frozen without copying the offered universe.
A shared immutable local index contains metadata and source links only, and records each offered input in `universes/<hash>/universe.json`.
The original source files must remain available and unchanged during qualification.
Only selected archive bytes enter the shared scratch `sha256/` cache, once per hash, and are reverified before extraction.
Cached copies are read-only and have distinct inodes from source archives; source modes and bytes are never changed.
A corrupt cache entry blocks the gate and names the entry to remove before retrying.
Each comparison retains configuration, signature-verification logs, signed metadata and its hashes, solver decisions, dependency controls, exact identities, URLs, byte sizes, hashes and execution commands.
See `metadata.json`, `case-*-solve.log`, `case-*-signed-index-N.log`, `case-*/signed-index.json` (the log holding the record each download matched), `case-*/resolution.json`, `case-*/execution.jsonl` and `case-*/root-files.jsonl` below the reported scratch directory.
A comparison has at most two live qualified roots, and releases them after retaining file hashes and symlink inventories, including when a runtime check fails.
The low-level `Archive.qualify` API returns a qualifier whose `close()` records the inventory and releases its root; a third live qualifier is refused.
These are qualification evidence, not packages to publish.
Scratch is persistent and private to the invocation owner; remove completed run directories when their evidence is no longer needed.
The floors default to the house floors (ORDER 638): 1 GiB on the root filesystem, and for the scratch the floor of its own disk (1 GiB on the root filesystem, 2 GiB on another); a raised floor applies, the larger one when scratch and root share storage. A floor below 1 GiB is refused.
`--min-free-gib` / `SPARKY_LC_MIN_FREE_GIB` and `--root-min-free-gib` / `SPARKY_LC_ROOT_MIN_FREE_GIB` can raise these floors.
The gate reserves the impending write against both floors conservatively because bind mounts and overlay filesystems can share physical storage despite reporting different devices.
Checks occur before public-key copying, input caching, index construction, downloads, archive members and each 1 MiB write chunk.
APT state operations require an additional 256 MiB guard and are monitored while running; initial index refresh also reserves 1 GiB per configured source.
These are per-invocation guards, not a reservation against concurrent work by other processes.
Space refusal blocks the gate and leaves prior publication bytes unchanged.
Metadata grows with the number of comparisons, while offered archive payloads and successful roots do not accumulate per case.

The extractor reads package data only and resolves absolute symlinks relative to the new root.
It rejects path escapes, differing overlapping files and special files.
It also recognizes bounded static package-diversion forms in authenticated `preinst` bytes, without executing the script.
The complete script must be `/bin/sh`, `set -e`, an install-or-upgrade guard, the supported commands and `exit 0`.
One form loops over literal absolute paths with `dpkg-divert [--quiet] --package NAME --add --rename --divert "$variable.suffix" "$variable"`.
The loop variable is lowercase, the suffix is literal, and `NAME` must equal the archive's package identity.
The other form contains consecutive literal `dpkg-divert` commands, optionally preceded by `mkdir -p DIRECTORY` for an exact literal destination parent.
A directory command must precede its diversion; unrelated directories, unsafe paths, variables, options and additional shell operations are refused.
Blank lines, whole-line comments and the supported indented continuations are allowed; other commands, dynamic paths and shell forms cannot authorize a redirection.
All selected declarations are collected before extraction, so package ordering does not decide which payload wins.
As in dpkg, the declaring package keeps the original path and other packages' files go to the diversion target.
Both payloads retain their bytes and modes; hardlinks within another package follow that package's diverted file.
Duplicate owners, chained mappings, occupied destination paths, traversal and diversions of nonregular files or through new symlink parents are rejected.
An occupied destination is rejected even when its bytes match, rather than guessing its ownership.
`diversions.json` records applied declarations with archive/script hashes and unmodeled scripts before extraction, including on a later collision failure; successful `resolution.json` carries the same information.
Unrecognized scripts remain unexecuted, as before, and grant no collision exception.
For example, a package's protective `--no-rename` operations and conditional filesystem repair are still unmodeled maintainer effects.
If such effects are needed to resolve a collision or provide a runtime file, qualification still fails; a separate installed-runtime proof is required.
The regression oracle uses real `dpkg-divert` with an explicit scratch `--root`, never the workstation's administrative database.
The filesystem uses the merged `/usr` layout.
The loader is the interpreter from the qualified packages and uses their matching libc.
The gate passes `--inhibit-cache`, binds that root alone, clears the environment, drops capabilities, and isolates user, PID and network namespaces.
Absolute RPATH, interpreter defaults and explicit loader search paths consequently resolve inside that root.
`LD_LIBRARY_PATH`, `LD_PRELOAD`, desktop variables and workstation files cannot supply a missing runtime library.
Loader tracing with `LD_WARN` and `LD_BIND_NOW` retains unresolved-symbol checks, including the TORCS dropped-NEEDED regression.
Smoke programs also use immediate binding.
Library-only imports legitimately supplied by their application remain informational without a predecessor.
Lost stereo imports still block and lost NEEDED entries remain informational when resolution succeeds.
A stereo call retired on purpose: a source that stopped calling a stereo function by design (the call moved to another function) declares it in `debian/sparky-lean-retired-stereo-imports`, one line a symbol: the name exactly as `nm -D` prints it, white space, the reason.
An import counted as stereo only for the version it is bound to (Mesa's libgallium is linked with `--default-symver` and named after the package version, so `nm -D` prints `dri_create_image@libgallium-26.2.8-2+stereo3d1+lc1.so`) is declared with that version, as the previous build's `nm -D` printed it; the gate lets through exactly that token or the bare symbol, and a line naming the symbol bound to another version leaves the block.
`lean.debhelper` writes the declaration into the lc1 manifest of every archive of the source (`retired_stereo_imports`, a table of symbol and reason), which the control marker binds like the rest of the manifest.
The link gate never reads the source's file: at the build and at publication alike it asks the archive, notes each recorded import in the log and blocks every other lost import.
A manifest whose record has a row without a reason, or a name that is no stereo symbol, is refused wherever it is loaded, and a record edited after the build no longer matches its marker.
Static ELF files are inspected without requiring a dynamic loader, independently of locale.
A static-pie executable (no interpreter, no NEEDED, `DF_1_PIE`; qemu-user's programs) is static too; a library without NEEDED is still traced.
An ELF file of another machine in an `Architecture: all` package under `/usr/share` is guest data (QEMU's firmware), recorded as a note and never traced (ORDER 340).
Every other ELF file of another machine fails with "ELF machine does not match", as before.

The gate does not implement foreign execution, cross-architecture dependency roots, non-glibc loaders, maintainer-script effects, or package configuration services.
The static diversion form described above is the sole modeled preinst effect.
An explicit dependency on an unavailable architecture fails resolution; it is never satisfied by a host package.
Archives with dependencies that require an unprovided edition package fail until its exact `.deb` is supplied.
Packages whose runtime requires maintainer-script-generated files may need a separately qualified runtime fixture; this extractor does not fabricate those effects.
A headless smoke check establishes loader startup only, not GUI functionality, hardware behavior or application correctness.
An unavailable namespace runner blocks the check even when the predecessor fails identically.

Focused offline regression tests use a disposable signed fixture archive with explicit compiler-runtime input files.
Their synthetic signing key is unrelated to release signing.
The publication regressions invoke the real publisher only on disposable fixture repositories with explicit synthetic keys.

```sh
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS
TMPDIR=/path/to/private-test-scratch PYTHONPATH=sparky-os \
    python3 -m pytest -q sparky-os/lean/tests/test_linkcheck.py sparky-os/lean/tests/test_archive.py \
    sparky-os/lean/tests/test_archive_publication.py
```

APT configuration loading and scratch path controls follow [apt.conf(5)](https://manpages.debian.org/testing/apt/apt.conf.5.en.html).
Dependency relationships are interpreted by APT according to [Debian Policy chapter 7](https://www.debian.org/doc/debian-policy/ch-relationships.html), rather than a new package-name parser.

Native debhelper builds can pass the same edition snapshots as the CLI with
`SPARKY_LC_SIBLINGS_FILE` and `SPARKY_LC_PREVIOUS_SIBLINGS_FILE`, each naming a
newline-separated list of readable archives. The embedded link gate reads these
files before qualification; an unreadable list fails the build and removes its
outputs. `SPARKY_LC_MIN_FREE_GIB` and `SPARKY_LC_ROOT_MIN_FREE_GIB` set its disk floors.

## A dated view for an archive transition

By default both sides still use the candidate's frozen signed indexes.
When the public archives moved under an already published edition, an explicit pair of options enables a second view:

```sh
--previous-archive-config /path/to/publication-sources.json \
--previous-published-at 2026-11-19T07:05:00Z
```

The second source list has the same archives, suites, components, architecture restrictions and public signing keys, in the same order.
Its URIs may point to dated archive snapshots or a retained signed mirror.
Debian must use `https://snapshot.debian.org/archive/debian/TIMESTAMP` (or `debian-security`).
The changed archive's snapshot timestamp and signed Release Date must be no later than the supplied publication instant.
APT authenticates each InRelease with its explicit Signed-By key.
The gate additionally binds every retained Packages target to its own InRelease SHA-256 and size, checks its frozen bytes, and compares signed Origin, Label, Suite and Codename across views.
Every configured archive must be represented.
It records the complete metadata, dates and hashes in `predecessor-views.json`.
Expired freshness can be disabled in the source configuration, but authentication and hashes cannot.

An unrelated archive lacking a dated signed copy may use the candidate's exact frozen index with `--previous-archive-policy /path/to/search-evidence.json`.
That JSON names the publication instant and `candidate_frozen`, keyed by the one-based source-list position.
Each entry binds `uri`, `suite` and three `searches`: `official-mirrors`, `retained-baseline`, and `archive-search`.
Each search records `result: no-dated-signed-copy`, a substantive `summary`, and nonempty `files` containing `path` and `sha256` for the actual retained search results.
The gate checks the cutoff, archive identity, search categories, outcome and every evidence-file hash.
This is an evidence-bound search result, not a claim that software can prove worldwide nonexistence.
The gate then checks InRelease and every Packages hash equal the candidate view, and that no solver-named package belongs to this archive's authenticated indexes.
Package names appearing in the solver's dependency chain are attributed too, not only its terminal cause.
Ambiguous names occurring in multiple indexes conservatively name every such archive.
An implicated archive with only a later index still blocks.
An unchanged candidate index whose signed Date already precedes publication needs no absence exception.

The previous edition's exact sibling universe is tried in the candidate view first.
No selected candidate identity may be present in that previous snapshot or either public archive view.
Only a complete APT dependency-solver refusal is eligible for the dated or mixed retry.
Every conditional-policy attempt must record its terminal unsatisfied relation or conflict.
An unavailable external provider is judged by that provider, not solely by the package carrying the relation; the checked publication-time absence rule below applies even when its owner is taken.
The gate retains the complete logs and hashes and names those external owners in `dated-predecessor-eligibility.json`.
APT's preceding request chain is not the terminal cause: it necessarily includes the predecessor that was requested.
Unknown diagnostic forms, a missing provider belonging to either edition set, download failures, signature failures, extraction failures, space refusals and link failures do not authorize the publication-time absence exception.
The parser accepts APT's terminal conflicting-assignment diagnostic and its classic unmet-dependency rows; ambiguity fails closed.

The dated or mixed retry uses only the unchanged previous sibling snapshot.
It must solve, link and pass applicable start probes there; failure in both views blocks unless the publication-time absence rule below proves that no usable baseline existed.
The previous build's narrow Recommends probe also stays in its chosen view.
The candidate always solves, links and starts in the candidate view, with the existing regression checks unchanged.
Every input result identifies its predecessor view and each archive’s view, reason and InRelease hash; the successful summary counts dated and mixed baselines. A mixed-view solver refusal retains every attempt and identifies the named packages and archives.
A dated baseline is not a substitute candidate dependency or a waiver of a failed candidate start.
The signed offline tests cover the current-view refusal, dated success, failure in both views, a snapshot after publication, candidate contamination, an external cause that is itself taken, key mismatch, changed metadata, and the existing missing-library regression.


## Keep the publication's archive views

Pass `--archive-evidence /path/to/pool-evidence/archive-views` to retain the candidate's authenticated view for each architecture.
The gate copies every InRelease and Packages file plus the public signing keys, with an archive-view.json and SHA256SUMS; it independently verifies each Packages hash against InRelease and each copied file against its source.
It never hard-links an archive input.
Check `sha256sum -c SHA256SUMS` in every architecture directory and retain the complete successful gate log beside the record.
The publication step must copy this evidence directory into the round's supply-chain record before the round goes online, then verify its sums there.
The archive-view record identifies inputs; it does not by itself certify a successful whole-pool gate.
A round published without its archive views cannot later serve as a dated predecessor for an archive that moves; an independently authenticated snapshot service is then required.

## A published predecessor already uninstallable at publication

A relation owner can be one of the selected candidate names while its missing provider is wholly external.
Publication here is the previous round's: a build first published in an earlier round and carried unchanged may have been installable then.
The opt-in historical mode checks concrete Package names and virtual Provides in the candidate set, the full previous edition set, and every authenticated Packages index of both views.
A name that the candidate set or the previous edition set carries or provides is never absent, even when its version cannot satisfy the relation.
An edition-owned provider therefore cannot enter this exception.
A name that only outside archives offer is unmet as well when the relation is versioned and no version offered in either view meets it.
The versions of a name are those of the packages called so and those at which a package provides it, `Provides: NAME (= VERSION)` (Debian Policy 7.5); a provide without a version meets no versioned relation.
With an archive in the view that has only a later index, a versioned relation is never unmet: that archive cannot show what it offered then.
The edition's sets are the ones supplied, the candidates and the previous edition's packages; a package the edition retired before the previous round stands only in the older published tree of the dated view and counts as outside there.

After a complete current-view solver refusal, the gate walks only mandatory single-alternative Depends and Pre-Depends through matching previous-edition controls from the requested predecessor.
The walk passes through a package of an outside archive only where the solver has no choice: no other package provides the name in either view, both views hold the same single version of it with the same relations, and that version meets the relation.
The relation at the end of the path belongs to a previous-edition package that has a successor among the candidates.
The path is read from the control fields; the missing relation at its end must be named by a retained solver attempt.
For a name still offered at other versions that support is APT's own terminal for that previous input: `2. OWNER[=VERSION] Depends NAME (RELATION)`, `but none of the choices are installable:`, `[no choices]`; a version the terminal prints must be the previous input's.
A terminal that lists choices, a row of the chain before it, another version of that package and another relation on the same name are not that support.
Other conditional-policy attempts are retained too, including a final mutually conflicting policy combination.
It does not use a missing dependency of an unrelated previous package as evidence about this input.
The predecessor is then solved again with its unchanged siblings in the authenticated dated or mixed view.
A dated success remains a real baseline; it never enters the no-baseline case.
A dated failure qualifies as already uninstallable only when it confirms the same required external relation: its name absent from every provider set in both views, or offered only by outside archives at versions none of which meets it.
The unchanged-index archive exceptions still require their search records, equal signed bytes, and no solver attribution to those archives.

The evidence records the requested input and predecessor, publication instant, required relation path, previous input hashes, all attempts and their full lines, both authenticated index views, and the same-name candidate relation owner's replacement dependencies and their actual provider package/version identities.
For a versioned relation no offered version meets, the row also holds `relation` and `offered_versions` for both views, and the summary prints them.
The result says `predecessor view=uninstallable-at-publication`.
The candidate must qualify in its current view and pass the existing baseline-free link checks and its own start probes in full.
The previous build's own files are still read, without its dependencies: a stereo import this build lost is a finding, and a library it no longer needs or a dependency it no longer names is a note, as with a baseline.
What only a resolved predecessor can show is judged without it: a program's unresolved symbol or missing library is a finding outright.
No predecessor failure excuses a candidate failure.
The summary lists these repairs under `published predecessor not installable at its publication`; the round description names them as repairs of already published breakage.

## A published pin on an outside package that moved

A published package of ours can depend on one exact version of a package that only an outside archive carries.
The AAC codec does: `pipewire-bluez5-codec-aac 1.6.9-2+aac2+lc1` Depends on `libspa-0.2-bluetooth (= 1.6.9-2)`.
When the outside archive moves to another version, the published package stops solving in the candidate view, and its rebuilt successor is in the candidate set.
The relation's owner is then one of the candidate names, while nothing in the candidate set caused the refusal.
The gate takes the dated view for such a predecessor, and for every package whose path reaches it, when all of these hold for every retained attempt that names a candidate owner:

- every owner of the terminal refusal is an exact previous-edition input;
- every relation of the terminal is a versioned Depends or Pre-Depends;
- no package of the candidate set or of the previous edition set carries or provides the relation's name;
- no version of that name in the candidate view's authenticated indexes meets the relation;
- a version of that name in the publication view's authenticated indexes does.

The versions of a name are those of the packages called so and those at which a package provides it, `Provides: NAME (= VERSION)` (Debian Policy 7.5); a provide without a version meets no versioned relation.

The dated solve that follows must still succeed, and it is then a real baseline: the comparison and the predecessor's start probes run in full.
A pin on a name the edition itself carries stays a refusal.
A pin that neither view meets is not this case: that predecessor could not be installed when the previous round was published either, so the section above checks it.
Its successor gets no baseline when that section's conditions hold (a required path, a successor of the relation's owner among the candidates, the terminal in both views); otherwise it stays a refusal.
The evidence (`dated-predecessor-eligibility.json`) records each such relation as `moved_outside_relations`, with the versions found in both views.

Symptom (round r1127a, row 933): `predecessor failure is not exclusively outside the candidate set` for the codec and for the two metapackages that depend on it, after 386 inputs.
Cause: the rule read a candidate-named owner as a cause inside the candidate set, unless the relation's name was absent from every index; a name that is present at another version was not considered.
How it was found: the rehearsal on the 123 changed packages did not hold the codec's successor as a gate input, so the same refusal was attributed outside the candidate set there and took the dated view; the official run takes every package new to the destination.

Symptom (row 1323, the round after r1215a): the same refusal for `marble-maps`, whose pin is `qt6-webengine-private-abi (= 6.11.2)`, after Debian's Qt WebEngine went to 6.140.0.
Cause: the versions compared were only those of packages with that name, and no package is called `qt6-webengine-private-abi`; the versions it is provided at were not read.
How it was found: the rehearsal of the whole official list, with `--collect-predecessor-stops`; Marble's own build had passed its gate, which asks for no published predecessor.

Use `--collect-predecessor-stops` for a complete inventory of uncovered predecessor-eligibility refusals.
Each refusal is printed and retained in `predecessor-stops.json`; checking continues with the next input and the invocation exits 1 if any remains.
`uninstallable-predecessors.json` holds every input covered by the checked absence rule.
A candidate link failure, space refusal or initialization failure still stops normally, and neither an incomplete run nor an uncovered refusal prints a passing whole-pool result.
Without the option the gate still stops at its first refusal.
The signed offline controls cover default-mode refusal, absent external-provider success, both edition-owned provider refusals, dated provider success using a real baseline, continuation after an uncovered stop, and a real missing-library candidate regression that still fails without a baseline.
They also cover a versioned relation that no offered version meets, directly and through a previous-edition package, an exact pin on a provided name that neither view provides at that version, the same relation with a version that met it at publication (a real baseline), and the name carried by either edition set at a version that does not meet it (a refusal).
They cover a required path through the one outside package both views hold, the two cases where that package is a choice (another version in one view, an alternative beside the relation), an archive with only a later index in the view (a refusal), and a lost stereo import found without a baseline.

APT's classic unmet-dependency block names its owner once, on its first row, and aligns that package's other unmet relations under it.
A later row supports the required path only when it is a mandatory relation of that owner and APT says of it `but it is not installable`, its plain statement that nothing provides the name.
A row that is merely `not going to be installed`, a further alternative, a recommendation, another package's row and anything after the block do not.

Symptom (round r1208a, row 1127): `release blocked: 1 uncovered predecessor eligibility stops after 185 inputs`, the input `obs-studio 1:33.0.3`, `predecessor does not solve in the dated/mixed view`, after 184 passes and eight hours.
Cause: the published `obs-studio 1:33.0.1` Depends on `libdatachannel0.24 (>= 1:0.24.6)`, a name deb-multimedia had replaced by `libdatachannel0.25` before the previous round, so it was absent from every provider set in both views; APT listed it on the ninth row of the block, and only a block's first row was read, so the absence rule never applied.
How it was found: the stop's own record in `predecessor-stops.json` (every attempt's lines), then the name searched in both views' signed `Packages` files.
A rehearsal's count of passes must come from each input's `predecessor view=` line: with `--collect-predecessor-stops` a stop is printed and the run goes on, so "no `release blocked` after it" is not a pass (the same stop stood in the lane's rehearsal log and was counted as passed).

Symptom (round r1229a): `release blocked: 7 uncovered predecessor eligibility stops after 35 inputs`, in a round that repairs two packages a fresh machine could not install: six inputs with `predecessor does not solve in the dated/mixed view` and `marble-maps` with `predecessor failure is not exclusively outside the candidate set`.
Cause: the published `libheif-plugin-x265` Depends on `libx265-217 (>= 1:4.3)`; deb-multimedia, whose `1:4.3-dmo1` met it, had dropped the library before the previous round, Debian still offered the name at `4.3-3` then, and nobody offers it now. The published `marble-maps` pins `qt6-webengine-private-abi (= 6.140.0)`, and Debian's Qt WebEngine provided `6.140.1` in both views. The absence rule counted a name as present whatever its version, and the classic row for it says `not going to be installed`, so the support had to come from the terminal, which names that package with `=VERSION` when an outside archive carries a package of the same name.
Both builds were first published in an earlier round, when deb-multimedia's `1:4.3-dmo1` and Qt WebEngine's `6.140.0` still met them.
One input, `marble`, reaches the plugin only through Debian's `libkf6xmlgui6`, an outside package, where the walk used to end.
How it was found: each stop's record in `predecessor-stops.json`, then every version of the two names read from the signed `Packages` files of the last three rounds' views.
A round that repairs a published package nobody can install is rehearsed against this check before its tree is built: the stop costs a whole first part otherwise.
The rehearsal takes its siblings from the round's own selection, one version of each package; with every file of the source folder the check stops on `conflicting supplied package` before it reaches the rule.

Symptom: a published Perl binding requires an ABI name that neither the current nor its own publication-time signed indexes provides, while the successor depends on the ABI those indexes actually provide.
Cause: the old binding was already uninstallable when published; its relation owner having a successor does not make the absent external ABI an edition package.
Fix: establish the absence in both complete views, retain every solver attempt and qualify the candidate with no usable baseline.
Found by: the first solver attempts named the old ABI, the last named conflicting driver policies, and the signed Packages records identified the current runtime's newer Provides.

## No baseline available from the predecessor's archives

With `--allow-unavailable-baseline`, a current-view predecessor solver refusal may identify an archive whose publication-time signed index cannot be recovered.
The existing archive-policy search evidence must establish that absence, and the complete solver attempts must attribute the failure to that archive.
The gate first tries the unchanged predecessor in the candidate view; a successful solve always remains the baseline.
It never substitutes a later implicated archive or relaxes its authentication to manufacture a historical baseline.
Instead it records `no-baseline-available`, the implicated archives, publication instant, every attempt and the authenticated views and search evidence.
The candidate receives no inherited-failure allowance: it must independently install, link and start in the candidate's frozen view.
This is distinct from proof that a predecessor was already uninstallable at publication, which requires both views to exist.
Without the option, the earlier refusal is unchanged.
The controls include a candidate with a real unresolved library, which still fails in this mode.

## A disk floor met with packages checked side by side

The packages of one invocation are checked side by side, one worker a processor, and share the scratch disk; each worker holds at most two unpacked roots.
A package that meets a disk floor there is not refused.
Its worker rests two minutes, so the room it gave back goes to the packages still being checked, and the package is checked again once the others of its pass have ended, with half as many side by side; this repeats down to one at a time, where a floor is the refusal it always was.
The packages that fitted keep their results, and results are still printed in the plan's order, each when every package before it has one.
The log says `a disk floor was reached with packages checked side by side; N of them, from NAME on, are checked again M at a time`.

Symptom (round r1208a): the first floor sent every later package to a single process, 70 metapackages one at a time for 3 h 54 min on an idle machine, on a disk that held three of them side by side.
Cause: the switch was all or nothing, and twelve metapackages side by side need about 56 GB of scratch (a metapackage's closure is 520 to 1560 packages, unpacked twice).
The real remedy is still room: give the scratch a solid-state disk whose free space covers the side-by-side peak before the gate starts.
Each package's lines are flushed when its check ends, so the log's last line is the gate's clock.

## Bound reuse after a gate rule changes

Use `--reuse-manifest`, `--reuse-seed` and `--suite-record` only with a complete prior inventory and retained signed views.
The manifest binds every prior passing result to its candidate and predecessor SHA-256, all original sibling inputs, the old gate's complete Python modules and smoke table, and both authenticated archive views.
The gate restores the retained indexes by copy, authenticates each InRelease with its configured archive key and checks each Packages file against its InRelease before solving anything.
It refuses changed keys, source configuration, metadata bytes, result records or original packages.
The suite record binds the passing whole-toolkit log to the current gate code.
Changed packages and the conservative transitive reverse dependency set, including alternative relations, recommendations, conflicts and virtual providers, always run fresh.
An input without a passing prior record also runs fresh.

A deterministic sample of 24 otherwise reusable inputs runs first under the new code, with at least four mixed baselines and every publication-time-uninstallable baseline.
The seed, selected names, old and new code hashes and dependency closure are retained.
Every sampled verdict must match its previous findings, notes and predecessor class.
Only then may unchanged comparisons reuse their bound passing records.
Every row of `bound-verdict.json` says fresh or reused and carries its input, view and code binding; reused rows additionally name the whole-suite and sample certification.
All fresh failures are collected, and a failed sample refuses reuse rather than hiding its disagreement.
Exit zero requires one successful verdict for every input and unchanged package and code hashes at completion.
The signed integration fixture checks fresh and reused rows together; other controls reject changed bindings, incomplete sample coverage and a failed suite.

Symptom: a proof rerun meets archive movement rather than a candidate regression, while hundreds of already completed comparisons remain identical.
Cause: some publication-time third-party indexes were never retained, and a changed gate rule invalidates unconditional reuse of old results.
Fix: record the unavailable baseline explicitly, require every candidate check, then certify bound reuse with the full toolkit suite and a reproducible fresh sample.
Found by: reading every predecessor solver attempt, attributing its packages to signed archives and comparing complete comparison inputs.

### Rerun a complete gate on retained signed views

`check-link --archive-view CONTEXT --previous-archive-view DATED_CONTEXT` exposes the same authenticated retained-index loader used by bound reuse for an entirely fresh run.
Each context has metadata.json and its state/lists files; source configuration, archive keys, file hashes and sizes, InRelease signatures and signed Packages hashes are rechecked.
The dated option still requires the explicit predecessor configuration, publication instant and applicable mixed-view policy.
Neither option changes candidate solving, linking, starts or predecessor eligibility.
Do not combine them with --reuse-manifest, which already binds both views.
This prevents a fresh whole-pool run from refreshing third-party archives after the preparation froze them.
An altered retained index and a candidate with an unavailable dependency both remain refusals.
