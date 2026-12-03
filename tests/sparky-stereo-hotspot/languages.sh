#!/bin/bash
# Row 1016: every message of sparky-stereo-hotspot in the ten languages, rendered by the problems engine as the person
# sees it. Runs inside a throwaway container as root (it writes catalogs and generates locales).
#   languages.sh DEB
# Red: before the package's catalogs are there, no language renders the sentence (the engine says the message is
# unknown or falls back). Green: every key, every language, its own text, placeholders filled, never the English one
# for a language other than English.
set -u
deb=${1:?the package}
fail=0
args() { # placeholders per key, from the English catalogue
	case $1 in
	LOCAL1 | LOCAL21 | LOCAL37) echo "165 20" ;;
	LOCAL41) echo "enx0 192.168.42.129" ;;
	LOCAL42) echo "5" ;;
	LOCAL43) echo "ufw enx0" ;;
	LOCAL44 | LOCAL46 | LOCAL47) echo "enx0" ;;
	LOCAL45) echo "enx0 2" ;;
	LOCAL10) echo "165 161" ;;
	LOCAL2) echo "161 30 2" ;;
	LOCAL4 | LOCAL28) echo "157 1" ;;
	LOCAL9 | LOCAL36) echo "nftables wlan0" ;;
	LOCAL19) echo "44 2 70" ;;
	LOCAL20) echo "52 radar" ;;
	LOCAL3 | LOCAL5 | LOCAL13 | LOCAL18 | LOCAL30 | LOCAL32 | LOCAL35) echo "165" ;;
	LOCAL29) echo "169" ;;
	LOCAL48 | LOCAL56 | LOCAL60) echo "161" ;;
	LOCAL51) echo "wlan0" ;;
	LOCAL53 | LOCAL54 | LOCAL55) echo "eth0 wlan0" ;;
	LOCAL31) echo "wlan0" ;;
	LOCAL11 | LOCAL12) echo "165, 161, 157" ;;
	LOCAL14 | LOCAL16 | LOCAL23) echo "x" ;;
	*) echo "" ;;
	esac
}
render() { # render LANG KEY: the sentence the engine says, without its package prefix
	local l=$1 k=$2
	# shellcheck disable=SC2046
	LANG=$l.UTF-8 LANGUAGE='' LC_ALL='' sparky-stereo-problems say sparky-stereo-hotspot "$k" $(args "$k") 2>&1 >/dev/null \
		| grep -v '(en)' | head -1 | sed 's/^sparky-stereo-hotspot: //'
}
langs="pl pt_BR fr de es ja ko zh_CN zh_TW"
for l in en_US pl_PL pt_BR fr_FR de_DE es_ES ja_JP ko_KR zh_CN zh_TW; do localedef -i "$l" -f UTF-8 "$l.UTF-8" 2>/dev/null; done
mkdir -p /tmp/pkg && dpkg-deb -x "$deb" /tmp/pkg
keys="$(seq 1 25 | sed 's/^/LOCAL/') $(seq 27 63 | sed 's/^/LOCAL/')"
# red: without the catalogs
red_ok=0
for k in LOCAL1 LOCAL10 LOCAL12; do
	t=$(render de_DE "$k")
	case $t in *"Kanal"*) ;; *) red_ok=$((red_ok + 1)) ;; esac
done
if [ "$red_ok" = 3 ]; then echo "CHECK PASS red: without the package's catalogs no sentence is rendered in German"; else echo "CHECK FAIL red rendered German already"; fail=1; fi
cp /tmp/pkg/usr/lib/systemd/catalog/sparky-stereo-hotspot*.catalog /usr/lib/systemd/catalog/
n=0
for k in $keys; do
	en=$(LANG=en_US.UTF-8 render en_US "$k")
	if [ -z "$en" ] || [ "$en" = "$k" ]; then echo "CHECK FAIL $k has no English text"; fail=1; continue; fi
	case $en in *%s*) echo "CHECK FAIL $k left a placeholder: $en"; fail=1 ;; esac
	for l in $langs; do
		loc=$l; case $l in pl) loc=pl_PL ;; fr) loc=fr_FR ;; de) loc=de_DE ;; es) loc=es_ES ;; ja) loc=ja_JP ;; ko) loc=ko_KR ;; esac
		t=$(render "$loc" "$k")
		if [ -z "$t" ] || [ "$t" = "$en" ] || [ "$t" = "$k" ]; then
			# a few short lines are the same words in another language (a channel number and MHz): told, not failed
			echo "CHECK FAIL $k in $l: '$t'"; fail=1
		else n=$((n + 1)); fi
		case $t in *%s*) echo "CHECK FAIL $k in $l left a placeholder"; fail=1 ;; esac
	done
done
echo "rendered $n sentences in nine languages besides English"
for l in de_DE ja_JP pt_BR; do echo "$l: $(render "$l" LOCAL10)"; done
[ "$fail" = 0 ] && echo "CHECK PASS every message in the ten languages" || echo "CHECK FAIL some message"
exit "$fail"
