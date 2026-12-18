#!/bin/bash
# Created by Paweł "pavroo" Pijanowski and Daniel Ramos (Capitain Jack) 2026/10/03
# Copyright 2026 under the GNU GPL3 License
# Last update 2026/12/09
set -euo pipefail
# Both system units name this installed documentation.
install -Dm644 "$HERE/README.md" "$D/usr/share/doc/sparky-stereo-hardware/README.md"
install -Dm755 "$HERE/bin/sparky-stereo-hardware" "$D/usr/bin/sparky-stereo-hardware"
# NVIDIA's i386 libraries when i386 comes after NVIDIA's driver: dpkg's post-invoke hook checks after every dpkg run
install -Dm755 "$HERE/bin/sparky-stereo-nvidia-i386" "$D/usr/lib/sparky-stereo-hardware/nvidia-i386"
install -Dm644 "$HERE/share/dpkg/sparky-stereo-hardware" "$D/etc/dpkg/dpkg.cfg.d/sparky-stereo-hardware"
# thermald stays on an Intel machine that has it from an earlier image (ORDER 43): marked manual once, after the apt run
install -Dm755 "$HERE/bin/sparky-stereo-thermald-manual" "$D/usr/lib/sparky-stereo-hardware/thermald-manual"
install -Dm644 "$HERE/share/systemd/sparky-stereo-hardware-thermald-manual.service" "$D/usr/lib/systemd/system/sparky-stereo-hardware-thermald-manual.service"
# and an Intel machine gets thermald at its first start, without Hardware Setup (row 667); the step keeps its own
# failures in the engine, so no second, generic record
install -Dm644 "$HERE/share/systemd/sparky-stereo-hardware-thermald-first.service" "$D/usr/lib/systemd/system/sparky-stereo-hardware-thermald-first.service"
mkdir -p "$D/usr/lib/systemd/system/sparky-stereo-hardware-thermald-first.service.d"
ln -s /dev/null "$D/usr/lib/systemd/system/sparky-stereo-hardware-thermald-first.service.d/50-sparky-stereo-problems.conf"
# the Cooling page of System Settings for a computer an older Hardware Setup gave to CoolerControl, once, after the apt run (row 790);
# the step keeps its own problems, so the engine's drop-in for every unit stays off
install -Dm755 "$HERE/bin/sparky-stereo-cooling-page" "$D/usr/lib/sparky-stereo-hardware/cooling-page"
install -Dm644 "$HERE/share/systemd/sparky-stereo-hardware-cooling-page.service" "$D/usr/lib/systemd/system/sparky-stereo-hardware-cooling-page.service"
mkdir -p "$D/usr/lib/systemd/system/sparky-stereo-hardware-cooling-page.service.d"
ln -s /dev/null "$D/usr/lib/systemd/system/sparky-stereo-hardware-cooling-page.service.d/50-sparky-stereo-problems.conf"
# the unit the hook starts inside an apt run: it installs them once that run has ended, under the engine
install -Dm644 "$HERE/share/systemd/sparky-stereo-hardware-nvidia-i386.service" "$D/usr/lib/systemd/system/sparky-stereo-hardware-nvidia-i386.service"
# told once: the unit's own step keeps its failure in the engine (with apt's output and the Repair), so the engine's
# handler for every failed service is masked for it by name, as the engine masks it for its own handler (an empty
# OnFailure= cannot remove a dependency another drop-in added: measured with systemd 262)
mkdir -p "$D/usr/lib/systemd/system/sparky-stereo-hardware-nvidia-i386.service.d"
ln -s /dev/null "$D/usr/lib/systemd/system/sparky-stereo-hardware-nvidia-i386.service.d/50-sparky-stereo-problems.conf"
# a Bluetooth adapter that cannot carry voice is told to the person, once, by the engine (ORDER 133): at boot and when an adapter appears or goes
install -Dm755 "$HERE/bin/sparky-stereo-bt-voice-check" "$D/usr/lib/sparky-stereo-hardware/bt-voice-check"
install -Dm644 "$HERE/share/systemd/sparky-stereo-hardware-bt-voice.service" "$D/usr/lib/systemd/system/sparky-stereo-hardware-bt-voice.service"
install -Dm644 "$HERE/share/udev/71-sparky-stereo-bt-voice.rules" "$D/usr/lib/udev/rules.d/71-sparky-stereo-bt-voice.rules"
# packages built for a higher processor level than the machine's are told to the person: after every dpkg run (the hook) and at boot (ORDER 108)
install -Dm755 "$HERE/bin/sparky-stereo-variant-check" "$D/usr/lib/sparky-stereo-hardware/variant-check"
install -Dm644 "$HERE/share/systemd/sparky-stereo-hardware-variant-check.service" "$D/usr/lib/systemd/system/sparky-stereo-hardware-variant-check.service"
# lights and peripherals by detection (ORDER 108, milestone 6): the ids each tool drives, who owns the devices two tools open, OpenRGB with the session
mkdir -p "$D/usr/share/sparky/sparky-stereo-hardware/peripherals"
install -m644 "$HERE"/share/peripherals/*.ids "$HERE/share/peripherals/owners.tsv" "$HERE/share/peripherals/openlinkhub-families.tsv" "$D/usr/share/sparky/sparky-stereo-hardware/peripherals/"
install -Dm644 "$HERE/share/peripherals/62-sparky-stereo-peripheral-owner.rules" "$D/usr/lib/udev/rules.d/62-sparky-stereo-peripheral-owner.rules"
install -Dm755 "$HERE/bin/sparky-stereo-peripheral-owner" "$D/usr/lib/sparky-stereo-hardware/peripheral-owner"
install -Dm644 "$HERE/share/systemd/sparky-stereo-hardware-peripheral-owner.service" "$D/usr/lib/systemd/system/sparky-stereo-hardware-peripheral-owner.service"
install -Dm755 "$HERE/bin/sparky-stereo-openrgb-session" "$D/usr/lib/sparky-stereo-hardware/openrgb-session"
install -Dm644 "$HERE/share/autostart/sparky-stereo-openrgb.desktop" "$D/etc/xdg/autostart/sparky-stereo-openrgb.desktop"
# a newly connected headset or speaker (Bluetooth, or USB) takes the sound and hands it back when it leaves; the script is wanted, not required (ORDER 129)
install -Dm644 "$HERE/share/wireplumber/50-sparky-stereo-new-output.conf" "$D/usr/share/wireplumber/wireplumber.conf.d/50-sparky-stereo-new-output.conf"
install -Dm644 "$HERE/share/wireplumber/sparky-stereo-new-output.lua" "$D/usr/share/wireplumber/scripts/sparky-stereo-new-output.lua"
install -Dm644 "$HERE/share/wireplumber/51-sparky-stereo-bluetooth-computers.conf" "$D/usr/share/wireplumber/wireplumber.conf.d/51-sparky-stereo-bluetooth-computers.conf"
install -Dm644 "$HERE/share/wireplumber/sparky-stereo-bluetooth-computers.lua" "$D/usr/share/wireplumber/scripts/sparky-stereo-bluetooth-computers.lua"
mkdir -p "$D/usr/lib/sparky-stereo-hardware" "$D/usr/share/sparky/sparky-stereo-hardware"
install -m644 "$HERE"/lib/* "$D/usr/lib/sparky-stereo-hardware/"
install -m644 "$HERE"/lang/* "$HERE/share/nvidia-open.ids" "$HERE/share/network-ids.tsv" "$HERE/share/nvidia-open-source.txt" "$HERE/share/rig-devices.json" "$D/usr/share/sparky/sparky-stereo-hardware/"
# NVIDIA's 580 branch (Maxwell, Pascal, Volta) and the older branches, from NVIDIA's 615.71.09 README (nvidia-legacy-source.txt)
install -m644 "$HERE/share/nvidia-legacy-580xx.ids" "$HERE/share/nvidia-legacy-older.tsv" "$HERE/share/nvidia-legacy-source.txt" "$D/usr/share/sparky/sparky-stereo-hardware/"
install -Dm644 "$HERE/share/sparky-stereo-hardware.desktop" "$D/usr/share/applications/sparky-stereo-hardware.desktop"
install -Dm644 "$HERE/share/org.sparky-stereo-hardware.policy" "$D/usr/share/polkit-1/actions/org.sparky-stereo-hardware.policy"
install -Dm644 "$HERE/share/apt/sparky-stereo-gpu-nvidia" "$D/etc/apt/preferences.d/sparky-stereo-gpu-nvidia"
install -Dm644 "$HERE/share/apt/sparky-stereo-gpu-amd" "$D/etc/apt/preferences.d/sparky-stereo-gpu-amd"
install -Dm755 "$HERE/bin/sparky-stereo-live-gpu-notify" "$D/usr/bin/sparky-stereo-live-gpu-notify"
install -Dm755 "$HERE/share/initramfs/hooks/sparky-stereo-live-gpu" "$D/usr/share/initramfs-tools/hooks/sparky-stereo-live-gpu"
install -Dm755 "$HERE/share/initramfs/scripts/init-top/sparky-stereo-live-gpu" "$D/usr/share/initramfs-tools/scripts/init-top/sparky-stereo-live-gpu"
install -Dm755 "$HERE/share/initramfs/scripts/init-bottom/sparky-stereo-live-gpu" "$D/usr/share/initramfs-tools/scripts/init-bottom/sparky-stereo-live-gpu"
install -Dm644 "$HERE/share/autostart/sparky-stereo-live-gpu.desktop" "$D/etc/xdg/autostart/sparky-stereo-live-gpu.desktop"
install -Dm644 "$HERE/share/plasma-env/sparky-stereo-primary-gpu.sh" "$D/etc/xdg/plasma-workspace/env/sparky-stereo-primary-gpu.sh"
# a computer with a tablet mode gets KDE's on-screen keyboard as its default virtual keyboard, as a system default
# the person's own choice stays above (ORDER 567)
install -Dm755 "$HERE/bin/sparky-stereo-has-tablet-mode" "$D/usr/lib/sparky-stereo-hardware/has-tablet-mode"
install -Dm644 "$HERE/share/plasma-env/sparky-stereo-tablet-mode.sh" "$D/etc/xdg/plasma-workspace/env/sparky-stereo-tablet-mode.sh"
install -Dm644 "$HERE/share/tablet-mode/xdg/kwinrc" "$D/usr/share/sparky-stereo-hardware/tablet-mode/xdg/kwinrc"
install -Dm644 "$HERE/share/tablet-mode/xdg/plasmakeyboardrc" "$D/usr/share/sparky-stereo-hardware/tablet-mode/xdg/plasmakeyboardrc"
install -Dm755 "$HERE/bin/sparky-stereo-opengl-default" "$D/usr/bin/sparky-stereo-opengl-default"
install -Dm755 "$HERE/bin/sparky-stereo-nvidia-opengl" "$D/usr/bin/sparky-stereo-nvidia-opengl"
install -m644 "$HERE/share/nvidia-opengl-programs" "$D/usr/share/sparky/sparky-stereo-hardware/"
install -Dm644 "$HERE/share/plasma-env/sparky-stereo-opengl.sh" "$D/etc/xdg/plasma-workspace/env/sparky-stereo-opengl.sh"
install -Dm755 "$HERE/bin/sparky-stereo-weather-default" "$D/usr/bin/sparky-stereo-weather-default"
install -Dm644 "$HERE/share/systemd/sparky-stereo-weather-default.service" "$D/usr/lib/systemd/system/sparky-stereo-weather-default.service"
install -Dm644 "$HERE/share/systemd/sparky-stereo-opengl-default.service" "$D/usr/lib/systemd/system/sparky-stereo-opengl-default.service"
install -Dm644 "$HERE/share/systemd-user/sparky-stereo-opengl.conf" "$D/usr/lib/systemd/user/plasma-kwin_wayland.service.d/sparky-stereo-opengl.conf"
install -Dm644 "$HERE/share/udev/71-sparky-stereo-opengl-default.rules" "$D/usr/lib/udev/rules.d/71-sparky-stereo-opengl-default.rules"
# NVIDIA's services run only with NVIDIA's driver loaded, decided at every boot and when a card is added
for u in nvidia-persistenced nvidia-powerd; do
	install -Dm644 "$HERE/share/systemd/nvidia-units/sparky-stereo-hardware.conf" "$D/usr/lib/systemd/system/$u.service.d/sparky-stereo-hardware.conf"
done
install -Dm644 "$HERE/share/udev/71-sparky-stereo-nvidia-units.rules" "$D/usr/lib/udev/rules.d/71-sparky-stereo-nvidia-units.rules"
# NVIDIA's driver only where an NVIDIA card is (ORDER 675): removed once from a machine without one, installed through
# Hardware Setup for a card that appears; the unit keeps its own failures in the engine, so no second, generic record
install -Dm755 "$HERE/bin/sparky-stereo-nvidia-card" "$D/usr/lib/sparky-stereo-hardware/nvidia-card"
install -Dm644 "$HERE/share/systemd/sparky-stereo-hardware-nvidia-card.service" "$D/usr/lib/systemd/system/sparky-stereo-hardware-nvidia-card.service"
install -Dm644 "$HERE/share/udev/71-sparky-stereo-nvidia-card.rules" "$D/usr/lib/udev/rules.d/71-sparky-stereo-nvidia-card.rules"
mkdir -p "$D/usr/lib/systemd/system/sparky-stereo-hardware-nvidia-card.service.d"
ln -s /dev/null "$D/usr/lib/systemd/system/sparky-stereo-hardware-nvidia-card.service.d/50-sparky-stereo-problems.conf"

PROBLEM_STRINGS=$D/../problem-strings
mkdir -p "$PROBLEM_STRINGS"
for strings in "$HERE"/problems-lang/*; do
	locale_name=$(basename "$strings")
	cp "$strings" "$PROBLEM_STRINGS/$locale_name"
	sed -n -e '/^LOCAL17[0-4]=/p' -e '/^LOCAL25[0457]=/p' -e '/^LOCAL177=/p' "$HERE/lang/$locale_name" >>"$PROBLEM_STRINGS/$locale_name"
done
sparky-stereo-problems catalog sparky-stereo-hardware "$PROBLEM_STRINGS" "$D/usr/lib/systemd/catalog" \
	--subject LOCAL1=LOCAL2,LOCAL3,LOCAL4 --subject LOCAL9=LOCAL5,LOCAL6,LOCAL7,LOCAL8,LOCAL10,LOCAL11,LOCAL12,LOCAL13,LOCAL14,LOCAL15,LOCAL16,LOCAL126 \
	--subject LOCAL17=LOCAL18 --subject LOCAL19=LOCAL20 --subject LOCAL114=LOCAL115 --subject LOCAL177=LOCAL170,LOCAL171,LOCAL172,LOCAL173,LOCAL174,LOCAL250,LOCAL254,LOCAL255,LOCAL257 --subject LOCAL84=LOCAL85 --subject LOCAL86=LOCAL87 --subject LOCAL88=LOCAL89 --subject LOCAL90=LOCAL91 --subject LOCAL92=LOCAL93 \
	--subject LOCAL200=LOCAL201,LOCAL202,LOCAL203,LOCAL204,LOCAL205,LOCAL206,LOCAL210,LOCAL211,LOCAL212,LOCAL213 --subject LOCAL208=LOCAL209 \
	--subject LOCAL116=LOCAL117,LOCAL118 --subject LOCAL119=LOCAL120,LOCAL121,LOCAL122,LOCAL123,LOCAL124,LOCAL125,LOCAL214 \
	--subject LOCAL61=LOCAL73,LOCAL74,LOCAL75,LOCAL76,LOCAL77,LOCAL78,LOCAL79,LOCAL80,LOCAL81,LOCAL82,LOCAL83,LOCAL108,LOCAL109,LOCAL110,LOCAL111,LOCAL112,LOCAL113

# Persistent DisplayLink startup errors are reported once; vendor hotplug stays.
install -Dm755 "$HERE/bin/sparky-stereo-displaylink-status" "$D/usr/lib/sparky-stereo-hardware/displaylink-status"
install -Dm644 "$HERE/share/systemd/displaylink-driver.service.d/40-sparky-stereo-hardware.conf" "$D/usr/lib/systemd/system/displaylink-driver.service.d/40-sparky-stereo-hardware.conf"
# This unit records its own invocation; avoid a second generic failure record.
ln -s /dev/null "$D/usr/lib/systemd/system/displaylink-driver.service.d/50-sparky-stereo-problems.conf"
install -Dm755 "$HERE/bin/sparky-stereo-known-machines" "$D/usr/bin/sparky-stereo-known-machines"
# a screen that declares no colours gets what the edition saved for it (row 688): the MacBookPro9,2 panel's record, read
# by Stereo KWin from the data folders (sparky-stereo-hardware/display-profiles), offers the program that sets the
# profile Notebookcheck measured, which the person saves from their review; no profile file of theirs is shipped
install -Dm755 "$HERE/bin/sparky-stereo-fetch-colour-profile" "$D/usr/bin/sparky-stereo-fetch-colour-profile"
install -Dm644 "$HERE/share/display-profiles/macbookpro9-2.json" "$D/usr/share/sparky-stereo-hardware/display-profiles/macbookpro9-2.json"
install -Dm644 "$HERE/share/known-machines.json" "$D/usr/share/sparky/sparky-stereo-hardware/known-machines.json"
# a known machine's corrections (ORDER 665, 669): its firmware table, compiled here from the source beside it and put
# into the boot images by the hook; its kernel option through the package's own boot option file
mkdir -p "$D/usr/share/sparky/sparky-stereo-hardware/acpi-tables"
for asl in "$HERE"/share/acpi-tables/*.asl; do
	name=$(basename "$asl" .asl)
	install -m644 "$asl" "$D/usr/share/sparky/sparky-stereo-hardware/acpi-tables/$name.asl"
	iasl -p "$D/usr/share/sparky/sparky-stereo-hardware/acpi-tables/$name" "$asl" >"$D/../iasl-$name.log" 2>&1 ||
		{ cat "$D/../iasl-$name.log" >&2; echo "payload: iasl could not compile $asl" >&2; exit 1; }
	[ -s "$D/usr/share/sparky/sparky-stereo-hardware/acpi-tables/$name.aml" ] || { echo "payload: iasl wrote no $name.aml" >&2; exit 1; }
	chmod 644 "$D/usr/share/sparky/sparky-stereo-hardware/acpi-tables/$name.aml"
done
install -Dm755 "$HERE/share/initramfs/hooks/sparky-stereo-acpi-tables" "$D/usr/share/initramfs-tools/hooks/sparky-stereo-acpi-tables"
install -Dm644 "$HERE/share/grub/zz-sparky-stereo-known-machines.cfg" "$D/etc/default/grub.d/zz-sparky-stereo-known-machines.cfg"
# a card Broadcom's wl can drive keeps its Wi-Fi connected, whichever driver has it: power saving off and its own address,
# in NetworkManager's per-boot folder, matched on the card's permanent addresses; written before NetworkManager starts and
# when such a card's interface appears (row 728b; 0.1.39's file matched on the driver wl only is gone)
install -Dm755 "$HERE/bin/sparky-stereo-broadcom-wl-settings" "$D/usr/lib/sparky-stereo-hardware/broadcom-wl-settings"
install -Dm644 "$HERE/share/systemd/sparky-stereo-hardware-broadcom-wl.service" "$D/usr/lib/systemd/system/sparky-stereo-hardware-broadcom-wl.service"
install -Dm644 "$HERE/share/udev/71-sparky-stereo-broadcom-wl.rules" "$D/usr/lib/udev/rules.d/71-sparky-stereo-broadcom-wl.rules"
# the unit keeps its own failure in the engine (key broadcom-wl-settings, with its repair): no second, generic record
mkdir -p "$D/usr/lib/systemd/system/sparky-stereo-hardware-broadcom-wl.service.d"
ln -s /dev/null "$D/usr/lib/systemd/system/sparky-stereo-hardware-broadcom-wl.service.d/50-sparky-stereo-problems.conf"
install -Dm644 "$HERE/share/systemd/sparky-stereo-known-machines.service" "$D/usr/lib/systemd/system/sparky-stereo-known-machines.service"
# Select the upstream-signed database with a package-owned alternatives entry.
install -Dm755 "$HERE/bin/sparky-stereo-regulatory-db" "$D/usr/lib/sparky-stereo-hardware/regulatory-db"
ln -s /lib/firmware/regulatory.db-upstream "$D/usr/lib/sparky-stereo-hardware/regulatory.db"
ln -s /lib/firmware/regulatory.db.p7s-upstream "$D/usr/lib/sparky-stereo-hardware/regulatory.db.p7s"

# the system's PKCS#11 library, chosen from the hardware (row 498): the token table, the helper (its code is lib/pkcs11.py,
# installed with lib/*), at boot, from udev for a reader or token, a card's PC/SC events, pkcs11-daemon's start, the
# person's choice through polkit; the units keep their own problems in the engine, so no second, generic record
install -Dm644 "$HERE/share/tokens/tokens.json" "$D/usr/share/sparky/sparky-stereo-hardware/tokens/tokens.json"
install -Dm755 "$HERE/bin/sparky-stereo-pkcs11" "$D/usr/bin/sparky-stereo-pkcs11"
for u in sparky-stereo-hardware-pkcs11 sparky-stereo-hardware-pkcs11-watch; do
	install -Dm644 "$HERE/share/systemd/$u.service" "$D/usr/lib/systemd/system/$u.service"
	mkdir -p "$D/usr/lib/systemd/system/$u.service.d"
	ln -s /dev/null "$D/usr/lib/systemd/system/$u.service.d/50-sparky-stereo-problems.conf"
done
install -Dm644 "$HERE/share/systemd/pkcs11-daemon.service.d/60-sparky-stereo-hardware.conf" "$D/usr/lib/systemd/system/pkcs11-daemon.service.d/60-sparky-stereo-hardware.conf"
install -Dm644 "$HERE/share/udev/71-sparky-stereo-pkcs11.rules" "$D/usr/lib/udev/rules.d/71-sparky-stereo-pkcs11.rules"
