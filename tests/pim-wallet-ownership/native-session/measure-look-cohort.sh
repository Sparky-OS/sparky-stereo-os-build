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
        installed_files=(
            /usr/share/color-schemes/SparkyStereoOxygenDark.colors
            /etc/xdg/autostart/sparky-stereo-gtk-sync.desktop
            /usr/lib/x86_64-linux-gnu/qt5/plugins/styles/oxygen5.so
            /usr/lib/x86_64-linux-gnu/qt5/plugins/platformthemes/KDEPlasmaPlatformTheme5.so
            /usr/lib/x86_64-linux-gnu/gtk-2.0/2.10.0/engines/liboxygen-gtk.so
            /usr/share/fonts/truetype/oxygen/Oxygen-Sans.ttf
            /usr/share/doc/sparky-stereo-wallet-session/policy.html
            /usr/share/sparky-stereo-wallet-session/dbus-1/services/org.freedesktop.secrets.service
        )
        for file in "${installed_files[@]}"; do
            test -s "$file"
            dpkg-query -S "$file"
        done
        apt-get -s remove sparky-stereo-wallet-session sparky-stereo-look
        apt-get -yq remove sparky-stereo-wallet-session sparky-stereo-look
        for file in "${installed_files[0]}" "${installed_files[@]:6}"; do
            test ! -e "$file"
            printf '%s removed\n' "$file"
        done
        dpkg-divert --list | sort > "$archive/diversions-after"
        cmp "$archive/diversions-before" "$archive/diversions-after"
        for package in gnome-keyring libpam-gnome-keyring libpam-kwallet5 kwallet6; do
            debsums -s "$package"
            printf '%s installed files match\n' "$package"
        done
        ;;
    *) exit 2;;
esac
