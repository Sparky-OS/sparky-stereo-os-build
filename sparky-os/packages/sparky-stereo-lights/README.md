# sparky-stereo-lights: the hardware entries by the clock

Entries in Plasma's system tray, in the Hardware group beside volume and networks, for programs that already own a device:

- **Lights** (binary `sparky-stereo-lights`, Depends `openrgb`): the lights OpenRGB controls, their profiles by name, on and off, and OpenRGB itself.
  It speaks only to OpenRGB's own SDK server on this computer (127.0.0.1, the port from OpenRGB's settings, 6742 by default), so OpenRGB stays the one owner of the lights.
- **Graphics card** (binary `sparky-stereo-graphics-card`, Depends `lact`): each card LACT controls, with its name, temperature, fan, power against its limit, LACT's profiles and Open LACT.
  It reads only LACT's service socket (`/run/lactd.sock`, LACT's docs/API.md).
- **Hardware** (in `sparky-stereo-lights-common`, with the shared views, the settings page and the ten languages): one entry with a section for each installed job, the person's option instead of one entry per job (the default).

Neither entry opens a device. When its program is not installed there is no entry; when it is not running, runs without its server, finds nothing, or the account cannot reach it, the entry says so in the person's language and offers the one thing to do.
Nothing is read on a timer while the program answers: OpenRGB sends its own notices, LACT is read when the pop-up opens, on hover, and every 2 s only while the pop-up is open.

## Settings (the entry's "Configure…", file `sparkystereolightsrc`)

- `[Entries] OneEntry`: false (one entry for each job) or true (one Hardware entry).
- `[OpenRGB] Server`: OpenRGB's SDK server at login, true until switched off; `sparky-stereo-hardware`'s `openrgb-session` reads it (OpenRGB's own way is `--server` in the "Custom Arguments" of its own "Start at Login"; the edition starts OpenRGB from the hardware layer instead). An autostart entry of the account's that starts OpenRGB is left to start it as it says: OpenRGB's own "Start at Login" (`OpenRGB.desktop`, which OpenRGB rewrites from its settings at every start) or one the person made. The settings page and the pop-up then say which, and where `--server` goes (OpenRGB's "Custom Arguments", or that entry's command), since the switch cannot act on it.
- `[OpenRGB] LightsAtLogin`: `restore` (the default: the lights come back as they were when the session ended) or `openrgb` (OpenRGB's own "Load Profile on Open" as the person left it). An account whose OpenRGB already had "Load Profile on Open" on when the entry first met it starts on `openrgb` (read once through OpenRGB's server; `[OpenRGB] FirstRunRead` is written false at the entry's first meeting with OpenRGB and true when the read succeeds, so a later connection tells a read still owed from an account where 0.2.0 ran); a choice made on the settings page is never changed. Until that read succeeds nothing is written to OpenRGB: a failed read is tried again at the next connection, and an act of the session waits for it (an act of an earlier session is never followed). A setting that could not be read or set is said in the pop-up until a later read or write succeeds (the answer to an act goes when the pop-up opens again; this one stands, since it comes at login or after an act in OpenRGB's window, with the pop-up closed).
  - What OpenRGB's "Load Profile on Open" says is the person's, and reading it changes nothing. With `restore`, the entry writes it only to follow a change of the lights made in a session, recorded as the last act (`[OpenRGB] LastAct`, `LastActProfile`): a profile loaded (from the entry, OpenRGB's window or another client) turns it on with that profile; the lights turned off (the entry's switch, or OpenRGB's own "Lights Off": every device that has a custom mode in it and black, no active profile) turns it off; lights turned on without a profile write nothing, since OpenRGB has nothing to load. A change of the settings writes nothing.
  - "Off" is put back at login by the entry only when the last act turned the lights off and nothing was loaded at OpenRGB's start. What the lights show at a login is a reading, never an act; a device the entry cannot read whole keeps everything as it was.
- "On" is what a person sees: a device is lit when its active mode shows light, per-LED colours that are not black, a colour of the mode's own, random colours, or an effect with no colours (OpenRGB's colour modes, `RGBController/RGBControllerInterface.h` 99-105); dark in a mode its driver names as off ("Off", "Turn Off", "Disabled", "Dark") or black. The switch turns each device off as OpenRGB's own "Lights Off" does (its custom mode, black; a custom mode with colours of its own sent back black), a device without a custom mode in its own off mode, and reads the lights back: a device still lit is named.

## Build and test

`build.sh` is the package recipe (debhelper, Lean Code's `+lc1`): in the build guest through `tools/recipe-in-guest/recipe-in-guest.sh`, which gives it the authored source (`SOURCE_DSC`) and the link gate.
`build-in-rig.sh IMAGE WORK` (with `DOCKER_HOST` and `CONTAINER_IDS`) configures, builds, runs the tests and installs into `WORK/install` inside a container of the rig image, after writing the ten catalogues from `tools/make-po.py` and checking every extracted string against them.

- `tests/protocoltest.cpp`: the SDK's packets, OpenRGB 1.0's controller blocks and its notices, recorded from its server (`tests/fixtures`, protocol 6 and 4).
- `tests/openrgb-sdk.py`: an independent SDK client (`state`, `devices`, `set`, `mode`, `lightsoff`, `save`, `load`, `record`, `notices`, `animate`, `settings`, `watch`) used by the proofs to read what OpenRGB holds and to act on it as OpenRGB's window does.
- The Plasma login proofs: skill stereo-proof-rig, `scripts/by-the-clock/` (the idle measurement, the switches across logins, the pictures).

## Licence

GPL-2.0-or-later, like OpenRGB, so it can be offered to OpenRGB's or KDE's projects later.
