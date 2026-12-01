#!/bin/bash
# Row 1016, continuation 5: apt's plan on the A10-like machine (a10like-build.sh): today's Debian testing, the edition's
# published tree (/pub, its own key), the round's pool (/round, a flat index with the edition's origin) and the four
# staged sources (/r), the edition's archives pinned at 1001 as an installed edition pins them.
set -u
sh /run/https-only-apt.sh >/dev/null
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' >/etc/apt/preferences.d/edition
printf 'Types: deb\nURIs: file:/pub\nSuites: mashtabba\nComponents: main\nSigned-By: /run/edition.gpg\n' >/etc/apt/sources.list.d/edition.sources
printf 'Types: deb\nURIs: file:/round\nSuites: ./\nTrusted: yes\n' >/etc/apt/sources.list.d/round.sources
printf 'Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /run/dmo.gpg\n' >/etc/apt/sources.list.d/dmo.sources
printf 'Types: deb\nURIs: file:/r\nSuites: ./\nTrusted: yes\n' >/etc/apt/sources.list.d/stage.sources
apt-get -qq update >/tmp/update.log 2>&1 || { cat /tmp/update.log; exit 1; }
echo "== installed before"
dpkg-query -W -f='${Package}:${Architecture} ${Version}\n' network-manager libnm0:amd64 libnm0:i386 network-manager-sstp ppp steam-libs:i386
for plan in "upgrade" "full-upgrade" "install sparky-stereo-hotspot plasma-nm network-manager kdeconnect"; do
	echo "== apt-get -s $plan"
	# shellcheck disable=SC2086
	apt-get -s $plan >/tmp/plan.txt 2>&1; echo "exit $?"
	grep -E '^(Inst|Remv) (libnm0|network-manager|ppp|sstp|libsstp|steam|sparky-stereo-hotspot|plasma-nm |kdeconnect)' /tmp/plan.txt | sed 's/ \[[^]]*\] / /' || true
	echo "Remv lines: $(grep -c '^Remv' /tmp/plan.txt)"; grep '^Remv' /tmp/plan.txt | head -20
	sed -n '/kept back/,/^[0-9]/p' /tmp/plan.txt
	grep -E '^[0-9]+ upgraded' /tmp/plan.txt
	if grep -q '^E:' /tmp/plan.txt; then echo '-- apt says:'; sed -n '/unmet dependencies/,$p' /tmp/plan.txt | head -30; fi
done
