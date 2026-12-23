# The headset stream at 60 pictures a second: KRdp +stereo3d16 and KPipeWire +stereo3d13 (rows 1034, 1036, 1070, 1072)

The Flat Headset's stream from the desktop (KRdp's headset channel, fed by KWin's screencast through KPipeWire) reached about 40 of 60 pictures a second.
Row 1034 measured where they went: KPipeWire dropped one frame in three to a whole-millisecond rate limit, and KWin's pacer sent about 55 of 60 (that one is KWin +stereo3d72's, in `../kwin/`).

KPipeWire 6.7.4-1+stereo3d13, on row 192's staged +12 (`kpipewire/`):

- `r1072-0001`: upstream c1ae0bdd ("VAAPI: give scale_vaapi an explicit output colour standard", pStrikeZ 73), backported into the encoder that serves H.264 and HEVC, in place of ORDER 740's HEVC-only standard, which made Mesa's VA frontend convert the desktop's transfer (row 1072);
- `r1072-0002`: HEVC signals gamma 2.2, the transfer its samples carry (row 1072; the label is the lane's reading, not a recorded design);
- `r1034-0001`: the maximum frame rate kept in nanoseconds with a frame of credit, so a 60 Hz screencast keeps every frame (row 1034).

KPipeWire 6.7.4-1+stereo3d14, on row 1034's staged +13 (`kpipewire/`, `NEXT=14`):

- `r1034-0002`: upstream b33eaf22 ("Rebuild the encoder when the source stream is resized", Nick Haghiri, KPipeWire master);
- `r1034-0003`: upstream 78bb6a42 ("Drop stale frame state when rebuilding the encoder on resize", Nick Haghiri, KPipeWire master).

Without them a phone's or headset's virtual screen that changes mode during a session freezes the picture until the mode comes back (row 1034, trap 16 of skill 3d-to-vr's headset-stream-quality.md): the producer took only the first stream parameters.
Both are upstream's code; the backport only leaves out the two thread helpers the edition's tree already has (row 192) and names the edition's VA-API encoder class in upstream's test.

KRdp 6.7.4-1+stereo3d16, on the published +15 (`krdp/`):

- `order762-paired-tracking` and `order762-local-pose-recovery`: row 762's pose receiver and its local recovery, unchanged from the unpublished +stereo3d14 (they equal commits 47f570b5 and d7702dba of the joined tree, branch order1034-krdp-successor of row 1034's KRdp clone);
- `r1070-0001`: the headset channel keeps HEVC when the graphics capabilities arrive after the receiver's answer (row 1070);
- `r1034-0001`: upstream fe003738 ("VideoStream: Stop waiting for acknowledgements the client suspended", Yury MonZon, BUG 520260, KRdp master), on both of the edition's send paths;
- krdp Depends `libkpipewirerecord6 (>= 6.7.4-1+stereo3d13)` and Breaks `kwin-common (<< 4:6.7.4-2+stereo3d72)`: the stream needs both for 60 pictures a second ("A dependency a designed feature needs is a Depends").

The joined tree builds and passes KRdp's 14 tests with GCC 16.2.0 (`QT_QPA_PLATFORM=offscreen`); the package build runs with `nocheck`, as row 927's did.

    SOURCE=kpipewire SOURCE_DATE_EPOCH=... next-source.sh ROW192_KPIPEWIRE_STAGE OUT
    SOURCE=kpipewire NEXT=14 SOURCE_DATE_EPOCH=... next-source.sh ROW1034_KPIPEWIRE13_STAGE OUT
    SOURCE=krdp SOURCE_DATE_EPOCH=... next-source.sh R1204B_POOL_KRDP OUT
    SOURCE=... SPARKY_BUILD_IMAGE=... BUILD_NAME_PREFIX=... build.sh WORK OUT PREVIOUS_DEBS REPO ARCHIVE EXTRA SIBLINGS PREVIOUS_SIBLINGS

`next-source.sh` decides what is packaged: it makes the source package, and `build.sh` only builds what it is given.
Whoever makes a generation calls it, in a container with the packaging tools and no network, and its OUT is then `build.sh`'s SOURCE_DIR; nothing else calls it.
Each `SOURCE:NEXT` entry names one generation whole: the base's `.dsc` and its SHA-256 (another base is refused), the new version, `series` (the patches appended to the base's, in this order; one the base already has is refused), `ours` (the patches listed as the edition's in `debian/sparky-provenance-files`), `control` (`before|after` changes of `debian/control`; `before` must stand there exactly once), `symbols` (`PACKAGE|LINE`), `install` and `items`, the changelog's entries.
`install`, new with KPipeWire +27, is for a program or file that no package of the base lists: `PACKAGE|LINE` appends the line to that package's `debian/PACKAGE.install`, copied from the base first, and a line already there is refused.
Its one use is `libkpipewirerecord6|usr/lib/${DEB_HOST_MULTIARCH}/libexec/kpipewire-prepare-card-conversion`, the helper of `r888-0010`; without it the built helper is in no package.
The script ends in `../../repo/lc-successor.py`, which applies the whole series on the base's source, writes the `.dsc` and the `debian.tar.xz`, and prints every file of `debian/` that changed.
One run (KPipeWire +27 on the published +20), its first line, its last patch and its last line, cut at the dots:

    $ SOURCE=kpipewire NEXT=27 SOURCE_DATE_EPOCH=... next-source.sh /base /job/kpw
    /base/kpipewire_6.7.4-1+stereo3d20.dsc: OK
    ...
    Now at patch debian/patches/r888-0019-A-stream-stopped-while-its-source-is-not-streaming-keeps-its-last-frames.patch
    {"source": "kpipewire", "old": "6.7.4-1+stereo3d20", "new": "6.7.4-1+stereo3d27", "mode": "in-place", ..., "changed": ["debian/changelog", "debian/control", "debian/libkpipewire6.symbols", "debian/libkpipewirerecord6.install", ...], ..., "files": ["kpipewire_6.7.4-1+stereo3d27.debian.tar.xz", "kpipewire_6.7.4-1+stereo3d27.dsc"]}

SOURCE_DATE_EPOCH is the last commit touching this folder. KPipeWire is built first: KRdp's build installs its +13 from EXTRA and offers it to the link gate as a sibling, with the published +11 as the previous sibling.
Continuation 14 (`NEXT=17` for KPipeWire on the staged +16, `NEXT=19` for KRdp on the staged +18):

- KPipeWire `r1034-0008`: NVENC's H.264 graph converts with the BT.709 matrix the receivers use and marks it ([MS-RDPEGFX] 3.3.8.3.1); before, swscale's BT.601 shifted every colour (trap 37 of skill 3d-to-vr's headset-stream-quality.md).
- KRdp `r1034-0007`: the headset channel logs the acknowledgement's age and the frames in flight once a second; `r1034-0008`: its window aims at the panel's refresh and grows only while it raises the rate (trap 36). Upstream's b1353b8 (Shouvik Kar) was read as the lead; the channel cannot measure the producer upstream of its own window, so the form is ours.

Continuation 15 (`NEXT=18` for KPipeWire on the staged +17, `NEXT=20` for KRdp on the staged +19):

- KPipeWire `r1034-0009`: NVENC's H.264 and HEVC take the picture converted on the graphics card (`hwupload`, `scale_cuda` with the BT.709 matrix in the stream's range, `pad_cuda` for an odd size) on the encoder's own CUDA device, instead of swscale on the processor; the new `pictureConversion()` signal says where it is converted and why the processor does it when the card cannot (trap 39). The new signal's symbol joins `libkpipewirerecord6.symbols` at +18.
- KPipeWire `r1034-0010`: the conversion is prepared once a process on a thread of its own, the processor converting meanwhile, so no picture waits for the driver to compile `scale_cuda`'s kernels (about 7 s with an empty compile cache); a stream's encoder is made again once it is settled.
- KRdp `r1034-0009`: the person is told once a session through the problems engine (`krdp picture-conversion`, LOCAL6 and LOCAL7 in `catch-capability-lang-add-20`, ten languages) when the processor converts; the first stream the card converts clears it. Depends on KPipeWire +18.

Continuation 16 (`NEXT=21` for KRdp on the staged +20), milestone 3's search:

- KRdp `r1034-0010`: the rule of the automatic transmission resolution in one header (`TransmissionSearch_p.h`): the numbers (60 a second, a frame dropped before the picture is degraded; 30 a second with no frame dropped), the sizes tried (the shapes Display Settings offers, from the desktop's own size down), a window's judgment on what the phone acknowledged; its test `TransmissionSearchTest`.
- KRdp `r1034-0011`: the search in the stream: for an app that takes any size, while the person's Transmission resolution is Automatic, the desktop's size for 2 s after the encoder's 2 warm-up seconds, then each smaller size asked through the stream's size request; "Calibrating auto resolution" (LOCAL8 in `catch-capability-lang-add-21`, ten languages) shown on the headset's own screen by `krdp_headset_osd`, a process of its own (KWin leaves a screencast client's own windows out of its stream); the person's own size read through libkscreen +13 and never changed. Build-Depends libkscreen-dev (>= +13) and Debian's liblayershellqtinterface-dev.
- KRdp `r1034-0012`: while the search measures, the headset channel's window is the smoothed round trip's own size and one frame more (at most 100 ms of frames), so a 2 s window measures the link and the phone, not the window's growth from two frames; afterwards it starts again from two and is judged as before.
- KRdp `r1034-0013`: the line's font shrinks until the line stays within nine tenths of the headset screen's width (the German line passed a 960-pixel split-eye desktop).

Continuation 22 (`NEXT=26` for KRdp on the published +25):

- KRdp `r1034-0026`: a link format the Android app only guessed (its Automatic, descriptor key `linkFormatAutomatic`) is set aside where this server's confirmed descriptor reaches the phone (its own discovery over `ssdp` and `usb`, a descriptor file), and the computer calibrates the transmission as on the native link; over `kdeconnect`, whose reply gives the phone its own descriptor, the guess stays the format; a format the person chose and an older app are unchanged.
- KRdp `r1034-0027`: the encoder's quantiser line per transmission size (`TransmissionNumbers::Lines`), measured per size of the search's ladder with the area shrink and the receiver's enlargement, with a 4-pixel and a 1-pixel pan (and 3 at 3/4), the lowest ceiling over both encoders of the codec; a size between two rows takes the stricter of the two.

Continuation 23 (`NEXT=20` for KPipeWire on the published +19, `NEXT=27` for KRdp on the staged +26, which round r1208a did not take):

- KPipeWire `r1034-0013`: a quantiser ceiling per encoder (`setEncoderMaximumQuantizers`, by FFmpeg's name of the encoder), taken by the encoder that opens from its first picture, an encoder without an entry keeping `setMaximumQuantizer`'s; `encoderOpened` says which encoder opened, at the start and at every restart.
- KRdp `r1034-0028`: the quantiser line per encoder and per size, at no size coarser than +25's (the bench's values capped by it: the ceiling binds only after the steering lowered the target, and the bench's coarser values at 960x540 read a worse worst tenth than +25 on the 6 and 3 Mbit/s links); an encoder no row measured keeps +25's line.

Continuation 24 (`NEXT=28` for KRdp on the staged +27; KPipeWire +20 stays):

- KRdp `r1034-0029`: the headset channel's acknowledgement deadline after the first acknowledgement moves, unchanged, into `HeadsetAckDeadline` (`HeadsetDeadline_p.h`) and the drain's acknowledged bytes into `DrainMeasure`, with `HeadsetDeadlineTest` holding the cases measured in continuation 23 (red on that rule: a first key frame needing 1.5 s at 3 Mbit/s against 1.0 s; a drain of 2318 ms against 1.5 s after a burst of acknowledgements; the drained bytes read across a codec change).
- KRdp `r1034-0030`: the deadline is twice the time the unacknowledged bytes need at the link's measured rate (a delivery rate as TCP's BBR measures it, draft-cheng-iccrg-delivery-rate-estimation: the bytes acknowledged since a frame was written over the longer of its write and acknowledgement spans, the highest of the last 10 s, deliveries under 64 KB only raising it), 1 to 5 s, never less than that time and 1 s more; it does not run while the encoder is held for a drain (at most the drain's 4 s, `DrainWaitMs` now taken from `HeadsetAckDeadline::DrainHoldMs`); the drained bytes are read on the counter they started on, or not used when the codec changed (logged). A phone that stops is noticed within 5 s of its last acknowledgement, or the time the written bytes need at the measured rate and 1 s more when that is longer, plus at most the drain's 4 s.
- KRdp `r1034-0031` (red) and `r1034-0032`: the drain's 4 s excuse the phone once after the last acknowledgement, however many holds follow. Without it a phone that stopped as the search began a drain was noticed 28 s later: every window of the search failed and the next drain held the encoder 0.5 s after the last hold ended (rig row c24-t69-stopdrain6-r28-1, the first build of +28); with it 5.2 s (c24-t69-stopdrain6-tree28b-1).

Credits: pStrikeZ 73 for c1ae0bdd, Yury MonZon for fe003738, Nick Haghiri for b33eaf22 and 78bb6a42.

Row 888, continuation 10 (`NEXT=27` for KPipeWire on the published +20, over row 1309's staged +24):

- `r1309-0001` to `-0003`: row 1309's picture item, unchanged from its stage, with its build dependencies and symbols.
- `r888-0010`: the card's conversion is prepared by a helper process, `kpipewire-prepare-card-conversion` in the multiarch `libexec` folder, not by a thread of the program: NVIDIA's driver compiling on that thread died in `free()` when its program ended meanwhile.
- `r888-0011`: a small NVENC session that is refused turns off NVENC for its own codec only.
- `r888-0012`: every end of a stream is told once (the source gone, a stream that cannot be created), and only an end.
  A stop goes without the frames of an encoder that never gave a packet only after "Encoder produced no output" was told, which takes a full filter queue (50 frames unless the program sets another size); before that the stop waits for them.
  The patch's own header says less exactly "A stop no longer waits for the frames of an encoder that has never given a packet"; it changes with the next generation.
- `r888-0013` to `-0017`: commits of KPipeWire's master since 6.7.4, each with its author: 0241fb3b (George G), ed321774, 4a5f0fb9 and 45d7f2f9 (Harald Sitter), f95f7c04 (Andy Weber).
- `r888-0018`: a stream destroyed after its program's `QCoreApplication` ends too.
- `r888-0019`: a stream stopped while its source is not streaming keeps its last frames.

Row 1301 (`NEXT=31` for KRdp on row 1299's staged +30):

- KRdp `r1301-0001`: the pose channel's MENU_KEY (type 7) as flat-headset's `docs/pose-channel-menu-keys.md` (02818788) defines it: SELECT 3 when the phone's HELLO offers bit 1 with bit 0, SELECT 1 otherwise, and `Session::sendMenuKey()`, one message per key change on the channel's epoch and sequence; KRdp still refuses a MENU_KEY it receives.
- KRdp `r1301-0002`: while a session that chose the keys is live, the computer's game controllers (udev's `ID_INPUT_JOYSTICK=1` nodes through libsystemd's sd-device) are read without being grabbed; Start held with the pad's up or down is the menu's up or down key; one controller at a time; a key changed again within 20 ms is sent only if it still holds; the worker drains the channel in the turn a key was written. Tests `ControllerReaderTest` (pipes) and `ControllerWatchTest` (umockdev, built only where umockdev is installed).

Row 1301, continuation 1 (`NEXT=32` for KRdp on the same staged +30; `catch-capability-lang-add-32` adds LOCAL17 and LOCAL18):

- KRdp `r1301-0003`: KRdp's settings page (System Settings, Remote Desktop) has a Headset section with "Work the headset's menu from this computer's controller", on by default (`krdpserverrc` `[General] MenuKeysFromController`), read by the panel service at every new connection; off, SELECT does not choose the keys and no controller is opened. A key change carries the kernel's time of the change (`EVIOCSCLOCKID`, `CLOCK_BOOTTIME`); changes are sent as each report is taken, so a blip under 20 ms is always a press and a release 20 ms apart; a press on a controller a program made (`/sys/devices/virtual`) within 1 s of the same key's press on a real pad is its copy and is not followed; another person's session in front on a controller's seat (sd-login) releases that seat's controllers until this session is in front again; a controller that cannot be read is kept in `sparky-stereo-problems` (`krdp menu-keys-controller`) and cleared when it can be read or leaves; a refused key change does not drop the turn's others. New rows in `ControllerReaderTest`, `ControllerWatchTest` and `MenuKeySenderTest`, red on `r1301-0002` by behaviour (an interface-only change, kept in the lane's evidence).

Row 1301, continuation 2 (`NEXT=33` for KRdp on the same staged +30; `catch-capability-lang-add-33` gives LOCAL17 and LOCAL18 their final English; Build-Depends gains libsdl2-dev):

- KRdp `r1301-0004`: where Start, up and down are on a controller comes from the desktop's controller table, SDL's game controller database read by `krdp_controller_table` (KRdp's libexec folder, linking libSDL2, so libsdl2-2.0-0 is a new dependency and libsdl2-dev a new build dependency) with SDL's HIDAPI drivers off, never acting on the device, run with a 10 s limit on a thread of its own; a controller the table does not know is read on the kernel's codes, and the journal says which named Start. A program's controller is one under `/sys/devices/virtual/input/` (uinput); a Bluetooth pad through uhid (`/sys/devices/virtual/misc/uhid/`) is real. One `sparky-stereo-problems` record per controller that cannot be read (`menu-keys-controller:BUS:VENDOR:PRODUCT:WHERE`), also for a read failure after the open, cleared when it is read or leaves, when a session ends with it gone, when a phone connects with the switch off and when the panel service starts; LOCAL17 and LOCAL18 in their final English (`catch-capability-lang-add-33`). No session in front (`ENODATA`) is said as that; a program's copy is said once per controller per session; the settings page asks for the server's restart only for a change that needs it. The clock limit: a pose time known within up to 100 ms goes on with its uncertainty, where +32 refused above 10 ms; above 10 ms the journal says so once per session (`STEREO_CLOCK`). New tests `ControllerTableTest`, `ProblemRecordsTest`, `KcmRestartRuleTest` and new rows in `ControllerReaderTest`, `ControllerWatchTest`, `ClockSyncTest` and `PoseStateTest`, red on `r1301-0003` by behaviour behind an interface-only change (kept in the lane's evidence).

Row 1301, continuation 3 (`NEXT=34` for KRdp on the same staged +30; the catalogue as +33's, `catch-capability-lang-add-33`; no dependency changes):

- KRdp `r1301-0005`: the clock bound is the pose socket's one 50 ms (+33 took up to 100 ms, so between 50 and 100 ms KRdp said Active while both pose readers refused every pose); above it the state is Unavailable with TimingUnavailable and the journal says why once (`STEREO_CLOCK`, `TimingLines.h`). The panel session's end reaches the phone as Stopped with no reason, not Error with PermissionDenied. A controller's name reaches the problems engine inside `--details` (`args`), never as a word of its command line (the engine reads a word beginning `--` as an option); bytes that are not UTF-8 become `?`. A session's first listing waits for running table lookups before it clears records; a controller not read for a new reason has its old record cleared. New rows in `ClockSyncTest`, `SessionTest`, `ProblemRecordsTest` (one against the real engine, a pad named `--json`) and `ControllerReaderTest`, red on `r1301-0004` by behaviour (kept in the lane's evidence).
- KRdp `r1301-0006` (+35): a pose whose mapped capture time is not after the last one handed over is dropped and counted in `PoseState`, where the time rule is applied, and the state stays; both pose readers take only a capture time after the last, and +34 handed over the poses that a change of `ClockSync`'s best exchange mapped back (7 of 7175 on a link jittered 2 to 40 ms each way, up to 12.141 ms back). The journal says the first drop of a session and the count at its end (`STEREO_CLOCK`, `OrderNote` in `TimingLines.h`); `ClockSync::map()` is unchanged. A line that says a time is above a limit cuts its figure with as many decimals as it takes to be above it (`msAbove`). New rows in `PoseStateTest` and `ClockSyncTest`, red on `r1301-0005` by behaviour (kept in the lane's evidence).

Row 1323 (`NEXT=36` for KRdp on row 1301's staged +35, which no round took): catalogues only.

- KRdp `r1323-0001` and `catch-capability-lang-set-36`: the six texts +35 had in English in the nine other languages (the settings group "Headset", its switch and explanation in `kcm_krdpserver`; the journal line of the secure headset connection in `krdpserver`; LOCAL17 and LOCAL18 of the journal's catalogue). The base already has LOCAL17 and LOCAL18, so the folder's lines take their place (`catalogue_set_dir`) where the earlier ones were added at the end.
