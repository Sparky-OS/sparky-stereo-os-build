# Catch says a missing decoder on both screens (row 124)

A phone whose FFmpeg has no H.264 decoder cannot show a Throw, whose picture is H.264.
FreeRDP only warns ("Failed to create h264 codec context", libfreerdp/core/codecs.c) and still offers AVC from its settings (channels/rdpgfx/client/rdpgfx_main.c), so the published Catch accepted the Throw, drew nothing and ended at the 25-second first-picture deadline with "Start the Throw again", which cannot help.

KRDC +stereo3d6 (Catch): before it starts the approved session, Catch makes FreeRDP's H.264 decoder context (`h264_context_new(FALSE)`, the call FreeRDP's own graphics path makes).
Without one it sends `{"action":"capability-missing","capability":"h264-decoder"}` on the paired control connection, stops listening, and says what failed, why and what to do in both eyes and in its window.
Catch keeps the screen on while it listens, receives or shows a sentence: it holds an `org.freedesktop.ScreenSaver` inhibition, which Plasma's screen locker passes to PowerDevil as "change screen settings", because a phone in a headset is never touched and PowerDevil's phone defaults turn the screen off after 120 s on battery (600 s on mains); the Android Flat Headset keeps its screen on for the same reason. The proof is PowerDevil's own list of inhibitions during a Throw; the emulated phone's screen never went dark, so the dark screen itself is not shown. When the phone refuses the inhibition, the window and the waiting scene say so and what to do.
A sentence shown without a picture gets the eye's height and a font small enough to fit it whole; it is laid out once and copied into both eyes at whole device pixels, so the eyes cannot differ by a sub-pixel rounding.

KRdp +stereo3d15 (the desktop): discovery accepts that action on an approved lease, keeps a failed problem in the person's store of sparky-stereo-problems (key `catch-capability:IDENTITY`, message LOCAL2 of `debian/catch-capability-lang`, with the time and the phone's KDE Connect name) and closes the connection, which releases the lease.
The engine's notifier tells the person; the engine renders the sentence in the person's language.
The time is an argument so a later refusal is told again after a dismissal.
KRdp Build-Depends and Depends on sparky-stereo-problems (>= 0.2.4) on amd64, builds the catalogs with `sparky-stereo-problems catalog` and clears its records at removal.

Both catalogues keep the bare name Throw in status and failure lines (Daniel, 2026-11-20); the no-picture notice of row 927 is corrected too.
KRdp +stereo3d13 and +stereo3d14 are row 762's held stages, so this successor of row 927's +stereo3d12 is +stereo3d15.

    SOURCE=krdp SOURCE_DATE_EPOCH=... next-source.sh ROW927_STAGE OUT
    SOURCE=krdc SOURCE_DATE_EPOCH=... next-source.sh ROW124_PRESENTATION_STAGE OUT
