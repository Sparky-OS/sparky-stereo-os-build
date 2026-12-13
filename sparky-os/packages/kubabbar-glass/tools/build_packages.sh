#!/bin/bash
# Build the two milestone 2 packages and stage them with SHA256SUMS. Run inside the fixture image (it has dpkg-deb), as the lane user.
#   sparky-stereo-gtk                      GTK 3 and 4 themes for both looks and the script that picks the theme from the KDE colour scheme
#   sparky-stereo-look-kubabbar-glass      the classic look: Look and Feel, colours, window decoration, Plasma style, application style
#                                          options, cursors, splash, SDDM theme, 3D icon pilot, wallpaper
# Workstation paths come from the local configuration: sparky-os/config/build.conf.example.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
dest=${DEST:-${SPARKY_STAGING_DIR:?}/classic-look/m2}
. "$repo/package-versions.sh"
look_min=${LOOK_MIN_VERSION:?package-versions.sh must define LOOK_MIN_VERSION}
version=${GTK_VERSION:?package-versions.sh must define GTK_VERSION}
look_version=${GLASS_VERSION:?package-versions.sh must define GLASS_VERSION}
gtk_min=${GTK_MIN_VERSION:?package-versions.sh must define GTK_MIN_VERSION}
build_gtk=true
build_look=true
case "${1:-}" in
	--look-only) build_gtk=false ;;
	--gtk-only) build_look=false ;;   # a GTK successor without remaking an accepted look archive (row 59)
	'') ;;
	*) echo "Usage: $0 [--look-only|--gtk-only]" >&2; exit 2 ;;
esac
work=$(mktemp -d "${TMPDIR:-${SPARKY_SCRATCH:?}}/kubabbar-pkg.XXXXXX")
trap 'rm -rf "$work"' EXIT
RECIPE=$repo
COPY="$RECIPE/../../../tools/copy-recipe.py"
python3 "$COPY" "$RECIPE" "$work/authoring"
mkdir -p "$work/authoring/build-tools"
cp "$COPY" "$work/authoring/build-tools/"
repo=$work/authoring
mkdir -p "$dest"
if compgen -G "$dest/*.deb" >/dev/null; then
	echo "Use an empty candidate output directory; existing archives are retained." >&2
	exit 1
fi
credit="Sparky Stereo OS, Daniel Ramos's edition of SparkyLinux (by Paweł \"pavroo\" Pijanowski)"

control() { # dir package depends recommends suggests description-lines...
	local d=$1 p=$2 dep=$3 rec=$4 sug=$5; shift 5
	mkdir -p "$d/DEBIAN"
	{
		echo "Package: $p"
		if [ "$p" = sparky-stereo-look-kubabbar-glass ]; then
			echo "Version: $look_version"
		else
			echo "Version: $version"
		fi
		echo "Architecture: all"
		echo "Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>"
		echo "Installed-Size: $(du -sk "$d" | cut -f1)"
		[ -n "$dep" ] && echo "Depends: $dep"
		[ -n "$rec" ] && echo "Recommends: $rec"
		[ -n "$sug" ] && echo "Suggests: $sug"
		echo "Section: Themes"
		echo "Priority: optional"
		echo "Homepage: https://sparkylinux.org"
		echo "Description: $1"
		shift
		for l in "$@"; do echo " $l"; done
	} > "$d/DEBIAN/control"
	(cd "$d" && find . -type f ! -path './DEBIAN/*' -printf '%P\n' | LC_ALL=C sort | xargs -d '\n' md5sum > DEBIAN/md5sums)
}
build() { # dir package version
	find "$1" -name '*.qmlc' -delete
	chmod -R go-w "$1"
	PYTHONPATH="$RECIPE/../..${PYTHONPATH:+:$PYTHONPATH}" python3 -m lean.standalone "$1" "$dest" --authoring "$repo" --build-dependency sparky-stereo-problems
	# the source closure, as sparky-stereo-look's build does: the genuine .buildinfo and .changes from a rebuild of the
	# retained source, then the gate that writes the build record (the provenance facts come from build-provenance.sh)
	python3 "$RECIPE/../../repo/rebuild-script-source.py" "$dest/$2_$3.dsc"
	(cd "$dest" && PYTHONPATH="$RECIPE/../..${PYTHONPATH:+:$PYTHONPATH}" python3 -m lean.release check-debs ./"$2"_"$3"_all.deb ./"$2"-lc-hr_"$3"_all.deb)
}
doc() { # dir package copyright-body-file
	mkdir -p "$1/usr/share/doc/$2"
	cp "$3" "$1/usr/share/doc/$2/copyright"
}

