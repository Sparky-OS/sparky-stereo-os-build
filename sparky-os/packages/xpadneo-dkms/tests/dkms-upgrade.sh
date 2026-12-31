#!/bin/bash
# usage: dkms-upgrade.sh FLAVOUR... (as root in a throwaway container whose apt has Debian testing, deb-multimedia and the published edition; /debs: the new packages)
# FLAVOUR is what follows "7.3.7-" in a kernel name (stereo3d19, stereo3d19-v3, rt-stereo3d19). The published package, the upgrade, the removal and Debian's own package
# each build their module by DKMS against the edition's kernel headers. No module is loaded.
[ -f /.dockerenv ] || { echo "runs only in a container" >&2; exit 90; }
export DEBIAN_FRONTEND=noninteractive; f=0
ck() { local w=$1; shift; if "$@"; then echo "PASS $w"; else echo "FAIL $w"; f=1; fi; }
echo "== what a fresh installation of the new package would bring where no headers are installed"
cp /debs/xpadneo-dkms_*_all.deb /tmp/new.deb; apt-get -s install --no-install-recommends /tmp/new.deb | grep ^Inst | grep -E "headers|image|xpadneo"
h=(); for v in "$@"; do h+=(linux-headers-7.3.7-$v linux-headers-sparky-stereo$(case $v in rt-*) echo -rt;; *-v3) echo -v3;; esac)); done
apt-get install -y -qq --allow-downgrades --no-install-recommends "${h[@]}" dkms kmod > /tmp/h.log 2>&1 || { tail -20 /tmp/h.log; exit 92; }
ls /lib/modules; dpkg -l | grep -E "^ii +linux-headers" | awk '{print $2,$3}'
mods() { for k in /lib/modules/*; do k=${k##*/}; m=$(find /lib/modules/$k -name 'hid-xpadneo.ko*'); [ -n "$m" ] || { echo "$k: no module"; continue; }; modinfo -k $k $m | grep -E "^(version|vermagic):" | tr -s ' ' | tr '\n' ' '; modinfo $m | grep -E "^alias" | awk '{print $2}' | sort | md5sum | cut -c1-8; modinfo $m | grep ^parm | cut -d: -f2 | tr -d ' ' | sort | tr '\n' ' '; echo; n=$(modinfo $m | grep -c '^alias'); echo "$k aliases $n"; done; }
echo "== published"; apt-get install -y -qq --allow-downgrades xpadneo-dkms=0.1.3+lc1 > /tmp/p.log 2>&1; ck "published installs" test $? = 0; dkms status; ck "published built for every kernel" test "$(dkms status | grep -c installed)" = $#; mods; modinfo $(find /lib/modules -name 'hid-xpadneo.ko*' | head -1) | grep ^alias | sort > /tmp/a.pub
echo "== upgrade to the new"; apt-get install -y -qq --allow-downgrades /tmp/new.deb > /tmp/n.log 2>&1; ck "upgrade exit 0" test $? = 0; grep -iE "error|warn|bad" /tmp/n.log; dpkg-query -W xpadneo-dkms; dkms status; ck "new built for every kernel, the old one gone" test "$(dkms status | grep -c '0.10.5.*installed')/$(dkms status | wc -l)" = $#/$#; mods; modinfo $(find /lib/modules -name 'hid-xpadneo.ko*' | head -1) | grep ^alias | sort > /tmp/a.new
ck "the same controllers" cmp /tmp/a.pub /tmp/a.new; cat /tmp/a.new
m=$(find /lib/modules -name 'hid-xpadneo.ko*' | head -1); case $m in *.xz) xz -dc $m > /tmp/m.ko;; *.zst) zstd -dc $m > /tmp/m.ko;; *) cp $m /tmp/m.ko;; esac
ck "the driver plays rumble itself (input_ff_create, no memless)" bash -c "grep -aq input_ff_create /tmp/m.ko && ! grep -aq input_ff_create_memless /tmp/m.ko"
ls /usr/src | grep xpad; ls /usr/lib/udev/rules.d | grep xpad; ls /usr/lib/modprobe.d | grep xpad; dpkg --audit; dpkg -V xpadneo-dkms; apt-get check -qq; ck "apt-get check" test $? = 0
apt-get purge -y -qq xpadneo-dkms > /dev/null 2>&1; ck "purge leaves no module and no source" test -z "$(find /lib/modules /usr/src /var/lib/dkms -name '*xpadneo*')"
echo "== Debian's, for the comparison"; (cd /tmp && apt-get download -qq xpadneo-dkms=0.10.5-1 2>&1 | grep -v ^W; ls xpadneo-dkms_0.10.5-1_all.deb); apt-get install -y -qq --allow-downgrades /tmp/xpadneo-dkms_0.10.5-1_all.deb > /tmp/d.log 2>&1; ck "Debian's installs" test $? = 0; dkms status; mods; modinfo $(find /lib/modules -name 'hid-xpadneo.ko*' | head -1) | grep ^alias | sort | cmp - /tmp/a.pub && echo "Debian's names the same controllers"
echo "xpadneo row exit $f"; exit $f
