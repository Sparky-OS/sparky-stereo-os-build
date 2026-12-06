
## A phone's screen: transmission size and automatic mode (+stereo3d13, row 1034)

`prepare-source-13.sh PUBLISHED_12_DIR OUT TOOLKIT` takes the published +12 closure (round r1204b's pool) and adds `overlay-stereo3d13/`'s three patches: `KScreen::Output` carries the transmission size (empty for automatic), the panel's bound, the size sent and automatic mode through clone, apply, the serializer and the backend launcher; the Wayland backend reads them from `kde_output_device_v2` 32 and sets them with `kde_output_configuration_v2` 30 (a screen in automatic mode is given no mode); `kscreen-doctor` has `output.NAME.transmissionSize.WIDTHxHEIGHT|automatic` and `output.NAME.automaticMode.enable|disable`.
The source Build-Depends on plasma-wayland-protocols +stereo3d15, checks its two requests at configure time, and lists the ten new symbols at +stereo3d13.
`build-13.sh` takes build-15.sh's seven arguments of plasma-wayland-protocols with the protocol's +15 package as EXTRA.
