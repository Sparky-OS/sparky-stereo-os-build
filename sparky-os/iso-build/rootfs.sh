#!/bin/sh
# Builds the image's root file system: Sparky KDE 2026.09's package set on today's Debian testing,
# the edition (sparky-stereo with its desktop, system, hardware-support and look metas and their
# Recommends), the edition's kernel and no other (Daniel, 2026-10-24: Debian's kernel has no stereo 3D and
# is not shipped with the distribution; Secure Boot goes through Debian's shim and GRUB to our signed kernel
# once the edition's key is enrolled), NVIDIA's 615 userspace with the edition's open modules, the installer
# and the live system. Runs as root inside the build image (privileged, for the chroot's mounts).
# Mounts: /rootfs (the tree, on an SSD), /cache (apt's archives, outside the tree), /repo (EDITION_REPO=flat: the
# edition's development repository, read-only; live: empty), /stage (staged packages, a flat repository),
# /build, /edition-apt, /edition-lists, /edition-repo (read-only).
# EDITION_REPO: live (default, the published repository) or flat (/repo), as apt-setup.sh.
# Usage: rootfs.sh base|packages|all
set -eu
R=/rootfs
STEP=${1:-all}
EDITION_REPO=${EDITION_REPO:-live}
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8 EDITION_REPO

