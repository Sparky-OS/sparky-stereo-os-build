
## A phone's screen: transmission size and automatic mode (+stereo3d13)

`prepare-source-13.sh PUBLISHED_12_DIR OUT TOOLKIT` takes the published +12 closure (round r1204b's pool) and adds `overlay-stereo3d13/`'s three patches: `KScreen::Output` carries the transmission size (empty for automatic), the panel's bound, the size sent and automatic mode through clone, apply, the serializer and the backend launcher; the Wayland backend reads them from `kde_output_device_v2` 32 and sets them with `kde_output_configuration_v2` 30 (a screen in automatic mode is given no mode); `kscreen-doctor` has `output.NAME.transmissionSize.WIDTHxHEIGHT|automatic` and `output.NAME.automaticMode.enable|disable`.
The source Build-Depends on plasma-wayland-protocols +stereo3d15, checks its two requests at configure time, and lists the ten new symbols at +stereo3d13.
`build-13.sh` takes build-15.sh's seven arguments of plasma-wayland-protocols with the protocol's +15 package as EXTRA.

## How intense a screen's colours are (+stereo3d14)

`prepare-source-14.sh PUBLISHED_13_DIR OUT TOOLKIT` takes the published +13 closure (round r1208a's pool) and adds `overlay-stereo3d14/`'s three patches: `KScreen::Output` carries the colour intensity (`colorIntensity`, 1 as the colours are, 0 grey, up to 2) and its capability `ColorIntensity` (the protocol's 0x2000000) through clone, apply, the serializer and the backend launcher, with a serializer test; the Wayland backend binds the output device registry at 33, reads the value from `kde_output_device_v2`'s `color_intensity` event and sets it with `kde_output_configuration_v2`'s `set_color_intensity` (31) for an output with the capability; `kscreen-doctor` has `output.NAME.colorIntensity.PERCENT` (0 to 200) and prints `Color intensity: N%`.
The source Build-Depends on plasma-wayland-protocols +stereo3d16, checks `set_color_intensity` at configure time, and lists the three new symbols at +stereo3d14.
`build-14.sh` takes build-13.sh's seven arguments with the protocol's +16 package as EXTRA.

## The brightness read, and a doctor that ends (+stereo3d15)

`prepare-source-15.sh PUBLISHED_14_DIR OUT TOOLKIT` takes the published +14 closure and adds `overlay-stereo3d15/`'s two patches: `ConfigSerializer::deserializeOutput()` reads `brightness`, which the writer emits since 6.4.0, with a test that sends the written configuration over the session bus; `kscreen-doctor` prints why on stderr and exits 1 when it gets no configuration.
`build-15.sh` takes build-14.sh's seven arguments; EXTRA is an empty folder when everything it builds on is published.

## The tool's own road, and a service that loses nothing (+stereo3d16)

`prepare-source-16.sh DIR_OF_15 OUT TOOLKIT` takes the +15 closure and adds `overlay-stereo3d16/`'s three patches.

- `kscreen-doctor` connects to the compositor `WAYLAND_DISPLAY` names and, when it answers, runs on Qt's wayland platform whatever `QT_QPA_PLATFORM` says: libkscreen then reads and sets the screens in the tool's own process. Without such a compositor, or with another backend named in `KSCREEN_BACKEND`, it goes on as before; `KSCREEN_BACKEND_INPROCESS=0` still asks the screen service. The platform asked for stays second in the list, for a system whose Qt lacks the shell integration (libqt6wlshellintegration6).
- The reader knows the five other keys the writer puts into an output: `autoRotatePolicy`, `ddcCiAllowed`, `edrPolicy`, `iccProfilePath` and `maxBpc`. A test sends each written key on its own.
- The configuration carries every setting the backend compares, as the program read it or changed it (custom modes, colour profiles and their sources, brightness overrides, SDR gamut, colour power preference, dimming, sharpness, automatic brightness, backlight modulation, and the capabilities) in a top-level map, `outputSettings`. A library without it reads the configuration as before: it skips a top-level key it does not know.
- The service answers a configuration without `outputSettings` with an error, and the library does not send a change to a service that gave none: either would set what is missing back to its default. This lasts from the update to the next login. `kscreen-doctor` exits 1 when a change was not applied.

`kscreen-doctor -j` prints the new map beside `outputs`, which is unchanged.
The patches of +12, +13 and +14 come again from their overlays, with the same lines of code.
`build-16.sh` takes build-15.sh's seven arguments.

## A change asks the service first (+stereo3d17)

`prepare-source-17.sh DIR_OF_16 OUT TOOLKIT` takes the +16 closure and adds `overlay-stereo3d17/`'s three patches.

- `SetConfigOperation` asks the service for its configuration before every change, and judges on that answer: without `outputSettings` the service is older than the library, and the change is refused with the sentence of +16. +16 judged on whether an earlier read had been answered, so a program whose first operation is a change, and one whose service was started again, were refused by a healthy service.
  The question goes to the service's unique name on the bus, and the change to the same one: a service replaced in between gets neither. A service that had left before it was asked is started once more; one that leaves while it is asked, only since +stereo3d18.
  A call nobody answers ends after about 25 seconds, D-Bus's own time, with `The screen service did not answer`.
- A configuration read from a service without the map, and sent after a newer one took its place, takes the settings it never carried from the new service's answer. A change of one of those settings was put back by this; +stereo3d18 sends it.
- `kscreen-doctor` runs on Qt's wayland platform only where the compositor has screen management (`kde_output_management_v2` and `kde_output_device_registry_v2`); elsewhere it goes on with the platform asked for. A compositor that takes the connection and does not answer within 8 seconds ends the tool with a sentence, exit 1.
- `applying config failed! ...` is on stderr, where the tool's other errors are. `--dpms` acts on the Wayland compositor whatever `QT_QPA_PLATFORM` says, since +16.
- `libkscreen-bin` Depends on the `libkf6screen8` of its own build or a later one (`>=`): its launcher refuses a configuration without the map, which an older library never writes.
- `testEverySettingIsWritten` has a row per setting, for an output with every capability and for one with none, and a failing row for a setting the writer gains without a line in the test.

No public class and no D-Bus method changed. `build-17.sh` takes build-16.sh's seven arguments.

## A change ends with the compositor's answer (+stereo3d18)

`prepare-source-18.sh DIR_OF_17 OUT TOOLKIT` takes the +17 closure and adds `overlay-stereo3d18/`'s four patches and a catalogue patch.

- In a Wayland session the service answers `setConfig` when the compositor has answered: the configuration, or an error with the compositor's reason. It answered at once before, and a refusal was lost. Two changes of Vlad Zahorodnii in libkscreen's merge requests 229 and 279 carry the result, adapted to the release and with what they leave open: a change that waits answers for the one it follows, and a change the compositor does not answer is given up after 20 seconds, so that the next one can be made. The D-Bus method is as it was.
- A change is taken when `SetConfigOperation` starts. It was taken after the service's first answer, and a program whose configuration follows the screens (`ConfigMonitor`) had the old values again by then.
- A screen the configuration names and the compositor does not have is a refusal, `There is no screen with the id ...`, on both roads; so is a compositor that gives no configuration object.
- A configuration read from an older service and sent after a newer one took its place is compared with that reading: what the program changed is sent, and the rest stays as the screens have it.
- A service that stops while it is asked for a backend or for the configuration is started once more and asked again. One that stops with a change in its hands is not asked again: `The screen service stopped before it answered: the change may or may not have been made`. The bus tells a stopped service at once; `did not answer` is said after the 25 seconds only, for a reading too.
- The seven sentences are in `poqm/LANG/libkscreen6_qt.po` for pl, pt_BR, fr, de, es, ja, ko, zh_CN and zh_TW. The compositor's own reason comes as the compositor words it, and `kscreen-doctor`'s lines are English.

Limits, as before this version:

- Each change is the program's whole configuration. Of two programs that each hold their own reading, the second to change sets back what the first did.
- While one change is with the compositor, others wait in the order they were asked for. When it is answered, the last of those still wanted is sent, and its answer is for all of them, also for an earlier one of which nothing was sent (a limit that stands) (+stereo3d19: one that was given up is dropped; before, a third change took the place of the second and the second was made even when its program had been told that nobody answered).
- On X11 no refusal of the X server is reported: apart from a screen the server does not know, which is refused, the backend tells every change as applied, and a failed call is a debug line only.
- After `The screen service did not answer` the change can still be made when the compositor goes on, or when the service itself had stood still with the change already received (seen only with a program that talks to the bus itself).
- Output and mode ids are the service process's own counters: a program that uses the service, and holds its reading while the service restarts and the screens change, can name another screen than it read.
- The 8 seconds of `kscreen-doctor` bound the compositor's first answer only, not the change.
- A caller that gives `kscreen-doctor` less than about 25 seconds can end it before the library's sentence comes.

No public class and no D-Bus method changed. `build-18.sh` takes build-17.sh's seven arguments.

## A given-up change stays given up, and a restart ends the wait (+stereo3d19)

`prepare-source-19.sh DIR_OF_18 OUT TOOLKIT` takes the closure `prepare-source-18.sh` makes and adds `overlay-stereo3d19/`'s five patches and a catalogue patch.

- A change that waits behind another is dropped when its program was told that nobody answered. It was made when the compositor went on, and undid a later change that had been told as applied.
- A change the compositor already has cannot be taken back. The one after it is compared with the screens once more when it is answered, and what the given-up one left different is sent, so "applied" is what the screens have.
- When the compositor restarts with a change in its hands, the change and those behind it end at once with `The compositor restarted before it answered: the change may or may not have been made`, on both roads, and nothing is sent a second time. A session sets `QT_WAYLAND_RECONNECT=1`, so its programs live on; they waited without an end. The screens of the old compositor leave the configuration. This is Ambareesh Balaji's merge request 350 of libkscreen, adapted to the changes with a result each; its first half is also merge request 343, by Zhongli Wu.
- A service that does not reconnect ends with its compositor, and the sentence is that of a service that stopped.
- On X11 a screen the X server does not have is refused with its id. The service ended there.
- A configuration without the settings map is refused only when the Wayland backend is loaded, which is the one that applies the settings. On X11 a program that still runs with the library of before an update keeps its changes.

`testwaylandchanges` is a compositor of its own that stops, goes on and is replaced; `testxrandrchanges` needs an X server and is skipped without one.
No public class and no D-Bus method changed. `build-19.sh` takes build-18.sh's seven arguments, with the published binaries as PREVIOUS.
