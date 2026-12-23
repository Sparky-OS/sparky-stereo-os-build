#!/bin/bash
# Sparky Stereo OS looks (Daniel, 2026-10-02), as three packages:
#   sparky-stereo-look             the default: Oxygen in dark mode, whole (colours, Plasma
#                                  style, icons, cursor, application style and window
#                                  decoration), Daniel's transparency, glide and wobbly windows
#   sparky-stereo-look-sparkyblack Sparky black, fixed (splash set, the real cursor name,
#                                  no QtCurve): global theme, Plasma style, icons and
#                                  cursor, Plymouth sparky-lines, SDDM sparky-stereo-black, the
#                                  GRUB background
#   sparky-stereo-look-qplatinum   the System 8 look: QPlatinum (Platinum) style, colours and window
#                                  decoration (Zinjanthr0pus), with Sparky black's icons,
#                                  cursor and splash
# The art comes from where it is installed on Daniel's system (the edition's build host);
# the theme definitions and fixes are in this folder.
# Usage: build.sh [all|default]   (packages land in $OUT, default ${SPARKY_REPO_DIR})
# Version history in CHANGELOG; fixes offered to Pawel in upstream-patches/.
# Workstation paths come from the local configuration: sparky-os/config/build.conf.example.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(mkdir -p "${OUT:-${SPARKY_REPO_DIR:?}}" && cd "${OUT:-${SPARKY_REPO_DIR:?}}" && pwd)
# the host's facts for the build record, and the source date from the recipe's last commit (ORDER 394b, ORDER 421b)
. "$HERE/../../repo/build-provenance.sh"
IMAGE=${SPARKY_BUILD_IMAGE:-sparky-lc-migration:20261020}
sparky_provenance_init "$IMAGE" "$HERE"
TREE=$(cd "$HERE/../../.." && pwd)
VERSION=${VERSION:-20261210.685.3~sparky9~0+lc1}   # generation-tied (skill); sorts above the first 1.0~dev1 builds
case ${1:-all} in all|default) ;; *) echo 'Usage: build.sh [all|default]' >&2; exit 2 ;; esac
# the picture defaults of default/xdg/kde-mimeapps.list are what picture-defaults/readers.txt gives (queue row 642)
python3 "$HERE/picture-defaults/make.py" --check
# and its sound defaults what sound-defaults/types.txt, elisa.txt and others.txt give (queue row 642)
python3 "$HERE/sound-defaults/make.py" --check
# and its web and torrent defaults what internet-defaults/programs.txt gives (queue rows 679 and 680)
python3 "$HERE/internet-defaults/make.py" --check
# and the once-per-account move to Stereo Image does what its tests say (queue rows 676 and 677)
(cd "$HERE" && PYTHONDONTWRITEBYTECODE=1 python3 -m unittest -q tests/wallpaper-type/test-move.py)
WORK=$(mktemp -d "${TMPDIR:-${SPARKY_SCRATCH:?}/sparky-os}/look-build.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
RECIPE=$HERE
COPY="$RECIPE/../../../tools/copy-recipe.py"
python3 "$COPY" "$RECIPE" "$WORK/authoring"
mkdir -p "$WORK/authoring/build-tools"
cp "$COPY" "$WORK/authoring/build-tools/"
HERE=$WORK/authoring
LNF=usr/share/plasma/look-and-feel
# OXYGEN may name another copy of KDE's Oxygen global theme (its contents/previews are all that is taken from it)
OXYGEN=${OXYGEN:-/usr/share/plasma/look-and-feel/org.kde.oxygen}
# Sparky black's and QPlatinum's art: where it is installed on the build host by default; each variable may name another
# copy, such as the tree/ of the published packages' sources (the authored files they were built from, queue row 685)
SB=${SB:-/usr/share/plasma/look-and-feel/org.kde.sparkyblack.desktop}
SB_STYLE=${SB_STYLE:-/usr/share/plasma/desktoptheme/sparkyblack}
SB_ICONS=${SB_ICONS:-/usr/share/icons/sparkyblack}
SB_PLYMOUTH=${SB_PLYMOUTH:-/usr/share/plymouth/themes/sparky-lines}
SB_GRUB=${SB_GRUB:-/opt/artwork/sparky-black.png}
QP=${QP:-$HOME/.local/share/plasma/desktoptheme/QPlatinum}
QPDECO=${QPDECO:-$HOME/.local/share/aurorae/themes/QPlatinum22p}
mkdir -p "$OUT"

control() { # dir package depends recommends description...
	local d=$1 p=$2 dep=$3 rec=$4; shift 4
	mkdir -p "$d/DEBIAN" "$d/usr/share/doc/$p"
	{
		echo "Package: $p"
		echo "Version: $VERSION"
		echo "Architecture: all"
		echo "Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>"
		echo "Section: kde"
		echo "Priority: optional"
		[ -n "$dep" ] && echo "Depends: $dep"
		[ -n "$rec" ] && echo "Recommends: $rec"
		echo "Description: $1"
		shift
		for l in "$@"; do echo " $l"; done
	} >"$d/DEBIAN/control"
}
localize_theme() {
	local target=$1 fields=$2
	# Merge only locale keys supplied here; retain the upstream file's structure and assets.
	python3 - "$target" "$fields" <<'PYTHON'
from pathlib import Path
import sys

target, fragment = map(Path, sys.argv[1:])
fields = dict(line.split('=', 1) for line in fragment.read_text().splitlines())
lines = target.read_text().splitlines(keepends=True)
end = next((i for i, line in enumerate(lines[1:], 1) if line.startswith('[')), len(lines))
lines[1:end] = [f'{key}={value}\n' for key, value in fields.items()] + [
    line for line in lines[1:end] if line.partition('=')[0] not in fields
]
target.write_text(''.join(lines))
PYTHON
}
# docker run, with each container's full ID appended to the file CONTAINER_IDS names when it is set (a partner lane's record);
# the core limit of exactly 1 is set here, for every container the recipe starts (tests/supply-chain/check-container-core.py)
drun() {
	if [ -z "${CONTAINER_IDS:-}" ]; then docker run --pull=never --ulimit core=1 "$@"; return; fi
	local cid rc=0
	cid=$(mktemp -u "${TMPDIR:-/tmp}/look-cid.XXXXXX")
	docker run --pull=never --ulimit core=1 --cidfile "$cid" "$@" || rc=$?
	[ ! -s "$cid" ] || { cat "$cid"; echo; } >>"$CONTAINER_IDS"
	rm -f "$cid"
	return $rc
}
build() { # dir package [build dependency]: the Lean Code package and its source, then the gate that writes the build record, in the build image
	find "$1" -name '*.qmlc' -delete
	chmod -R go-w "$1"
	drun --rm --pull="${SPARKY_BUILD_PULL:-never}" --name "${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}lean-standalone-$2" --cpus 4 --network none --platform linux/amd64 \
		--user "$(id -u):$(id -g)" "${SPARKY_PROV_ARGS[@]}" -e HOME=/tmp -e PYTHONPATH="$TREE/sparky-os" \
		-e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0='*' \
		-v "$TREE":"$TREE":ro -v "$1":"$1" -v "$OUT":"$OUT" "$IMAGE" \
		sh -c 'python3 -m lean.standalone "$1" "$2" --authoring "$3" ${6:+--build-dependency "$6"} && python3 "$PYTHONPATH/repo/rebuild-script-source.py" "$2/$4_$5.dsc" && cd "$2" && python3 -m lean.release check-debs "./$4_$5_all.deb" "./$4-lc-hr_$5_all.deb"' \
		sh "$1" "$OUT" "$RECIPE" "$2" "$VERSION" "${3:-}"
}

# and the panels' opacity does what its tests say (queue row 685): the update script runs under Node, a package program,
# so the test runs in the build image
drun --rm --pull="${SPARKY_BUILD_PULL:-never}" --name "${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}panel-opacity-test" --cpus 4 --network none --platform linux/amd64 \
	--user "$(id -u):$(id -g)" -e HOME=/tmp -e PYTHONDONTWRITEBYTECODE=1 -v "$RECIPE/..":"$RECIPE/..":ro "$IMAGE" \
	python3 "$RECIPE/tests/panel-opacity/test-panel-opacity.py" "$RECIPE" "$RECIPE/../kubabbar-glass"

# 1. The default look.
D=$WORK/sparky-stereo-look
T=$D/$LNF/org.sparkystereo.desktop
mkdir -p "$T/contents" "$D/etc/xdg" "$D/usr/share/kglobalaccel" "$D/usr/share/plasma/desktoptheme" "$D/usr/share/color-schemes"
cp "$HERE/default/color-schemes/SparkyStereoOxygenDark.colors" "$D/usr/share/color-schemes/"   # Oxygen Dark, every text at 4.5:1 or more (row 68)
# Konsole's Breeze (Konsole 26.08.3, data/color-schemes/Breeze.colorscheme) with its intense red at 4.5:1 on its background
# (queue row 68); Konsole looks for a scheme in the data folders before its built-in copy, and a person's own copy wins
install -D -m 644 "$HERE/default/konsole/Breeze.colorscheme" "$D/usr/share/konsole/Breeze.colorscheme"
# KDE's original Breeze stays selectable under its own name, "Breeze (KDE's original colours)" (the file above shadows the
# built-in one of the same name; Daniel, 2026-10-08: "do not remove functionality")
install -D -m 644 "$HERE/default/konsole/BreezeKDEOriginal.colorscheme" "$D/usr/share/konsole/BreezeKDEOriginal.colorscheme"
# Sparky Stereo Oxygen: Oxygen's Plasma style with its backgrounds at Sparky Black's levels (queue row 125; solid and
# opaque variants at 91 %), foreground inherited from Oxygen
cp -a "$HERE/default/desktoptheme/sparky-stereo-oxygen" "$D/usr/share/plasma/desktoptheme/"
cp "$HERE/default/kglobalaccel/org.sparkystereo.systemmonitor.desktop" "$D/usr/share/kglobalaccel/"
cp "$HERE/default/org.sparkystereo.desktop/metadata.json" "$T/"
cp "$HERE/default/org.sparkystereo.desktop/contents/defaults" "$T/contents/"
cp -a "$HERE/default/org.sparkystereo.desktop/contents/layouts" "$T/contents/"
# the global theme's previews are Oxygen's; the splash's preview is ours, a capture of our loading screen
cp -a "$OXYGEN/contents/previews" "$T/contents/"
cp "$HERE/default/previews/splash.png" "$T/contents/previews/splash.png"
# Daniel's Sparky Black splash, with the logo explicitly at twice the popped limit (ORDER 672).
cp -a "$HERE/default/splash" "$T/contents/"
# ORDER 571 remains a separate choice on System Settings' Splash Screen page.
R=$D/$LNF/org.sparkystereo.boot-picture
mkdir -p "$R/contents"
cp "$HERE/retained-splash/metadata.json" "$R/"
cp -a "$HERE/retained-splash/splash" "$HERE/retained-splash/previews" "$R/contents/"
cp "$HERE/default/xdg/kdeglobals" "$HERE/default/xdg/kwinrc" "$HERE/default/xdg/kde-mimeapps.list" "$HERE/default/xdg/krunnerrc" "$HERE/default/xdg/konsolerc" "$HERE/default/xdg/dolphinrc" "$HERE/default/xdg/ksplashrc" "$HERE/default/xdg/ksmserverrc" "$D/etc/xdg/"
install -D -m 644 "$HERE/default/xdg/KDE/Sonnet.conf" "$D/etc/xdg/KDE/Sonnet.conf"
# sound types shared-mime-info lacks (raw Dolby TrueHD and MLP); shared-mime-info's trigger updates the database
install -D -m 644 "$HERE/sound-defaults/sparky-stereo-sound.xml" "$D/usr/share/mime/packages/sparky-stereo-sound.xml"
install -D -m 755 "$HERE/default/first-login-desktop-shortcuts" "$D/usr/lib/sparky-stereo-look/first-login-desktop-shortcuts"
install -D -m 644 "$HERE/default/desktop-shortcuts.json" "$D/usr/share/sparky-stereo-look/desktop-shortcuts.json"
install -D -m 644 "$HERE/default/xdg/plasma-workspace/env/20-sparky-stereo-desktop-shortcuts.sh" "$D/etc/xdg/plasma-workspace/env/20-sparky-stereo-desktop-shortcuts.sh"
# the edition's wallpaper type, Stereo Image: a desktop still on Plasma's Image is moved to it once per account, with its
# settings, before plasmashell starts (queue rows 676 and 677); a move that cannot be made is kept in sparky-stereo-problems
install -D -m 755 "$HERE/default/first-login-wallpaper-type" "$D/usr/lib/sparky-stereo-look/first-login-wallpaper-type"
install -D -m 644 "$HERE/default/xdg/plasma-workspace/env/30-sparky-stereo-wallpaper-type.sh" \
	"$D/etc/xdg/plasma-workspace/env/30-sparky-stereo-wallpaper-type.sh"
# that problem's sentences in the ten languages, as journal catalogues for the edition's one engine (the engine runs in the
# build image: it is a package program)
drun --rm --pull="${SPARKY_BUILD_PULL:-never}" --name "${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}catalog-sparky-stereo-look" --cpus 4 --network none --platform linux/amd64 \
	--user "$(id -u):$(id -g)" -e HOME=/tmp -v "$HERE/problems-lang":/lang:ro -v "$D":"$D" "$IMAGE" \
	sparky-stereo-problems catalog sparky-stereo-look /lang "$D/usr/lib/systemd/catalog" --subject LOCAL1
# every panel of an account whose panel opacity was never set becomes translucent, once per account, through Plasma's
# own update scripts for the desktop shell (queue row 685); a new account's panels are made translucent by the layout
install -D -m 644 "$HERE/default/shell-updates/sparky-stereo-panel-translucent.js" \
	"$D/usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/sparky-stereo-panel-translucent.js"
install -D -m 755 "$HERE/default/first-login-input-method" "$D/usr/lib/sparky-stereo-look/first-login-input-method"
install -D -m 644 "$HERE/default/xdg/plasma-workspace/env/10-sparky-stereo-input-method.sh" \
	"$D/etc/xdg/plasma-workspace/env/10-sparky-stereo-input-method.sh"
install -D -m 644 "$HERE/default/needrestart.conf" "$D/etc/needrestart/conf.d/90-sparky-stereo.conf"
install -D -m 644 "$HERE/default/flathub.flatpakrepo" "$D/usr/share/flatpak/remotes.d/flathub.flatpakrepo"
control "$D" sparky-stereo-look \
	"plasma-workspace (>= 4:6.7.4-2+stereo3d17+lc1), libtaskmanager6 (>= 4:6.7.4-2+stereo3d15+lc1), plasma-theme-oxygen, oxygen-sounds, oxygen-icon-theme, oxygencursors, kde-style-oxygen-qt6, kwin-decoration-oxygen, kwin-style-aurorae, python3, xdg-user-dirs, libkf6config-bin, plasma-runners-addons (>= 4:6.7.4-1+stereo3d1), plasma-systemmonitor, sparky-stereo-gtk (>= 20261125~sparky9~0+lc1), kde-style-oxygen-qt5, plasma5-integration, fonts-oxygen, qml6-module-qtquick, libstereo-layer1 (>= 1.22.0), sparky-stereo-wallet-session (>= 0.2.7~dev1+lc1), plasma-wallpaper-stereo-image (>= 0.1.1-7+lc1), sparky-stereo-problems (>= 0.2.4), qdbus-qt6" \
	"sparkyos-artwork, sparky-stereo-look-kubabbar-glass" \
	"Sparky Stereo OS default look: Oxygen dark" \
	"The edition's default global theme: Oxygen, whole, in its dark colours:" \
	"Plasma style (Sparky Stereo Oxygen: Oxygen's, with widget, panel, tooltip and" \
	"dialog backgrounds at Sparky Black's translucency, the background only, blur" \
	"and contrast off)," \
	"Plasma style, icons, cursor and the Oxygen application style, with" \
	"Plastik's square, Windows-like window buttons. Also sets the default KWin effects: translucency" \
	"with Daniel Ramos's values, glide and wobbly windows, and makes VLC Stereo the" \
	"default video player (/etc/xdg/kde-mimeapps.list; a user's own choice still wins)." \
	"Pictures open in Gwenview; sound files in Elisa where it plays them, DSD in" \
	"Haruna and every other sound in VLC Stereo; raw Dolby TrueHD has its type." \
	"Links and web pages open in the Stereo Browser, .torrent files and magnet" \
	"links in qBittorrent; the panel pins the Stereo Browser." \
	"In Dolphin's split view the inactive pane's background is translucent. The colours are" \
	"Oxygen Dark with every text at 4.5:1 or more on its own backgrounds, in focused and" \
	"unfocused windows, hues kept (Sparky Stereo Oxygen Dark). Konsole's Breeze colours" \
	"have their bright red (the root prompt, errors) at 4.5:1 or more; KDE's original" \
	"Breeze stays selectable as \"Breeze (KDE's original colours)\"." \
	"Search lists installed applications first, then settings. Power actions and" \
	"unit conversion remain available. Currency rates refresh only when converting a currency." \
	"Web search and the online dictionary are off by default." \
	"Ctrl+Alt+Del, Ctrl+Shift+Esc and Ctrl+Esc open System Monitor; existing shortcuts remain available." \
	"Japanese, Korean and Chinese sessions default to the installed Fcitx5 input" \
	"method before KWin starts, preserving an existing or explicitly disabled choice." \
	"The loading screen is Daniel Ramos's Sparky Black design. On a 3D screen" \
	"the background is sunk, the box and progress bar at the popped limit," \
	"and the original logo at twice that limit. On a 2D screen it is plain." \
	"The former boot-picture splash remains selectable. /etc/xdg/ksplashrc" \
	"names the default; a person who chose another splash keeps it." \
	"The desktop's wallpaper type is Stereo Image: a flat picture as on Plasma's Image," \
	"a stereo pair in 3D on a 3D screen and as its left view on a 2D one. A new" \
	"account starts on it; a desktop on Plasma's Image moves to it once, at the first" \
	"login after this update, with its picture and settings; any other type is left." \
	"Panels are translucent: a new account's panels, a panel added later, and once, at the" \
	"first login after this update, every panel whose opacity was never set. A panel set to" \
	"Adaptive or Opaque keeps it, and the panel's settings change it."
printf '%s\n' /etc/xdg/kdeglobals /etc/xdg/kwinrc /etc/xdg/kde-mimeapps.list /etc/xdg/krunnerrc /etc/xdg/konsolerc /etc/xdg/dolphinrc /etc/xdg/ksplashrc /etc/xdg/ksmserverrc \
	/etc/xdg/plasma-workspace/env/10-sparky-stereo-input-method.sh /etc/xdg/plasma-workspace/env/20-sparky-stereo-desktop-shortcuts.sh /etc/xdg/KDE/Sonnet.conf \
	/etc/xdg/plasma-workspace/env/30-sparky-stereo-wallpaper-type.sh \
	/etc/needrestart/conf.d/90-sparky-stereo.conf >"$D/DEBIAN/conffiles"
cat >"$D/usr/share/doc/sparky-stereo-look/copyright" <<'EOF'
Sparky Stereo OS default look.
Theme definition and defaults: Copyright 2026 Daniel Ramos (Capitain Jack), GPL-2.0-or-later.
Global theme previews (preview.png, fullscreenpreview.jpg): copied from KDE's Oxygen global theme
(plasma-theme-oxygen), Copyright the Oxygen team, under its own licence (see
/usr/share/doc/plasma-theme-oxygen/copyright).
Default loading screen: Sparky Black by Daniel Campos Ramos, 2019, on KDE's 2014 splash by Marco Martin,
GPL-2.0-or-later; stereo integration Copyright 2026 Daniel Campos Ramos, GPL-2.0-or-later.
Retained boot-picture loading screen: Copyright 2026 Daniel Ramos (Capitain Jack), GPL-2.0-or-later.
Its pictures (org.sparkystereo.boot-picture/contents/splash/images) retain the credits
its copyright file gives them: background.png, logo.png and electron.png from Sparky's lines theme,
Copyright 2014 Juliette Taka Belin and Aurelien Couderc (Debian 8 "Jessie" lines theme), Copyright
2018-2020 Pawel "pavroo" Pijanowski and Daniel Ramos (sparky-lines, the Sparky black set), GPL-2+;
wordmark.png, the SparkyOS logo (SPARKYOS / POWERED BY DEBIAN / STEREO 3D EDITION), Copyright 2026
Daniel Ramos (Capitain Jack), GPL-2+.
Sparky Stereo Oxygen Plasma style: derived from KDE's Oxygen Plasma style (plasma-theme-oxygen),
Copyright The Oxygen Project, GPL; only its background SVGs are changed (Sparky Black's alpha), its
foreground artwork is inherited; licence texts in /usr/share/plasma/desktoptheme/sparky-stereo-oxygen/.
Konsole's Breeze colour scheme (/usr/share/konsole/Breeze.colorscheme): Konsole 26.08.3's
data/color-schemes/Breeze.colorscheme, Copyright the Konsole developers (KDE), GPL-2.0-or-later, Konsole's
licence; one value changed (Color1Intense, 2026, Daniel Ramos (Capitain Jack)). KDE's original, unchanged but for its
Description, is /usr/share/konsole/BreezeKDEOriginal.colorscheme.
Sparky Stereo Oxygen Dark colour scheme: KDE Oxygen's Oxygen Dark (Filip Fila, Oxygen merge request 122), Copyright the
Oxygen team, GPL; its active window title text (255,232,223) is the value of Benoit Marchand's Oxygen commit 31fa64d2
(merge request 156), merged upstream on 2026-10-19; texts brought to 4.5:1 (2026, Daniel Ramos (Capitain Jack)).
On Debian systems the GPL is in /usr/share/common-licenses/GPL-2.
EOF
install -m 644 "$HERE/README.md" "$D/usr/share/doc/sparky-stereo-look/README"
install -m 644 "$HERE/ATTRIBUTIONS.md" "$D/usr/share/doc/sparky-stereo-look/ATTRIBUTIONS.md"
build "$D" sparky-stereo-look sparky-stereo-problems
[ "${1:-all}" != default ] || exit 0

# 2. Sparky black, fixed.
D=$WORK/sparky-stereo-look-sparkyblack
mkdir -p "$D/$LNF" "$D/usr/share/plasma/desktoptheme" "$D/usr/share/icons" \
	"$D/usr/share/plymouth/themes" "$D/usr/share/sddm/themes" "$D/usr/share/sparky-stereo/grub"
cp -a "$SB" "$D/$LNF/org.kde.sparkyblack.desktop"
rm -f "$D/$LNF/org.kde.sparkyblack.desktop/metadata.desktop"
cp "$HERE/sparkyblack/splash/Splash.qml" "$D/$LNF/org.kde.sparkyblack.desktop/contents/splash/Splash.qml"   # bottomRect fix
cp "$HERE/sparkyblack/metadata.json" "$D/$LNF/org.kde.sparkyblack.desktop/"
cp "$HERE/sparkyblack/defaults" "$D/$LNF/org.kde.sparkyblack.desktop/contents/defaults"
# its serialized layout names no panel opacity, and Plasma's loader then writes Adaptive over the look's default: name it
# there, as the edition's other layouts do (queue row 685)
python3 "$HERE/sparkyblack/layout-panel-opacity.py" "$D/$LNF/org.kde.sparkyblack.desktop/contents/layouts/org.kde.plasma.desktop-layout.js"
# Sparky Stereo Oxygen: Debian's KDE Oxygen colours with every text at 4.5:1 or more, under its own name; Debian's Oxygen
# stays selectable (queue row 68)
install -D -m 644 "$HERE/sparkyblack/color-schemes/SparkyStereoOxygen.colors" "$D/usr/share/color-schemes/SparkyStereoOxygen.colors"
cp -a "$SB_STYLE" "$D/usr/share/plasma/desktoptheme/sparkyblack"
# the panel's opacity is the person's choice in its settings, as in every look of the edition (queue row 685): libplasma
# reads the style's plasmarc, whose [AdaptiveTransparency] enabled=true lets Plasma's Opacity choice work
install -m 644 "$HERE/sparkyblack/desktoptheme/plasmarc" "$D/usr/share/plasma/desktoptheme/sparkyblack/plasmarc"
# the Plasma style's own colours with every text at 4.5:1 or more on its backgrounds (queue row 68)
install -m 644 "$HERE/sparkyblack/desktoptheme/colors" "$D/usr/share/plasma/desktoptheme/sparkyblack/colors"
localize_theme "$D/usr/share/plasma/desktoptheme/sparkyblack/metadata.desktop" "$HERE/sparkyblack/plasma-style-l10n.ini"
rsync -a --no-owner --no-group --exclude=.directory "$SB_ICONS/" "$D/usr/share/icons/sparkyblack/"   # .directory: a root-only folder-view file
localize_theme "$D/usr/share/icons/sparkyblack/index.theme" "$HERE/sparkyblack/icon-theme-l10n.ini"
cp -a "$SB_PLYMOUTH" "$D/usr/share/plymouth/themes/sparky-lines"
# Our own Qt 6 port of Pawel's sparky-black SDDM theme, under our own name (his is never modified)
cp -a "$HERE/sparkyblack/sddm/sparky-stereo-black" "$D/usr/share/sddm/themes/"
cp "$SB_GRUB" "$D/usr/share/sparky-stereo/grub/sparky-black.png"
control "$D" sparky-stereo-look-sparkyblack "sparky-stereo-look, kwin-style-aurorae, qt6ct" "plymouth, sddm" \
	"Sparky black look, end to end" \
	"Daniel Ramos's Sparky black: the global theme (fixed: it sets its" \
	"splash, names the cursor that exists, and uses the qt6ct style instead of" \
	"QtCurve, which has no Qt 6 build), the Plasma style, icons and cursor, the" \
	"Plymouth theme sparky-lines, the SDDM theme sparky-stereo-black (a Qt 6 port) and the GRUB" \
	"background (in /usr/share/sparky-stereo/grub, not activated). Its colours are Sparky" \
	"Stereo Oxygen: KDE's Oxygen with every text at 4.5:1 or more; Oxygen stays selectable."
cat >"$D/usr/share/doc/sparky-stereo-look-sparkyblack/copyright" <<'EOF'
Sparky black.
Global theme, Plasma style, icons, cursor, GRUB background: Copyright Daniel Ramos (Capitain Jack),
GPL-2.0-or-later (global theme) and GPL-3.0-or-later (Plasma style); based on Oxygen.
Plymouth sparky-lines: a modified Debian 8 "Jessie" lines theme, GPL-2.0-or-later.
SDDM sparky-stereo-black: David Edmundson, Pawel Pijanowski (pavroo), Daniel Ramos (Capitain Jack);
derived from the Breeze SDDM theme; ported to Qt 6 by Daniel Ramos (Capitain Jack) 2026.
Splash: Marco Martin (KDE, Oxygen), with the bottomRect fix by Daniel Ramos (Capitain Jack).
Sparky Stereo Oxygen colour scheme: KDE's Oxygen colour scheme (Debian's plasma-theme-oxygen), Copyright the Oxygen
team, GPL; texts brought to 4.5:1 and named Sparky Stereo Oxygen (2026, Daniel Ramos (Capitain Jack)).
On Debian systems the GPL is in /usr/share/common-licenses/.
EOF
build "$D" sparky-stereo-look-sparkyblack

# 3. QPlatinum, the System 8 look (Mac OS 8's Platinum appearance).
D=$WORK/sparky-stereo-look-qplatinum
T=$D/$LNF/org.sparkystereo.qplatinum
mkdir -p "$T/contents" "$D/usr/share/plasma/desktoptheme" "$D/usr/share/aurorae/themes" \
	"$D/usr/share/color-schemes"
cp "$HERE/qplatinum/org.sparkystereo.qplatinum/metadata.json" "$T/"
cp "$HERE/qplatinum/org.sparkystereo.qplatinum/contents/defaults" "$T/contents/"
cp -a "$SB/contents/splash" "$T/contents/"
cp "$HERE/sparkyblack/splash/Splash.qml" "$T/contents/splash/Splash.qml"   # bottomRect fix
cp -a "$QP" "$D/usr/share/plasma/desktoptheme/QPlatinum"
# the panel's opacity is the person's choice in its settings, as in every look of the edition (queue row 685)
install -m 644 "$HERE/qplatinum/desktoptheme/plasmarc" "$D/usr/share/plasma/desktoptheme/QPlatinum/plasmarc"
cp -a "$QPDECO" "$D/usr/share/aurorae/themes/QPlatinum22p"
# Zinjanthr0pus's four colour schemes with every text at 4.5:1 or more (queue row 68), from this recipe, the look's default;
# and beside them each as its author made it, under its own name ("... (zinjanthr0pus's original colours)") (Daniel,
# 2026-11-25: "on qplatinum - offer both, our is default")
cp "$HERE"/qplatinum/color-schemes/*.colors "$D/usr/share/color-schemes/"
cp "$HERE"/qplatinum/color-schemes-original/*.colors "$D/usr/share/color-schemes/"
control "$D" sparky-stereo-look-qplatinum \
	"sparky-stereo-look-sparkyblack, kwin-style-aurorae, qt6ct" "" \
	"QPlatinum look: the System 8 Platinum appearance" \
	"Zinjanthr0pus's QPlatinum Plasma style and colour schemes and the" \
	"QPlatinum22p window decoration, as a global theme with Sparky black's" \
	"icons, cursor and splash. Every text of the four colour schemes reads at" \
	"4.5:1 or more on its own backgrounds; each scheme as its author made it" \
	"stays selectable as \"... (zinjanthr0pus's original colours)\"."
cat >"$D/usr/share/doc/sparky-stereo-look-qplatinum/copyright" <<'EOF'
QPlatinum look.
QPlatinum Plasma style and colour schemes: Copyright Zinjanthr0pus, AGPL-3.0 (the LICENSE
file in /usr/share/plasma/desktoptheme/QPlatinum; its metadata says GPLv3); zinjanthr0pus on the KDE Store
(https://store.kde.org/p/1731975). The four colour schemes' texts brought to 4.5:1, hues kept (2026, Daniel Ramos
(Capitain Jack)); each also ships as its author made it (*Original.colors: only its name, in ten languages, and its
author's name and page as X-KDE-PluginInfo keys added).
QPlatinum22p window decoration: Niels / Zinjanthr0pus, GPL-3.0
(https://github.com/nielsvm/kde-aurorae-platinum; LICENSE in its theme folder).
Global theme definition: Copyright 2026 Daniel Ramos (Capitain Jack), GPL-3.0-or-later.
EOF
build "$D" sparky-stereo-look-qplatinum

# 4. Kubabbar Glass is built from its own source since milestone 2: ../kubabbar-glass/tools/build_packages.sh
#    (sparky-stereo-look-kubabbar-glass and sparky-stereo-gtk).

