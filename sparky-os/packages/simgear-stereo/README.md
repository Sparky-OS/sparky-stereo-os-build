# simgear

SimGear 1:2024.1.8+dfsg-1+stereo3d1+lc1: Debian testing's own source with six patches (`patches/series`), each unchanged from 1:2024.1.5+dfsg-1.

- 0012 to 0016: what FlightGear's stereo pair needs in the scene library: canvas textures drawn once, compositor passes with their owner and their eye's mask, uniforms and the night mask shared from the centre between the eyes.
- `emesary-publish-recipients-before-notify.patch`: the race told below.

SimGear is a static library: FlightGear is built after it, against this exact version, and the two are published together.

Build: as [glib2.0's](../glib2.0/README.md), with this folder; the package's own tests run in the build.

## The notification race

The source package `1:2024.1.5+dfsg-1+stereo3d4` failed `test_emesary` with
SIGSEGV during the 20 October 2026 Lean Code migration. The affected authored
header and test had been retained unchanged by the source projector.

The first notifier incremented `receiveDepth` before publishing pending
recipient changes. Another notifier could then read the vector while it was
being modified. The patch holds the existing lock across entry and publication;
`Receive()` calls remain outside the lock. The mutex is recursive because a
registration callback can synchronously notify the same transmitter.

A first repair using a nonrecursive mutex introduced a deadlock in that callback
case. A control test passes on the original source, times out on the first repair,
and passes with this patch. That regression is included in `test_emesary`.

Qualification for `1:2024.1.5+dfsg-1+stereo3d6+lc1`:

- The existing stress test, shortened only in its two base iteration constants
  (9,999,999 to 9,999; still 220 threads and 90 threaded iterations), produced
  11 ThreadSanitizer race warnings on the original implementation. The corrected
  implementation completed with no sanitizer warning and exit status zero.
- The full, unshortened package suite passed all 50 tests.
- The native source projection, binary payload hashes and required HR companion
  passed the Lean Code package checks.

This repair has not been submitted upstream.
