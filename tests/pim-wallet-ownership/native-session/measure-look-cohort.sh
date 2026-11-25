#!/bin/bash
# Test the staged look and its exact Oxygen closure against the guest inputs.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
archive=/bench/look-cohort
case "$1" in
    prepare)
        apt-get -s --no-install-recommends install "$archive"/*.deb
        apt-get -yq --download-only --no-install-recommends install "$archive"/*.deb
        ;;
    verify)
        test -z "$(ip -4 route show default)" && test -z "$(ip -6 route show default)"
        dpkg-divert --list | sort > "$archive/diversions-before"
        apt-get -s --no-install-recommends install "$archive"/*.deb
        apt-get -yq --no-install-recommends install "$archive"/*.deb
        dpkg-query -W sparky-stereo-look sparky-stereo-wallet-session sparky-stereo-gtk \
            gtk2-engines-oxygen kde-style-oxygen-qt5 plasma5-integration fonts-oxygen
        apt-get -s remove sparky-stereo-wallet-session sparky-stereo-look
        apt-get -yq remove sparky-stereo-wallet-session sparky-stereo-look
        dpkg-divert --list | sort > "$archive/diversions-after"
        cmp "$archive/diversions-before" "$archive/diversions-after"
        for package in gnome-keyring libpam-gnome-keyring libpam-kwallet5 kwallet6; do
            debsums -s "$package"
            printf '%s installed files match\n' "$package"
        done
        ;;
    *) exit 2;;
esac
