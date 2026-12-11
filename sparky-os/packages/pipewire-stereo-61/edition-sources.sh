#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# Run as root in a build container before apt's update, when the edition's published tree is mounted at /edition (row 682):
# PipeWire's FFmpeg converter links the edition's FFmpeg (libavcodec63 and its siblings, 10:9.1-dmo1+stereo3dN), whose
# development packages and dependencies come from the edition's tree and deb-multimedia, never Debian's older FFmpeg.
# The keyrings are the link gate's (/archive/sparky-stereo-repo.gpg, /archive/deb-multimedia-keyring.pgp).
set -eu
[ -d /edition/dists ] || exit 0
printf 'deb [signed-by=/archive/sparky-stereo-repo.gpg] file:/edition mashtabba main\n' >/etc/apt/sources.list.d/edition.list
printf 'deb [signed-by=/archive/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free\n' >/etc/apt/sources.list.d/dmo.list
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' >/etc/apt/preferences.d/edition
echo "edition-sources: the edition's tree and deb-multimedia added (the edition first)"
