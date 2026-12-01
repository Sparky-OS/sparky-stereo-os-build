#!/bin/bash
# Row 1016, continuation 5: apt's plan on a machine like the station and the A10 (Steam's 32-bit set, so libnm0:i386
# from Debian), with the edition's NetworkManager offered at the edition's pin (1001), as an installed edition ranks
# its own packages. /r is a flat repository (tools/flat-repo.py) of the packages under test, its files at /r/pool.
# Prints the plan of an update (full-upgrade) and of "install network-manager", Inst, Remv and kept-back lines.
set -u
sh /run/https-only-apt.sh >/dev/null
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' >/etc/apt/preferences.d/edition
printf 'Types: deb\nURIs: file:/r\nSuites: ./\nTrusted: yes\n' >/etc/apt/sources.list.d/stage.sources
apt-get -qq update >/tmp/update.log 2>&1 || { cat /tmp/update.log; exit 1; }
echo "== installed before"
dpkg-query -W -f='${Package}:${Architecture} ${Version}\n' network-manager libnm0:amd64 libnm0:i386 steam-libs:i386 2>&1
echo "== the repository offers"
apt-cache madison libnm0:amd64 libnm0:i386 network-manager | grep -i 'file:/r' || true
for plan in "full-upgrade" "install network-manager" "--solver internal install network-manager"; do
	echo "== apt-get -s $plan"
	# shellcheck disable=SC2086
	apt-get -s $plan >/tmp/plan.txt 2>&1; echo "exit $?"
	grep -E '^(Inst|Remv|Conf) (libnm0|network-manager|steam|gir1.2-nm)' /tmp/plan.txt | sed 's/ \[.*\] / /' || true
	echo "Remv lines: $(grep -c '^Remv' /tmp/plan.txt)"
	sed -n '/kept back/,/^[0-9]/p' /tmp/plan.txt
	grep -E '^[0-9]+ upgraded' /tmp/plan.txt
	if grep -q '^E:' /tmp/plan.txt; then echo '-- apt says:'; sed -n '/^Solving dependencies/,$p;/^Some packages could not/,$p' /tmp/plan.txt | awk '!seen[$0]++'; fi
done
if [ "${INSTALL:-}" = 1 ]; then
	echo "== apt-get install network-manager (real, dpkg judges the files both architectures share)"
	DEBIAN_FRONTEND=noninteractive apt-get -y install network-manager >/tmp/install.txt 2>&1; echo "exit $?"
	grep -E 'trying to overwrite|different from other instances|^E:|^dpkg: error' /tmp/install.txt || echo "no dpkg error"
	dpkg-query -W -f='${Package}:${Architecture} ${Version} ${db:Status-Abbrev}\n' network-manager libnm0:amd64 libnm0:i386 steam-libs:i386
	echo "dpkg --audit: [$(dpkg --audit 2>&1)]"
	cmp /usr/share/doc/libnm0/copyright /usr/share/doc/libnm0/copyright && dpkg -L libnm0:i386 | grep -c . | sed 's/^/libnm0:i386 paths: /'
fi
