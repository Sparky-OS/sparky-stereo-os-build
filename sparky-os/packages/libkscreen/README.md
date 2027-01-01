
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
Five more keys that the writer emits have no case in the reader: `autoRotatePolicy`, `ddcCiAllowed`, `edrPolicy`, `iccProfilePath` and `maxBpc`.
KWin gives every screen on its DRM backend the capability behind `iccProfilePath`, so a client that reads the service on such a screen is still refused, and says so.
Before those reads are added: the serializer carries no capabilities and not every setting, so a change sent through the service sets what it does not carry back to its default.
A client on Qt's Wayland platform (`QT_QPA_PLATFORM=wayland`) reads and writes in its own process and meets none of this.
`build-15.sh` takes build-14.sh's seven arguments; EXTRA is an empty folder when everything it builds on is published.