# 1. sparky-stereo-gtk
if "$build_gtk"; then
g=$work/sparky-stereo-gtk
mkdir -p "$g/usr/bin" "$g/usr/share/themes" "$g/usr/lib/systemd/user/graphical-session.target.wants" "$g/etc/xdg/autostart"
install -m 755 "$repo/bin/sparky-stereo-gtk-sync" "$g/usr/bin/"
cp -a "$repo/share/themes/." "$g/usr/share/themes/"
# only the GTK sync's own units: kubabbar-glass-9-sync's belong to Kubabbar Glass 9's package (one file, one owner)
install -m 644 "$repo/lib/systemd/user/sparky-stereo-gtk-sync.path" "$repo/lib/systemd/user/sparky-stereo-gtk-sync.service" "$g/usr/lib/systemd/user/"
ln -s ../sparky-stereo-gtk-sync.path "$g/usr/lib/systemd/user/graphical-session.target.wants/sparky-stereo-gtk-sync.path"
install -m 644 "$repo/etc/xdg/autostart/sparky-stereo-gtk-sync.desktop" "$g/etc/xdg/autostart/"
# KDE's one-time gtk_theme update counts as done for every account, so the sync is the one writer of the theme (row 1221)
install -m 644 "$repo/etc/xdg/kconf_updaterc" "$g/etc/xdg/"
sparky-stereo-problems catalog sparky-stereo-gtk "$repo/lang/gtk-sync" "$g/usr/lib/systemd/catalog" --subject LOCAL1
mkdir -p "$g/DEBIAN"
# an administrator's change to it is kept at an upgrade (Debian Policy 10.7.3)
printf '%s\n' /etc/xdg/kconf_updaterc > "$g/DEBIAN/conffiles"
cat > "$g/DEBIAN/postrm" <<'POSTRM'
#!/bin/sh
set -e
if [ "$1" = remove ]; then
	sparky-stereo-problems clear --all sparky-stereo-gtk
fi
POSTRM
chmod 755 "$g/DEBIAN/postrm"
cat > "$work/gtk-copyright" <<COPYRIGHT
Upstream Author(s):

    Daniel Ramos and EchoSystems AI studios

Files: *
    Copyright 2026 Daniel Ramos and EchoSystems AI studios
    License: GPL-3

The GTK themes import the Breeze GTK shapes from the breeze-gtk-theme package (The KDE Developers, LGPL-2.1+, a dependency, not copied);
colors.css is generated from the KDE colour scheme by tools/kde2gtk_colors.py in the source archive.
The Kubabbar-Glass-9 themes (and their accent and Apart twins) draw Kubabbar Glass 9's classic controls: original pictures
made by tools/make_gtk9.py from the same drawings as its Kvantum themes; their GTK 2 part is a theme of its own on GTK 2's
pixmap engine (gtk2-engines-pixbuf), their GTK 3 and GTK 4 parts draw over the Breeze GTK shapes.

$credit

