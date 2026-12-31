# abseil

abseil 20260817.0-1+stereo3d1+lc1: Debian testing's own source with two patches, built for amd64 and i386 from one source package.
`Multi-Arch: same` requires equal versions of the library in both architectures, and Wine's 32-bit set reaches it through libgphoto2, libgd3, libavif and libgav1.

## Patches (`patches/series`)

- `i386-vdso-entry-nop.patch` (ours): on the edition's amd64 kernel, the 32-bit fast-syscall vDSO entry begins with `0f 1f 00` where its `int $0x80; ret` alternative was removed.
  The unwinder's decoder and its interrupted-PC window start after that padding; the legacy prologues and checks remain.
- `timeout-tests-representable-future.patch`: upstream's [c521584590af](https://github.com/abseil/abseil-cpp/commit/c521584590af5291ca576e625525c3b16ba05c8b), which release 20260817.0 does not have.
  An infinite-timeout test's moving lower bound passed the 32-bit time limit; the timeout implementation is unchanged.
  Debian leaves that test out on i386; with the patch it runs again (`prepare.py`).

The runtime package's name carries the release: programs built on 20260526 keep `libabsl20260526` and are not served by this package.

## Build

```sh
packages/debian-successor/make-source.sh packages/abseil-stereo DEBIAN_SOURCE_DIR SOURCE_OUT
SPARKY_LC_ARCHIVE_DIR=GATE SPARKY_LC_PREVIOUS_DIR=PUBLISHED_DEBS \
	release/build-from-lc-dsc.sh SOURCE_OUT/*.dsc amd64 sparky-lc-migration:20261020 PUBLISHED_TREE OUT-amd64      # then i386
packages/network-manager/check-twins.py OUT-amd64 OUT-i386
```

The builds run abseil's own test suite on each architecture; do not disable these tests to obtain packages.
Revisit this override when Debian supplies a coherent pair with the unwinder's fix.
