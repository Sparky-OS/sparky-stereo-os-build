#!/bin/bash
# Build one module set out of tree against the published headers, inside the lane's tools container.
# usage (inside the container): build-set.sh NAME SRCROOT OUTROOT [HEADERS]
#   SRCROOT holds drivers/net/wireless/mediatek/mt76 (and, for a whole-stack set, net/mac80211 and net/wireless);
#   for the hwsim set it holds drivers/net/wireless/virtual.
# Writes OUTROOT/NAME/{*.ko,MANIFEST,SHA256SUMS,build.log}. Nothing is signed.
set -euo pipefail
name=${1:?set name}; src=${2:?source root}; out=${3:?output root}
hdr=${4:-/usr/src/linux-headers-7.3.4-stereo3d18}
[ -f "$hdr/Module.symvers" ] || { echo "build-set: no headers at $hdr" >&2; exit 2; }
dest="$out/$name"
rm -rf -- "$dest"; mkdir -p -- "$dest"
log="$dest/build.log"
jobs=4
mk() { make -C "$hdr" -j"$jobs" W= "$@" >>"$log" 2>&1; }
extra=()
order=()
if [ -d "$src/net/wireless" ]; then
	# whole-stack set: cfg80211 and mac80211 first, their symbols feed the next builds
	mk M="$src/net/wireless" modules
	mk M="$src/net/mac80211" KBUILD_EXTRA_SYMBOLS="$src/net/wireless/Module.symvers" modules
	extra=(KBUILD_EXTRA_SYMBOLS="$src/net/wireless/Module.symvers $src/net/mac80211/Module.symvers")
	cp "$src/net/wireless/cfg80211.ko" "$src/net/mac80211/mac80211.ko" "$dest/"
	order+=(cfg80211 mac80211)
fi
if [ -d "$src/drivers/net/wireless/mediatek/mt76" ]; then
	m="$src/drivers/net/wireless/mediatek/mt76"
	only=()
	if [ "${MT76_ONLY_MT7921E:-}" = 1 ]; then
		# an older tree whose other chips' drivers no longer build against these headers: the core and mt7921e only
		for c in MT7603E MT7615_COMMON MT7615E MT7663_USB_SDIO_COMMON MT7663U MT7663S MT7915E MT7996E MT7925_COMMON \
			MT7925E MT7925U MT76x0_COMMON MT76x0U MT76x0E MT76x2_COMMON MT76x2E MT76x2U MT76x02_LIB MT76x02_USB \
			MT7921U MT7921S MT792x_USB MT76_USB MT76_SDIO; do only+=("CONFIG_$c="); done
		echo "# built with only the mt76 core and mt7921e (MT76_ONLY_MT7921E=1)" >>"$log"
	fi
	mk M="$m" "${extra[@]}" "${only[@]}" modules
	for f in mt76.ko mt76-connac-lib.ko mt792x-lib.ko mt7921/mt7921-common.ko mt7921/mt7921e.ko; do
		cp "$m/$f" "$dest/"
	done
	order+=(mt76 mt76_connac_lib mt792x_lib mt7921_common mt7921e)
fi
if [ -d "$src/drivers/net/wireless/virtual" ]; then
	m="$src/drivers/net/wireless/virtual"
	mk M="$m" CONFIG_VIRT_WIFI= modules
	cp "$m/mac80211_hwsim.ko" "$dest/"
	order+=(mac80211_hwsim)
fi
[ ${#order[@]} -gt 0 ] || { echo "build-set: nothing to build under $src" >&2; exit 2; }
{
	echo "# set $name: modules in load order (unload in reverse); built $(date -u +%FT%TZ) against $(basename "$hdr")"
	echo "# compiler: $(gcc --version | head -1)"
	for mod in "${order[@]}"; do
		f="$(echo "$mod" | tr _ -).ko"
		[ -f "$dest/$f" ] || f="$mod.ko"
		printf '%s\t%s\t%s\t%s\n' "$mod" "$f" "$(modinfo -F vermagic "$dest/$f")" "$(modinfo -F srcversion "$dest/$f")"
	done
} >"$dest/MANIFEST"
(cd "$dest" && sha256sum -- *.ko MANIFEST >SHA256SUMS)
grep -c . "$dest/SHA256SUMS" >/dev/null
echo "build-set: $name OK ($(ls "$dest"/*.ko | wc -l) modules)"
