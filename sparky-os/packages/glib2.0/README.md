# glib2.0

glib2.0 2.90.3-1+lc1: Debian testing's own source with Lean Code, and no patch of ours.

The edition carried one patch on 2.90.1, upstream's commit 4301b49671 by Thomas Hebb (GLib issue 4078: a deadlock in `GNetworkMonitorNetlink`'s `can_reach_async()` that kept GeoClue from starting).
GLib 2.90.2 has it (merge request 5460, "Backport !5418"), so the patch is gone.
The package stays in the edition because a system on it has GLib's packages in both architectures at our version, which our repository's priority prefers to Debian's newer one: without a successor those systems would stay on 2.90.1.

`lean-preserve.json` keeps 32 public headers as written: `g-ir-scanner` records each declaration's line in `GLib-2.0.gir` and `Gio-2.0.gir`, and `gi-docgen` turns the lines into the source links of the reference pages.

```sh
packages/debian-successor/make-source.sh packages/glib2.0 DEBIAN_SOURCE_DIR SOURCE_OUT
SPARKY_LC_ARCHIVE_DIR=GATE SPARKY_LC_PREVIOUS_DIR=PUBLISHED_AMD64_DEBS SPARKY_DEB_BUILD_OPTIONS=nocheck SPARKY_DEB_BUILD_PROFILES=noudeb \
	release/build-from-lc-dsc.sh SOURCE_OUT/*.dsc amd64 sparky-lc-migration:20261020 PUBLISHED_TREE OUT-amd64
# i386 from the same .dsc: PUBLISHED_I386_DEBS, i386, sparky-lc-migration:20261020-i386, OUT-i386
packages/network-manager/check-twins.py OUT-amd64 OUT-i386
```

`noudeb`: the installer's `libglib2.0-udeb` is not built, because its udeb dependencies cannot be solved with the .deb packages in one link-gate root, and the edition's installer does not use it.
`tests/deadlock-reproducer/run.sh` is the deadlock's test, against the installed library.
