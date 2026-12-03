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
- `[OpenRGB] LightsAtLogin`: `restore` (the default: the lights come back as they were when the session ended, kept through OpenRGB's own "Load Profile on Open") or `openrgb` (OpenRGB's own setting as the person left it). "Off" is put back by the entry, whatever colours OpenRGB shows, and kept only once OpenRGB has set colours: it starts every device black and most of its drivers never read the lights' own colours.

## Build and test

`build.sh` is the package recipe (debhelper, Lean Code's `+lc1`): in the build guest through `tools/recipe-in-guest/recipe-in-guest.sh`, which gives it the authored source (`SOURCE_DSC`) and the link gate.
`build-in-rig.sh IMAGE WORK` (with `DOCKER_HOST` and `CONTAINER_IDS`) configures, builds, runs the tests and installs into `WORK/install` inside a container of the rig image, after writing the ten catalogues from `tools/make-po.py` and checking every extracted string against them.

- `tests/protocoltest.cpp`: the SDK's packets, OpenRGB 1.0's controller blocks and its notices, recorded from its server (`tests/fixtures`, protocol 6 and 4).
- `tests/openrgb-sdk.py`: an independent SDK client (`state`, `set`, `save`, `load`, `record`, `notices`, `animate`, `settings`) used by the proofs to read what OpenRGB holds.
- The Plasma login proofs: skill stereo-proof-rig, `scripts/by-the-clock/` (the idle measurement, the switches across logins, the pictures).

## Licence

GPL-2.0-or-later, like OpenRGB, so it can be offered to OpenRGB's or KDE's projects later.