This package is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the
Free Software Foundation; version 3 of the License.
On Debian systems, the complete text of the GNU General Public License version 3 can be found in /usr/share/common-licenses/GPL-3.
COPYRIGHT
doc "$g" sparky-stereo-gtk "$work/gtk-copyright"
# dconf-cli: the sync tells a person's own overlay-scrolling value from GSettings' default (dconf read)
control "$g" sparky-stereo-gtk "breeze-gtk-theme, dconf-cli, gtk2-engines-oxygen, gtk2-engines-pixbuf, kde-config-gtk-style, libglib2.0-bin, libkf6config-bin, procps, sparky-stereo-problems" "" "" \
	"GTK 2, GTK 3 and GTK 4 themes that follow the Sparky Stereo OS looks" \
	"Kubabbar-Glass and Sparky-Stereo-Oxygen: the Breeze GTK shapes in each look's colours;" \
	"Kubabbar-Glass-9: Kubabbar Glass 9's classic controls in GTK 2, 3 and 4, an Apart twin for the scroll arrows at both ends;" \
	"Sparky-Stereo-Oxygen's GTK 2 part is KDE's Oxygen engine (gtk2-engines-oxygen)." \
	"sparky-stereo-gtk-sync picks the theme from the KDE colour scheme at login and whenever kdeglobals changes," \
	"and keeps Kubabbar Glass 9's GTK scroll bars always visible, a person's own setting kept;" \
	"kde-config-gtk-style keeps the colours in step." \
	"KDE's one-time update that writes the Breeze GTK theme at a new account's" \
	"first login counts as done (/etc/xdg/kconf_updaterc), so the selected" \
	"look's theme is the one GTK programs start with."
build "$g" sparky-stereo-gtk "$version"
fi

# 2. sparky-stereo-look-kubabbar-glass
if "$build_look"; then
k=$work/sparky-stereo-look-kubabbar-glass
mkdir -p "$k/usr/share" "$k/usr/bin" "$k/usr/share/sparky/kubabbar-glass-style"
# The optional menubar package owns its layout and launcher. Copying all of share/
# also picked up milestone 3's files and made the two packages conflict on upgrade.
# Kubabbar Glass 9 is a package of its own too (tools/build_glass9_package.sh, queue row 147).
(cd "$repo/share" && tar cf - --exclude='./plasma/desktoptheme/sparky-stereo-oxygen' --exclude='./themes' \
	--exclude='./plasma/look-and-feel/kubabbar-glass-menubar' \
	--exclude='./icons/hicolor/scalable/apps/kubabbar-glass-launcher.svg' \
	--exclude='./plasma/look-and-feel/kubabbar-glass-9' --exclude='./plasma/desktoptheme/kubabbar-glass-9' \
	--exclude='./aurorae/themes/kubabbar-glass-9' --exclude='./kwin/decorations/kubabbar-glass-9' \
	--exclude='./color-schemes/kubabbar-glass-9*' --exclude='./Kvantum/KubabbarGlass9*' \
	--exclude='./wallpapers/kubabbar-glass-9' --exclude='./fontconfig' \
	--exclude='./plasma/look-and-feel/kubabbar-glass-9-menubar' --exclude='./sddm/themes/kubabbar-glass-9' .) | tar xf - -C "$k/usr/share"
install -m 755 "$repo/bin/kubabbar-glass-style" "$k/usr/bin/"
for language in "$repo/lang/"*; do
	[ -f "$language" ] || continue
	install -m 644 "$language" "$k/usr/share/sparky/kubabbar-glass-style/"
done
cp "$repo/README.md" "$repo/ABOUT.md" "$work/" 2>/dev/null || true
cat > "$work/look-copyright" <<COPYRIGHT
Upstream Author(s):

    Daniel Ramos and EchoSystems AI studios

Files: *
    Copyright 2026 Daniel Ramos and EchoSystems AI studios
    License: GPL-3

