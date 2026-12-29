# PipeWire GStreamer camera formats

The edition's PipeWire is Debian testing's pipewire (now 1.6.12-1, versions.sh) with
three patches on top and nothing else changed: 1.6.12-1+stereo3d3+lc1 (the
third, below; +stereo3d3 ships the four files both architectures share as authored,
`pipewire.service`, `pw-jack`, `pw-v4l2` and `spa/utils/cleanup.h`, through the Lean Code
payload preservation plan, so our i386 twins install over Debian's pair: queue row 1119,
lean/LC-PACKAGES.md). Debian's
GStreamer adapter drops multiview mode, flags and view count in both directions.
The owning adapter now carries the public mode values (including temporal and
separated modes), fixed negotiated flags and view count, without changing any
pixels or dimensions. The public values of both APIs are checked at compile time.
Unconstrained flag sets do not become a fixed format; partial flag-mask negotiation
and temporal buffer metadata are not established by the camera's side-by-side tests.

It retains Debian's source packaging and applies the ordinary Lean Code preparation
and release check. Kamoso depends on its gstreamer1.0-pipewire binary.

The build-input projection leaves the sources Doxygen reads for pipewire-doc as
written (build.sh, `--preserve-source`): the examples, whose `[title]` and `[code]`
comments are the markers of Doxygen's snippets, and the spa and pipewire headers it
documents and shows as source pages, and the nine src/pipewire/*.c files whose
definitions it names by line ("Definition core.c:410"). Projected, they gave tutorials
with empty code fragments, pages of lean code (the 1.6.9-2+stereo3d1+lc1 stage of
2026-11-23 has them) and line references a line or more off in upstream's file; with
the plan, pipewire-doc's pages are Debian's. Check: the file-by-file comparison with
Debian's build of the same version, or
`grep -c 'pw_init</a>(&amp;argc' usr/share/doc/pipewire/html/page_tutorial1.html` in
the unpacked pipewire-doc (1, where the empty fragment gives 0). Doxygen's own 40
warnings for snippet markers that upstream's examples do not carry stay, as in
Debian's build.

## Building

- amd64: `SPARKY_LC_ARCHIVE_DIR=... build-amd64.sh WORK [PREVIOUS_DIR]` runs build.sh
  in a Debian testing container (PREVIOUS_DIR: Debian's amd64 and all build of the
  same version, for the link gate).
- i386: `build-i386.sh WORK AMD64_OUT PREVIOUS_DIR` builds every architecture-dependent
  package from the amd64 build's +lc1 .dsc with `dpkg-buildpackage -B` and ends with
  check-twins.py. The libraries are Multi-Arch: same and Steam's and Wine's 32-bit
  sets install them, so the twins ship in the same round as amd64.
- Upstream's own tests run in both builds (Debian's rules run `meson test`), among
  them the GStreamer format cases of src/gst/test-gstpipewireformat.c.

## Red and green

- `tests/format-red-green.sh STOCK PATCHED OUT` compiles tests/multiview-format.c
  and upstream's test-gstpipewireformat.c with each tree's gstpipewireformat.c:
  multiview-format red on Debian's tree (112 of 112 rows), green on ours, and every
  upstream case green on both. 108 rows are the twelve public modes with nine flag
  sets; four rows are the shape of 1.6.12's conversion code (below).
- A live source and consumer check the actual plugin boundary: a GStreamer
  pipewiresink that publishes side-by-side caps, read by pipewiresrc and by an
  independent native PipeWire reader. Neither substitutes for buffer-level proof of
  temporal or separated video: Kamoso publishes one complete side-by-side pair.

## When Debian moves PipeWire

1. Read Debian's packaging change (debian/ of both sources): build.sh edits
   debian/rules by exact text and stops when that text is gone.
2. Search upstream for each patch (below) and diff upstream's two releases on the
   files each patch touches. "The patch applies" is not "the patch is right".
3. Set versions.sh, renew source.sha256 from the new source checked with dscverify,
   refresh the patches, run the red and green, then build amd64 and the i386 twins
   from one recipe commit.

1.6.9 to 1.6.12, read on 2026-12-04: Debian added libpipewire-0.3-modules-extra and
libspa-0.2-modules-extra (1.6.11-1) and dh-exec, and left the rules lines build.sh
edits as they were. Upstream's 1.6 branch rewrote the adapter's format code under
patch 0001: e98f04b9 (Wim Taymans, resolution bounds), f7623429, 90ddb7e6, 04f0d3ff
and e5789049 (Viorel Cernateanu: a fraction that does not fit, the preferred value
of a choice, caps normalized before conversion with a new test, 32-bit modifiers).
So a list of modes now arrives as one format per mode, a choice of sizes becomes one
structure per size, a range is given with its preferred value first and a stepped
range carries its step. The multiview conversion needed no change for that shape;
the four interaction rows of tests/multiview-format.c prove each case.

## +stereo3d14: the published source rebuilt against libcamera 0.8

Debian testing moved libcamera to 0.8 (libcamera0.8 0.8.0-4; libcamera0.7 left every archive) and rebuilt its pipewire
of the same source as the binNMU 1.6.12-1+b1. The published +stereo3d13's libspa-0.2-libcamera names libcamera0.7, so
an installed system keeps it and a new one (an image) cannot install it. `make-source-14.sh` makes
1.6.12-1+stereo3d14+lc1 from the published source with `repo/lc-successor.py --in-place` (only the changelog changes);
`release/build-from-lc-dsc.sh` builds it for amd64 and i386 from that one .dsc, and the AAC codec follows at
1.6.12-1+stereo3d14+aac2+lc1 (`../pipewire-bluez5-codec-aac/build.sh 1.6.12 1.6.12-1+stereo3d14+lc1`). versions.sh
still names the recipe's own generation, +stereo3d13.

## +stereo3d15: the published source rebuilt against ONNX Runtime 1.32

Debian testing replaced libonnxruntime1.23 with libonnxruntime1.32 (onnxruntime 1.32.0+dfsg-2) and rebuilt its pipewire
of the same source as the binNMU 1.6.12-1+b2. The published +stereo3d14's libspa-0.2-modules-extra (amd64) names
libonnxruntime1.23, so a new system cannot install it, nor anything that depends on it (sparky-stereo-audio and the
edition's metapackages), and an installed one keeps GStreamer updates back. `make-source-15.sh` makes
1.6.12-1+stereo3d15+lc1 from the published source as `make-source-14.sh` does; `release/build-from-lc-dsc.sh` builds it
for amd64 and i386 from that one .dsc, and the AAC codec follows at 1.6.12-1+stereo3d15+aac2+lc1
(`../pipewire-bluez5-codec-aac/build.sh 1.6.12 1.6.12-1+stereo3d15+lc1`). The i386 modules-extra never depended on
ONNX Runtime (debian/control leaves it out there). The recipe's next generation of its own is +stereo3d16.

## Upstream search

On 2026-11-23 (PipeWire master 9638bb38ced9) and again on 2026-12-04 (master
4dfae311fd0a, branch 1.6 6e9fde0d9fa0, tag 1.6.12 d3069f761fe7): no commit, merge
request or issue converts the multiview fields in the GStreamer adapter. Issue
matches for "multiview" (#3763, #2389, #198) concern documentation and older
plugin failures. Open merge requests touching gstpipewireformat.c: only !2489
(BGRA 1010102 mapping). Wim Taymans is the original adapter's author.

## Installed JACK examples

The two examples link PipeWire's JACK extensions, but the install step formerly
removed their build-tree run path. Debian pipewire-tests 1.6.9-2 then loaded
jackd2 and video-dsp-play failed at jack_get_video_image_size. Both examples now
keep an install RUNPATH to the configured libjack_path. This changes neither
the system JACK provider nor any other installed test's search path.

Debian intentionally excludes the private JACK libraries from dh_makeshlibs.
A SONAME-bearing library in another binary package without dependency metadata
makes dpkg-shlibdeps fail; --ignore-missing-info would hide that error. Instead,
the existing pipewire-jack.shlibs.local map is also used for pipewire-tests,
generating pipewire-jack (= ${binary:Version}). The same invocation explicitly
selects -Sdebian/pipewire-jack, so dependency analysis reads the staged library,
which has no generated shlibs file and is otherwise absent from its search roots. The noinsttest build profile
still excludes that package. No dependency check is suppressed. A pw-jack
wrapper would leave the installed ELF itself broken and change its invocation;
a global ld.so.conf entry would change unrelated JACK clients. RUNPATH keeps
the intended choice local and retains the ordinary LD_LIBRARY_PATH override.

Read-only search on 2026-11-23: PipeWire master 9638bb38ced9, Salsa
debian/master febdaec30c03 (1.6.11-2), both meson paths, merge requests and
issues for video-dsp-play, JACK examples, jack_get_video_image_size and
install_rpath; Debian SOAP package searches and all 120 current/archived pipewire subjects.
No matching fix was found. The examples/meson.build path does not exist;
the targets live in src/meson.build, unchanged since before 1.6.9. MR !2270
(2025-02-02) fixes includes, !3079 (2026-10-24) SPA types; issue #4832
(2025-08-04) concerns video rendering, #3811 (2024-01-25) builds without udev.
None repairs this installed library selection. The original JACK examples
and library are by Wim Taymans. The local install-path repair is by
Daniel Campos Ramos. On 2026-12-04 both files are unchanged in 1.6.12 and on
master since then, apart from a60c4c7f9a91 (Brad Smith, 2026-11-19, include paths,
master only), and no merge request or issue names the fix.

Starting the installed video example without a connected source exposed its
second defect: JACK supplies an audio-sized silence buffer, but the example
reads a complete 640 by 480 float RGBA image from it. GDB placed the out-of-bounds
read in process(), line 90. The same example patch keeps event handling alive
but waits for a connected input before reading an image, and checks the buffer
pointer. This is an example fix, not a claim that the JACK video extension's
general buffer negotiation is qualified.

## A param result is never a completion (patch 0003)

impl-link and impl-node completed their work queue for every result a node emitted with an
asynchronous seq. A param enumeration of a client-node's port is answered through the same node
hooks with the seq its caller chose, from a counter of its own. When that number equals the seq of
the ping a link waits on, the wait ends before the client answered: at the renegotiation of a
stream whose producer allocates the buffers (KWin's screencast), the link hands the consumer the
skeleton buffers before the producer filled them. client-node logs "invalid memory type 8" (the
negotiated DmaBuf bitmask) for each, KPipeWire logs "invalid buffer type" for every frame, and the
headset's picture stays frozen. Found with the daemon's own log (`PIPEWIRE_DEBUG=2,pw.link:4,
mod.client-node:4`): the pongs for 1073742024 and 1073742026 came 1.7 ms after param results with
the same two seqs had completed the wait. A sync, a command or a buffer use completes with a plain
result or an error, so a param result is no longer taken as one. Upstream (master of 2026-11-20)
routes results the same way; nothing filed there yet.

## Cameras through the video adapter (+stereo3d4 to +stereo3d8)

- Patch 0004: the V4L2 source offers the mode the device holds first (`tests/held-mode-red-green.sh`).
- `-Dffmpeg=enabled` (+stereo3d5): PipeWire's own FFmpeg converter, against the edition's FFmpeg; patch 0005 keeps pwtest's
  intended aborts from the build host's crash collector. On amd64 only since +stereo3d7 (and in +stereo3d8): `debian/rules` chooses it from
  `DEB_HOST_ARCH` (one source and one version for both architectures, as Multi-Arch: same needs; the FFmpeg
  Build-Depends carry `[amd64]`, and the FFmpeg plugins are installed by an `override_dh_install` only where they are
  built). The camera's converter is part of the camera's node inside the 64-bit service and a 32-bit program is a client of
  that node, so the i386 twins are built without FFmpeg, as Debian's are; built with it, every system with PipeWire's
  32-bit library installed 181 more i386 packages.
- Patch 0006: a caller that asks for one format at a time (the video adapter asking its follower) gets each raw format
  with and without a modifier, as a caller asking for all at once does.
- Patch 0007: the adapter reads the follower's formats again before a client negotiates and gives the converter the list
  only when it changed (the same list again announced new formats without end).
- Patch 0008: the converter offers the held mode first, as it is when compressed, then converted; the same format on both
  sides is copied into buffers the link allocates; converted formats carry no modifier; once the follower's formats are
  known the list ends after them, with no raw format of any size (a link tries a client's preferred values first, and a
  GStreamer size range prefers 1x1: Kamoso was given RGBA 1x1). Since +stereo3d8 the outside port with a compressed
  format asks buffers that hold the camera's largest frame (two bytes a pixel, or the follower's own buffer size when the
  other port already has its buffers; the port's own size for Motion-JPEG is one byte a pixel), from its own format alone:
  the video adapter sets the outside port's format and the link allocates its buffers before the adapter negotiates its
  follower, so +stereo3d7, which sized them only once both formats were set, left them at one byte a pixel on a real
  camera. A frame that still does not fit is dropped and said once, never passed on cut.
- `tests/converter-red-green.sh STOCK_V4L2 PATCHED_V4L2 STOCK_VIDEOCONVERT PATCHED_VIDEOCONVERT WORK [SPA_INCLUDE]` runs
  `one-at-a-time.c` (0006), `converter-held-format.c` and `converter-frame-size.c` (0008) on plugins built with and
  without the patches; red on the stock plugins, green on the patched ones (the plugins come from the rig's
  `pw-plugin-build.sh`, or from the packages: +stereo3d6's videoconvert plugin is the stock one for the frame size check).
- The Camera page 0.1.7 makes cameras through the adapter with this converter; the rows are the real-driver rig's
  (skill stereo-proof-rig, uvc-gadget-guest).

## pipewiresrc's needless stream restart (+stereo3d12, patch 0010)

Upstream's 97699d70 by Viorel Cernateanu, carried unchanged: at a reconfigure while the stream runs, pipewiresrc compared its fixed caps with the peer's first structure, which still holds ranges, so it disconnected the stream and connected it again with the format it already had.
In the edition that restart met Kamoso's own pipeline restart after its first frame: the change to NULL deactivated the stream just connected again, its link to the camera never negotiated (`in_active:0` in PipeWire's link log), and `wait_negotiated()` in the streaming thread, which no unlock ends, held the change to NULL and Kamoso's window for pipewiresrc's 30 s timeout.
Measured with the rig's `kamosorepeat` row (skill stereo-proof-rig, uvc-gadget-guest): `negotiation failed after 30.0 s` in GStreamer's pipewiresrc log in 15 of 24 Kamoso runs on the published set (+stereo3d4) and 10 of 24 through the video adapter (+stereo3d11), none of 24 with this patch; the camera started streaming 5 times in a Kamoso run's median with it, 10 and 14 without, and Kamoso's viewfinder no longer crashed on a buffer removed by the reconnect (3 crashes in the 24 runs through the adapter, none with the patch).
The remaining case, a pipeline set to NULL while pipewiresrc negotiates its very first connect, still waits for the timeout; upstream's master has no change for it.

## pipewiresrc's borrowed MemPtr frames (+stereo3d13, patch 0011)

Cryolitia PukNgae's open merge request 3117 (commit 7e1c8a2e), carried and adapted to 1.6.12: pipewiresrc copies a frame whose memory PipeWire lends it (`SPA_DATA_MemPtr`) before handing it on; memory with its own file descriptor (MemFd, DmaBuf) is still shared, and the parent buffer meta is added only when something was shared.
Before it, pipewiresrc wrapped a MemPtr frame's data with no owner and shared it downstream, while the mapping belongs to PipeWire's client node: when the link's buffers are taken away (`port_use_buffers` with none, at a pause or a suspend), `clear_buffers()` frees the mapping and, under the camera node's suspend, the memory block too, so a frame still held downstream points at unmapped memory.
In the edition it struck Kamoso's effect step through the video adapter (the Camera page 0.1.8 makes camera nodes with `node.suspend-on-idle`, and links through the adapter get MemPtr buffers; WirePlumber's own V4L2 node gives DmaBuf, which keeps its own mapping): Kamoso sets its camera pipeline to NULL at each effect choice, the link pauses and the node suspends, and a frame videoflip was still copying faulted at its first byte (`gst_video_frame_copy`, gstvideoflip.c line 1691; caught with gdb in the real-driver rig, the fault address equal to the data pointer pipewiresrc's `on_remove_buffer` reported for that buffer, its mapping freed by `pw_memmap_free` from `clear_buffers` among the last calls before the signal).
Measured with the rig's `memptrhold` row (a frame held downstream while the link stops, then read in place) and `kamosoeffect` row (Kamoso's effect step repeated; skill stereo-proof-rig, uvc-gadget-guest), red and green counts in skill kde-desktop-defaults, references/camera-modes.md.
Upstream's own handling (bb1bb07f, Sanchayan Maity) sends a flush only with `on-disconnect=error` or `eos`; the default `none` sends nothing, so it does not cover this.
