#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
export HOME=/work/home ANDROID_HOME=/work/emulator-sdk ANDROID_SDK_ROOT=/work/emulator-sdk ANDROID_AVD_HOME=/work/avd ANDROID_USER_HOME=/work/home/.android XDG_RUNTIME_DIR=/work/xdg
mkdir -p "$HOME" "$ANDROID_AVD_HOME/sd762-api28.avd" "$ANDROID_USER_HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
ln -sfn /opt/sd762/emulator-sdk /work/emulator-sdk
sed 's/^hw.lcd.width=.*/hw.lcd.width=1080/;s/^hw.lcd.height=.*/hw.lcd.height=2340/' /config.ini > /work/avd/sd762-api28.avd/config.ini
printf 'avd.ini.encoding=UTF-8\npath=/work/avd/sd762-api28.avd\ntarget=android-28\n' >/work/avd/sd762-api28.ini
exec /work/emulator-sdk/emulator/emulator -avd sd762-api28 -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader -accel on -memory 2048 -cores 2 -camera-back emulated -camera-front emulated -port 5580 -no-metrics -prop qemu.camera.hal3=1 > /work/emu.log 2>&1