Files: usr/share/Kvantum/KubabbarGlass/*
    Derived from KvGnome, Copyright Tsu Jan (Kvantum themes), GPL-3.0+; recoloured by Daniel Ramos and EchoSystems AI studios.
    License: GPL-3

Files: usr/share/plasma/look-and-feel/kubabbar-glass/contents/splash/images/background.png
    The boot splash's background without its logo (sparky-stereo-plymouth, sparky-stereo-lines/background.png):
    Copyright 2014 Juliette Taka Belin and Aurélien Couderc (Debian 8 "Jessie" lines theme)
    Copyright 2018-2020 Paweł "pavroo" Pijanowski and Daniel Ramos (sparky-lines, the Sparky black set)
    License: GPL-2+

The splash shows the Sparky logo from the edition's artwork package (/usr/share/pixmaps/sparkyos.png) where it is
installed; this package does not carry it.

The look is inspired by the KDE themes Platinum (Niels van Mourik, kde-aurorae-platinum and kde-look-and-feel-platinum) and QPlatinum
(Zinjanthr0pus, pling.com/u/zinjanthr0pus); none of their files is used, the artwork here is original.
Mac OS 8 (Apple, 1997) is an inspiration only; no Apple artwork, font, logo or name is used.

$credit

This package is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the
Free Software Foundation; version 3 of the License.
On Debian systems, the complete text of the GNU General Public License version 3 can be found in /usr/share/common-licenses/GPL-3.
COPYRIGHT
doc "$k" sparky-stereo-look-kubabbar-glass "$work/look-copyright"
# The messages of kubabbar-glass-style for sparky-stereo-problems, in the nine languages (ORDER 346f-5, U39).
sparky-stereo-problems catalog sparky-stereo-look-kubabbar-glass "$repo/lang/apply" "$k/usr/lib/systemd/catalog" --subject LOCAL1
mkdir -p "$k/DEBIAN"
cat > "$k/DEBIAN/postrm" <<'POSTRM'
#!/bin/sh
set -e
if [ "$1" = remove ]; then
	sparky-stereo-problems clear --all sparky-stereo-look-kubabbar-glass
fi
POSTRM
chmod 755 "$k/DEBIAN/postrm"
cp "$repo/README.md" "$repo/ABOUT.md" "$k/usr/share/doc/sparky-stereo-look-kubabbar-glass/"
# The splash imports QtQuick, QtQuick.Effects (the logo drawn in the window's text colour), org.kde.coreaddons (KOSRelease,
# the system's name) and org.sparky.stereo (StereoDepth); a module that fails to load makes KSplash show nothing of it.
# The Sparky logo is the artwork package's and is shown only where it is installed: a Recommends (queue row 125).
control "$k" sparky-stereo-look-kubabbar-glass "dbus-bin, kde-style-breeze, kwin-style-aurorae, libkf6config-bin, oxygen-icon-theme, sparky-stereo-gtk (>= $gtk_min), sparky-stereo-look (>= $look_min), sparky-stereo-problems, qml6-module-qtquick, qml6-module-qtquick-effects, qml6-module-org-kde-coreaddons, libstereo-layer1 (>= 1.20.0)" \
	"kde-style-oxygen-qt6, qt6-style-kvantum, qt5-style-kvantum, sddm, sparkyos-artwork" "" \
	"Kubabbar Glass, the classic Sparky Stereo OS look" \
	"Kubabbar Glass is our own name for this look, chosen by Daniel Ramos on 14 October 2026." \
	"Look and Feel, colours, window decoration, Plasma style, cursors, splash, SDDM theme and the 3D icon pilot (the Trash)." \
	"The application style is Breeze by default; kubabbar-glass-style chooses Fusion, Kvantum or Oxygen instead."
build "$k" sparky-stereo-look-kubabbar-glass "$look_version"
fi

(cd "$dest" && sha256sum ./*.deb | sed 's|\./||' > SHA256SUMS)
# the commit the build record names (build-provenance.sh passes it as SPARKY_BUILD_COMMIT)
printf "%s\n" "${SOURCE_COMMIT:-${SPARKY_BUILD_COMMIT:-unknown}}" > "$dest/SOURCE-COMMIT"
cat "$dest/SHA256SUMS"
