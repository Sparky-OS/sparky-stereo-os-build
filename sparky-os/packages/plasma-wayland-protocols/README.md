# Stereo element depth protocol

`plasma-wayland-protocols` +stereo3d14 carries the version 7 `element_limit` event with two fixed-point distances for the selected output. The compositor sends the event before `output_width` and closes the group with `depth_limits`. Earlier events keep their wire order.

Prepare the source with `prepare-source-14.sh` from the +13 closure. The sources used for initial qualification have `SOURCE_DATE_EPOCH=1795728008`. The package build runs the virtual stereo contract test and the Wayland scanner suite.

The protocol package is the work of the KDE Plasma Wayland Protocols contributors. The edition's stereo content and depth protocol carries Daniel Ramos's design and implementation.

## A screen's picture at a size of its own (+stereo3d15, row 1034)

`plasma-wayland-protocols` +stereo3d15 gives an output whose picture is sent over a link (a phone's or a headset's virtual screen) a transmission size beside its mode: `kde_output_device_v2` version 32 (capabilities `transmission_size` 0x800000 and `automatic_mode` 0x1000000; events `transmission_size` with the size chosen, 0 0 for automatic, the device's panel and the size sent now, and `automatic_mode`) and `kde_output_configuration_v2` version 30 (requests `set_transmission_size` and `set_automatic_mode`).
The numbers come after upstream's highest (v1.23.0 and master on 2026-12-06: device 26, configuration 22) and after the edition's own (31 and 29).
Prepare the source with `prepare-source-15.sh` from the published +14 closure (round r1204b's pool) and build with `build-15.sh`; the package build runs the virtual stereo contract test, whose `test_transmission_size_and_automatic_mode` fails on +14.