mounts() {
	mountpoint -q $R/proc || mount -t proc proc $R/proc
	# the kernel is the build host's: no package's script in the chroot writes its settings (row 1358). procps's own is stopped by
	# ischroot; this stops every other one. No step of these scripts writes there. Two commands in the braces, never `&&`: set -e
	# does not see a failure before `&&` (tests/supply-chain/test-build-loops.sh)
	mountpoint -q $R/proc/sys || { mount --bind $R/proc/sys $R/proc/sys; mount -o remount,bind,ro $R/proc/sys; }
	mountpoint -q $R/proc/sysrq-trigger || { mount --bind $R/proc/sysrq-trigger $R/proc/sysrq-trigger; mount -o remount,bind,ro $R/proc/sysrq-trigger; }
	mountpoint -q $R/sys || mount -t sysfs sys $R/sys
	mountpoint -q $R/dev || { mount --rbind /dev $R/dev; mount --make-rslave $R/dev; }
	mkdir -p $R/repo $R/stage $R/var/cache/apt/archives
	mountpoint -q $R/repo || mount --bind /repo $R/repo
	mountpoint -q $R/stage || mount --bind /stage $R/stage
	mountpoint -q $R/var/cache/apt/archives || mount --bind /cache $R/var/cache/apt/archives
	# the container's name resolution (docker run --add-host), so the chroot reaches the hosts the build names
	[ -f $R/etc/hosts ] || : > $R/etc/hosts
	mountpoint -q $R/etc/hosts || mount --bind /etc/hosts $R/etc/hosts
}
umounts() {
	for m in etc/hosts var/cache/apt/archives stage repo dev sys proc; do
		mountpoint -q $R/$m && umount -R $R/$m || true
	done
}
trap umounts EXIT
inr() { chroot $R "$@"; }
apt_in() { chroot $R apt-get -y -o Dpkg::Use-Pty=0 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@"; }

if [ "$STEP" = base ] || [ "$STEP" = all ]; then
	# Source presence and binary availability are different checks: a source alive only in sid needs review.
	python3 /build/check-base-gone-sources.py --gone /edition-lists/base-gone.tsv --sources /edition-lists/base-gone-sources.tsv
	echo "== $(date -u +%T) base: minbase from Debian testing"
	mmdebstrap --mode=root --variant=minbase --components=main,contrib,non-free,non-free-firmware --architectures=amd64 \
		--include=ca-certificates,curl,gnupg,apt-utils,dpkg-dev testing $R https://deb.debian.org/debian
	mounts
	# the build's own apt sources (removed before packing), keys and the edition's pins
	cp /build/apt-setup.sh $R/tmp/
	mkdir -p $R/edition-apt && cp /edition-apt/sparky-stereo /edition-apt/sparky-stereo-only-ours /edition-apt/sparky-stereo-deb-multimedia.sources $R/edition-apt/
	inr env EDITION_REPO=$EDITION_REPO sh /tmp/apt-setup.sh /
	rm -rf $R/edition-apt $R/tmp/apt-setup.sh $R/etc/apt/sources.list.d/debian.sources
	mv $R/etc/apt/sources.list.d/sparky.sources $R/etc/apt/sources.list.d/beta-build-sparky.sources
	# Debian's kernels never come in while the tree is built, whatever asks for them (the edition's kernels are
	# named linux-image-<release>-stereo3dN, without -amd64; plain linux-base stays, every kernel uses its tools)
	cat > $R/etc/apt/preferences.d/beta-build-no-debian-kernel <<'EOF'
Package: /^linux-(image|headers|binary|modules|signed|base)-.*amd64(-unsigned)?$/
Pin: release o=Debian
Pin-Priority: -1
EOF
	cat > $R/etc/apt/sources.list.d/beta-build-stage.sources <<'EOF'
Types: deb
URIs: file:/stage
Suites: ./
Trusted: yes
EOF
	# no services start in the chroot; DKMS on 4 threads
	printf '#!/bin/sh\nexit 101\n' > $R/usr/sbin/policy-rc.d; chmod 755 $R/usr/sbin/policy-rc.d
	mkdir -p $R/etc/dkms/framework.conf.d
	echo 'parallel_jobs=4' > $R/etc/dkms/framework.conf.d/beta-build.conf
	inr apt-get update
fi

if [ "$STEP" = packages ] || [ "$STEP" = all ]; then
	if [ "$STEP" = packages ]; then
		python3 /build/check-base-gone-sources.py --gone /edition-lists/base-gone.tsv --sources /edition-lists/base-gone-sources.tsv
	fi
	mounts
	# packages such as sparky-grub-theme and sparky-info run grub-mkconfig when they are configured, as on
	# an installed system. In a chroot it would probe the build machine's disks, and os-prober would mount
	# them, so both are stubs while the tree is built; pack.sh puts the real programs back.
	mkdir -p $R/boot/grub
	for f in /usr/bin/os-prober /usr/sbin/grub-mkconfig; do
		inr dpkg-divert --list "$f" | grep -q . || inr dpkg-divert --local --rename --add "$f"
		printf '#!/bin/sh\nexit 0\n' > "$R$f"; chmod 755 "$R$f"
	done
	# The programs out of the edition's selections (lists/not-selected.list: Konqueror and KTorrent, queue rows 679 and 680)
	# never come in while the tree is built, whatever recommends them (kde-baseapps recommends Konqueror): apt skips a
	# recommendation it cannot install, and stops on a package that depends on one of them. pack.sh drops the pin with the
	# build's others, so a finished system installs them when the person asks; written on resumed trees too.
	ns=$(grep -v '^#' /edition-lists/not-selected.list | grep . | tr '\n' ' ')
	[ -n "$ns" ] || { echo "rootfs: lists/not-selected.list names no package" >&2; exit 1; }
	# The downloads the installer brings to the person's machine (lists/install-downloads.list: digiKam's model files,
	# queue row 748) are pinned away the same way: sparky-stereo-desktop recommends them, and the image never carries a
	# declared download (check-no-install-downloads.py).
	dl=$(grep -v '^#' /edition-lists/install-downloads.list | grep . | tr '\n' ' ')
	[ -n "$dl" ] || { echo "rootfs: lists/install-downloads.list names no package" >&2; exit 1; }
	ns="$ns$dl"
	printf 'Package: %s\nPin: version *\nPin-Priority: -1\n' "${ns% }" > $R/etc/apt/preferences.d/beta-build-not-selected
	# The edition's ZFS carries upstream Linux 7.3 support. Remove the old build exclusion
	# on resumed trees too, then upgrade/install ZFS before configuring pending kernels.
	rm -f $R/etc/apt/preferences.d/beta-build-no-zfs
	inr apt-get update
	apt_in install zfs-dkms zfsutils-linux zfs-zed
	inr dpkg --configure -a
	# sparky-stereo-nvidia-driver-lock before any other package: its pin keeps NVIDIA's whole driver at the version the
	# edition's open module is built for (NVIDIA's CUDA repository moves ahead: 615.71.10-1 on 2026-10-25, while the
	# module is 615.71.09-2). Sparky KDE's set already brings NVIDIA's user space (libhwloc-plugins depends on
	# libxnvctrl0), and the hardware meta brings nvidia-detect: installed before the lock, they came at CUDA's newest
	# version, and the image's first full upgrade downgraded libxnvctrl0 to the locked one.
	# With it, sparky-stereo-cuda-repo: NVIDIA's CUDA repository (its source and key) and its pins, so CUDA updates and
	# NVIDIA's builds of Debian's own tools (dkms) do not replace Debian's. Both come from the edition's repository, and apt
	# reads NVIDIA's only after them, so nothing of NVIDIA's can come in before the lock and the pins.
	echo "== $(date -u +%T) the NVIDIA driver lock and NVIDIA's CUDA repository with its pins, before anything that brings NVIDIA's user space"
	apt_in install sparky-stereo-nvidia-driver-lock sparky-stereo-cuda-repo
	inr apt-get update
	echo "== $(date -u +%T) Sparky KDE 2026.09's package set"
	cp /build/base-list.sh /build/sparky-kde-2026.09.names /edition-lists/base-remove.list /edition-lists/base-gone.tsv $R/tmp/
	inr env NAMES=/tmp/sparky-kde-2026.09.names REMOVE=/tmp/base-remove.list GONE=/tmp/base-gone.tsv sh /tmp/base-list.sh > /tmp/base
	[ -s /tmp/base ] || { echo "rootfs: empty base list" >&2; exit 1; }
	echo "   $(wc -l < /tmp/base) names"
	# the answers SparkyLinux's own image carries: US keyboard, the firmware licences accepted
	printf '%s\n' "keyboard-configuration keyboard-configuration/layoutcode string us" \
		"firmware-ipw2x00 firmware-ipw2x00/license/accepted boolean true" \
		"firmware-ivtv firmware-ivtv/license/accepted boolean true" | inr debconf-set-selections
	apt_in install $(cat /tmp/base)
	echo "== $(date -u +%T) the edition: metas with their Recommends"
	apt_in install sparky-stereo-desktop sparky-stereo-system sparky-stereo-hardware-support sparky-stereo-look \
		sparky-stereo-calamares-branding
	echo "== $(date -u +%T) the edition's languages, input methods and language data with their Recommends"
	apt_in install sparky-stereo-languages
    # The complete language set is explicit; task payloads are hard dependencies.
    language_tasks=$(inr /usr/lib/sparky-stereo-language-tasks/languages list)
    [ -n "$language_tasks" ] || { echo "rootfs: empty language task manifest" >&2; exit 1; }
    apt_in install --no-install-recommends $language_tasks
    inr /usr/lib/sparky-stereo-language-tasks/languages verify all
	echo "== $(date -u +%T) the edition's top meta, without the optional role tasks"
	apt_in install --no-install-recommends sparky-stereo
	echo "== $(date -u +%T) kernels: the edition's kernel and its headers, no other; NVIDIA 615 with the edition's open modules"
	apt_in install linux-image-sparky-stereo linux-headers-sparky-stereo
	# at the versions sparky-stereo-nvidia-driver-lock holds: it was installed before the first package set
	apt_in install nvidia-driver nvidia-kernel-open-dkms-stereo3d libnvcuvid1 nvidia-vaapi-driver
	cp /build/boot-kernels.py $R/tmp/
	inr python3 /tmp/boot-kernels.py / || { echo "rootfs: a kernel that is not the edition's is in the tree" >&2; exit 1; }
	rm -f $R/tmp/boot-kernels.py
	cp /build/zfs-check.py $R/tmp/
	inr python3 /tmp/zfs-check.py / || { echo "rootfs: ZFS is not ready; see validation errors above" >&2; exit 1; }
	rm -f $R/tmp/zfs-check.py
	# nothing of zram or zswap of ours in the image, and the zram packages not installed (HOUSE-RULES "zram and zswap:
	# never ours, never on by default; the person may opt in"): every finding names its file and line
	cp /build/zram-check.py $R/tmp/
	inr python3 /tmp/zram-check.py / || { echo "rootfs: zram or zswap is in the tree; see the gate's findings above" >&2; exit 1; }
	rm -f $R/tmp/zram-check.py
	# nothing that downloads data while it is installed (a package declaring Sparky-Install-Download-Size, FlightGear's data): the games and
	# their data come when the person chooses them while installing, never on the ISO (Daniel, 2026-11-04; ORDER 399b)
	cp /build/check-no-install-downloads.py $R/tmp/
	inr python3 /tmp/check-no-install-downloads.py / || { echo "rootfs: a package that downloads data while it is installed, or FlightGear's data, is in the tree; see the gate's findings above" >&2; exit 1; }
	rm -f $R/tmp/check-no-install-downloads.py
	echo "== $(date -u +%T) command-not-found: its index is filled at build time, so a live session names the package of a missing program before anyone runs apt update"
	# apt-file's Contents targets are on (50apt-file.conf) and command-not-found's own hook (50command-not-found) builds the index
	# after every apt update: Debian's and deb-multimedia's files come that way. The build's own sources are flat repositories with
	# no Contents, so the edition's packages in them are listed here the way the published repository lists them.
	# The published repository has its Contents (EDITION_REPO=live); a flat development repository has none.
	inr apt-get update
	debs=$(find /repo /stage -name '*.deb' ! -name '*-dbgsym_*' 2>/dev/null)
	if [ -n "$debs" ]; then
		mkdir -p /tmp/cnf
		# shellcheck disable=SC2086
		python3 /edition-repo/make-contents.py /tmp/cnf "amd64 all" $debs
		cp /tmp/cnf/Contents-amd64 $R/var/lib/apt/lists/edition-build_main_Contents-amd64
		cp /tmp/cnf/Contents-all $R/var/lib/apt/lists/edition-build_main_Contents-all
	fi
	inr /usr/lib/cnf-update-db
	[ -s $R/var/lib/command-not-found/commands.db ] || { echo "rootfs: command-not-found's index is empty" >&2; exit 1; }
	# a Debian-only, a deb-multimedia-only and an edition-only program must be in it (cnf-check.py picks the deb-multimedia one)
	cp /build/cnf-check.py $R/tmp/
	inr python3 /tmp/cnf-check.py align_image_stack vlc-stereo || { echo "rootfs: command-not-found's index lacks a program of one of the three sources" >&2; exit 1; }
	rm -f $R/tmp/cnf-check.py
	# the image's first full upgrade neither downgrades nor removes anything: a package installed before the pin that
	# holds it is downgraded there (apt_preferences(5): P >= 1000 installs a version even as a downgrade), as
	# libxnvctrl0 was in the developer ISO of 2026-10-25
	echo "== $(date -u +%T) the image's first full upgrade, simulated: no downgrade, no removal"
	inr apt-get -s full-upgrade > /tmp/full-upgrade.sim
	sed -n 's/^Inst \([^ ]*\) \[\([^]]*\)\] (\([^ ]*\) .*/\1 \2 \3/p' /tmp/full-upgrade.sim | while read -r p old new; do
		if dpkg --compare-versions "$new" lt "$old"; then echo "downgrade: $p $old to $new"; fi
	done > /tmp/full-upgrade.bad
	sed -n 's/^Remv /removal: /p' /tmp/full-upgrade.sim >> /tmp/full-upgrade.bad
	if [ -s /tmp/full-upgrade.bad ]; then
		cat /tmp/full-upgrade.bad >&2
		echo "rootfs: the image's first full upgrade would downgrade or remove packages" >&2; exit 1
	fi
	echo "   $(grep -c '^Inst ' /tmp/full-upgrade.sim) installs or upgrades, no downgrade, no removal"
	apt_in clean
	inr dkms status
fi
echo "== $(date -u +%T) installed: $(inr dpkg-query -f '${binary:Package}\n' -W | wc -l) packages, $(du -sxh $R | cut -f1)"
