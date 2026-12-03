# sparky-stereo-lights: the lights by the clock

A Plasma applet in the system tray, in the Hardware group beside volume and networks: the lights that OpenRGB controls, their profiles by name, on and off, and OpenRGB itself.
It never opens a device: it speaks only to OpenRGB's own SDK server on this computer (127.0.0.1, the port from OpenRGB's settings, 6742 by default), so OpenRGB stays the one owner of the lights.
When OpenRGB is not installed there is no entry; when it is not running, or runs without its server, or finds no lights, the entry says so in the person's language and offers the one thing to do.
Queue row 602, milestone 1: no Debian packaging yet.

## Build and test

`build-in-rig.sh IMAGE WORK` (with `DOCKER_HOST` and `CONTAINER_IDS`, the file its container's ID is recorded in) configures, builds, runs the tests and installs into `WORK/install` inside a container of the rig image (the edition's Qt, KDE Frameworks and Plasma), after writing the ten catalogues from `tools/make-po.py` and checking every extracted string against them.

- `tests/protocoltest.cpp`: the SDK's packets and OpenRGB 1.0's controller blocks recorded from its server (`tests/fixtures`, protocol 6 and 4).
- `tests/openrgb-sdk.py`: an independent SDK client (`state`, `set`, `save`, `load`, `record`) used by the proofs to read what OpenRGB holds.
- The Plasma login proof: skill stereo-proof-rig, `scripts/by-the-clock/prove-lights.sh` (red on the published set, green with this entry; the verdict per act).

## What it needs from the rest of the edition

`sparky-stereo-hardware`'s `openrgb-session` starts OpenRGB with `--server`.

## Licence

GPL-2.0-or-later, like OpenRGB, so it can be offered to OpenRGB's or KDE's projects later.
