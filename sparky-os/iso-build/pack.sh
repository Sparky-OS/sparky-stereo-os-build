#!/bin/sh
# Packs the ISO from the root file system with Sparky Backup Core Stereo, the way SparkyLinux packs its
# images (sparkybackup dist on the system itself), run in a chroot: the staged packages go in, the build's
# own apt sources, policy and DKMS signing key come out, and sparkybackup-stereo makes the ISO with the
# edition's kernel as its only kernel; the packer writes the boot menus from what the image holds.
# Runs as root inside beta-iso-lutz-build:1 (privileged). Mounts as rootfs.sh, plus /work (the packer's
# work tree) and /out (the ISO and its files), both outside the root file system.
# Environment: LABEL (menu label), ISONAME (file name), SIGNED_MODULES (optional: a folder whose
# lib/modules/... files replace the DKMS modules, signed with the edition's key by the main session),
# SIGNED_KERNEL (optional: the linux-image package signed with the edition's key, installed over the tree's),
# MOKCERT_FILE (optional: the edition's public Secure Boot certificate, DER, for the EFI image; default: the packer
# package's copy), EDITION_REPO (live or flat, as rootfs.sh),
# LEAN (1: the packer runs dpkg-stereo's pre-squashfs hook, the Lean Code projection, on the folders it squashes;
# 1 is mandatory for release builds; 0 requires ISO_PURPOSE=benchmark and a -nolean- name).
# The iso step packs from an overlay of the root file system (upper layer in /work), so the root file system is
# the same for every pack: two packs with LEAN=0 and LEAN=1 differ only in the hook.
# Usage: pack.sh configure|iso|all
set -eu
R=/rootfs
STEP=${1:-all}
LABEL=${LABEL:-Sparky Stereo OS 9 Mashtabba beta 2}
ISONAME=${ISONAME:-sparky-stereo-os-9-mashtabba-beta2-x86_64.iso}
LEAN=${LEAN:-1}
EDITION_REPO=${EDITION_REPO:-live}
case "$LEAN" in
1) ;;
0)
	[ "${ISO_PURPOSE:-release}" = benchmark ] || { echo "!! release images require LEAN=1"; exit 1; }
	case "$ISONAME" in *-nolean-*.iso) ;; *) echo "!! benchmark control needs a -nolean- ISO name"; exit 1 ;; esac ;;
*) echo "!! LEAN must be 0 or 1"; exit 1 ;;
esac
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
# dpkg-stereo's hooks stay quiet for every dpkg run of the build (the signed kernel's included): the image is
# projected once, in the iso step, when LEAN=1
export DPKG_STEREO_DISABLE=1 DPKG_STEREO_NO_PROJECT=1
inr() { chroot $R "$@"; }
apt_in() { chroot $R apt-get -y -o Dpkg::Use-Pty=0 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@"; }
mounts() {
	mountpoint -q $R/proc || mount -t proc proc $R/proc
	# the kernel is the build host's: no package's script in the chroot writes its settings (row 1358). procps's own is stopped by
	# ischroot; this stops every other one. No step of these scripts writes there. Two commands in the braces, never `&&`: set -e
	# does not see a failure before `&&` (tests/supply-chain/test-build-loops.sh)
	mountpoint -q $R/proc/sys || { mount --bind $R/proc/sys $R/proc/sys; mount -o remount,bind,ro $R/proc/sys; }
	mountpoint -q $R/proc/sysrq-trigger || { mount --bind $R/proc/sysrq-trigger $R/proc/sysrq-trigger; mount -o remount,bind,ro $R/proc/sysrq-trigger; }
	mountpoint -q $R/sys || mount -t sysfs sys $R/sys
	mountpoint -q $R/dev || { mount --rbind /dev $R/dev; mount --make-rslave $R/dev; }
	mkdir -p $R/repo $R/stage $R/var/cache/apt/archives $R/home/sparkybackup-sys $R/home/sparkybackup-out
	mountpoint -q $R/repo || mount --bind /repo $R/repo
	mountpoint -q $R/stage || mount --bind /stage $R/stage
	mountpoint -q $R/var/cache/apt/archives || mount --bind /cache $R/var/cache/apt/archives
	mountpoint -q $R/home/sparkybackup-sys || mount --bind /work $R/home/sparkybackup-sys
	mountpoint -q $R/home/sparkybackup-out || mount --bind /out $R/home/sparkybackup-out
}
# the container's name resolution (docker run --add-host) for apt in the chroot; never while the packer runs,
# or the image would carry the build's hosts file
hosts_on() { mountpoint -q $R/etc/hosts || mount --bind /etc/hosts $R/etc/hosts; }
umounts() {
	for m in etc/hosts home/sparkybackup-out home/sparkybackup-sys var/cache/apt/archives stage repo dev sys proc; do
		mountpoint -q $R/$m && umount -R $R/$m || true
	done
}
trap umounts EXIT
mounts

if [ "$STEP" = configure ] || [ "$STEP" = all ]; then
	echo "== $(date -u +%T) staged packages: the packer fork, hardware, service defaults, installer settings and branding, calamares, info, look, artwork, splash, boot, GRUB translations, headers 8.1"
	hosts_on
	# the build's sources and stubs (rootfs.sh) again, so the step can be repeated
	printf 'Types: deb\nURIs: file:/stage\nSuites: ./\nTrusted: yes\n' > $R/etc/apt/sources.list.d/beta-build-stage.sources
	if [ "$EDITION_REPO" = flat ]; then
		printf 'Types: deb\nURIs: file:/repo\nSuites: ./\nTrusted: yes\n' > $R/etc/apt/sources.list.d/sparky-stereo-build.sources
	fi
	printf 'Package: /^linux-(image|headers|binary|modules|signed|base)-.*amd64(-unsigned)?$/\nPin: release o=Debian\nPin-Priority: -1\n' \
		> $R/etc/apt/preferences.d/beta-build-no-debian-kernel
	printf '#!/bin/sh\nexit 101\n' > $R/usr/sbin/policy-rc.d; chmod 755 $R/usr/sbin/policy-rc.d
	for f in /usr/bin/os-prober /usr/sbin/grub-mkconfig; do
		inr dpkg-divert --list "$f" | grep -q . || inr dpkg-divert --local --rename --add "$f"
		printf '#!/bin/sh\nexit 0\n' > "$R$f"; chmod 755 "$R$f"
	done
	inr apt-get update
	echo "== $(date -u +%T) the edition's repository (Daniel, 2026-10-16): sparky-stereo-apt with its keyring, deb-multimedia's keyring package"
	# first, so its pin (o=Sparky Stereo OS at 1001) ranks the staged packages above SparkyLinux's for what follows.
	# The recipe's own copies of the files it ships go before its first install, so the package owns them; on a
	# second pack the package is there already, and its files are put back if anything removed them.
	apt_in install deb-multimedia-keyring
	if ! inr dpkg-query -W -f '${Status}' sparky-stereo-apt 2>/dev/null | grep -q 'ok installed'; then
		rm -f $R/etc/apt/sources.list.d/sparky-stereo-deb-multimedia.sources $R/etc/apt/keyrings/deb-multimedia-keyring.pgp \
			$R/etc/apt/preferences.d/sparky-stereo $R/etc/apt/preferences.d/sparky-stereo-only-ours
	fi
	apt_in install sparky-stereo-keyring
	apt_in -o Dpkg::Options::=--force-confmiss install --reinstall sparky-stereo-apt
	for f in sources.list.d/sparky-stereo.sources sources.list.d/sparky-stereo-deb-multimedia.sources preferences.d/sparky-stereo preferences.d/sparky-stereo-only-ours; do
		[ -s $R/etc/apt/$f ] || { echo "!! /etc/apt/$f is missing"; exit 1; }
	done
	inr apt-get update
	echo "== $(date -u +%T) the edition repository's current versions of every installed package it carries ($EDITION_REPO)"
	# only packages already in the image, and only upgrades: the edition's pin makes the repository's builds the candidates
	if [ "$EDITION_REPO" = flat ]; then idx=/repo/Packages; else idx=$(ls $R/var/lib/apt/lists/*repo.sparkyos.org_dists_mashtabba_main_binary-*_Packages | sed "s|^$R||" | tr '\n' ' '); fi
	# shellcheck disable=SC2086
	inr sh -c "cat $idx | awk '/^Package: /{print \$2}' | sort -u | xargs dpkg-query -W -f '\${Package} \${Status}\n' 2>/dev/null | awk '/ ok installed\$/{print \$1}'" > /tmp/beta-repo-installed.list
	apt_in install --only-upgrade $(cat /tmp/beta-repo-installed.list)
	rm -f /tmp/beta-repo-installed.list
	apt_in install --reinstall sparky-backup-core-stereo sparky-stereo-hardware sparky-stereo-service-defaults calamares-settings-sparky-stereo \
		calamares sparky-stereo-calamares-branding sparky-stereo-info sparky-stereo-look sparkyos-artwork sparkyos-plymouth sparky-stereo-boot
	apt_in install linux-image-sparky-stereo linux-headers-sparky-stereo
	# the edition's kernel release (linux-image-sparky-stereo depends on linux-image-<release>)
	KV=$(inr dpkg-query -W -f '${Depends}' linux-image-sparky-stereo | sed -n 's/^linux-image-\([^ ,]*\).*/\1/p')
	[ -n "$KV" ] && [ -f $R/boot/vmlinuz-$KV ] || { echo "!! the edition's kernel release ($KV) is not in /boot"; exit 1; }
	echo "   the edition's kernel: $KV"
	# the ISO ships one kernel (ORDER 297): an edition kernel published after the root file system was built comes in
	# beside the older one through the meta's new Depends, and nothing removes the older one; it goes here with its
	# module tree (DKMS's own kernel hooks remove its DKMS builds)
	cp /build/old-kernels.py $R/tmp/
	old=$(inr python3 /tmp/old-kernels.py / "$KV")
	rm -f $R/tmp/old-kernels.py
	if [ -n "$old" ]; then
		echo "   older edition kernels, purged: $(echo $old)"
		# shellcheck disable=SC2086
		apt_in purge $old
		for d in $R/usr/lib/modules/*; do
			r=$(basename "$d"); [ "$r" = "$KV" ] || [ -e $R/boot/vmlinuz-$r ] || rm -rf "$d"
		done
	fi
	echo "== $(date -u +%T) the boot chain in 3D (ORDER 138): the stereo Plymouth, sparky-stereo-boot, the stereo splash themes; GRUB's menu translated; Kubabbar Glass for Quick Settings"
	apt_in install plymouth libplymouth5 plymouth-themes plymouth-label sparky-stereo-boot sparky-stereo-plymouth sparky-stereo-grub-l10n \
		sparky-stereo-look-kubabbar-glass sparky-stereo-look-kubabbar-glass-menubar
	# Create Stereo in the file menus, which the installer's slides show (stereo-create, in no list yet)
	apt_in install stereo-create
	# Lean Code (ORDER 14): dpkg-stereo in both packs of a pair, so they differ only by the projection
	apt_in install dpkg-stereo
	echo "== $(date -u +%T) Plasma Login Manager as the display manager (Daniel's preference); SDDM stays installed, not started"
	echo "plasma-login-manager shared/default-x-display-manager select plasma-login-manager" | inr debconf-set-selections
	echo "sddm shared/default-x-display-manager select plasma-login-manager" | inr debconf-set-selections
	apt_in install plasma-login-manager
	echo /usr/bin/plasmalogin > $R/etc/X11/default-display-manager
	ln -sf /usr/lib/systemd/system/plasmalogin.service $R/etc/systemd/system/display-manager.service
	ls -l $R/etc/systemd/system/display-manager.service; cat $R/etc/X11/default-display-manager
	echo "== $(date -u +%T) the edition's removals (lists/base-remove.list) that the image still has"
	rm_list=$(grep -v '^#' /edition-lists/base-remove.list | while read -r p; do
		if [ -n "$p" ] && inr dpkg-query -W -f '${Status}' "$p" 2>/dev/null | grep -q 'ok installed'; then echo "$p"; fi; done)
	[ -z "$rm_list" ] || apt_in remove $rm_list
	# usbguard blocks USB keyboards and pointers present at boot (the boot lane's dev VM); it never goes in
	if inr dpkg-query -W -f '${Status}' usbguard 2>/dev/null | grep -q 'ok installed'; then apt_in purge usbguard; fi
	# the Stereo boot splash is the default (Daniel, 2026-10-24: "default plymouth, approved to stereo"): from
	# sparky-stereo-plymouth 20261025 the package makes it the distribution's default; with an older one the
	# recipe sets it and names it in sparkyos-plymouth's record, so that package's trigger puts it back
	if [ "$(inr plymouth-set-default-theme)" != sparky-stereo-lines ]; then
		inr plymouth-set-default-theme sparky-stereo-lines
		mkdir -p $R/var/lib/sparkyos-plymouth && echo sparky-stereo-lines > $R/var/lib/sparkyos-plymouth/theme
	fi
	echo "== $(date -u +%T) the default boot splash: $(inr plymouth-set-default-theme) (plymouthd.conf: $(sed -n 's/^Theme=//p' $R/etc/plymouth/plymouthd.conf))"
	# the packages SparkyLinux's securebootinstall requires, installed with their dependencies
	for p in libjcat1 grub-efi-amd64-signed-template shim-helpers-amd64-signed-template; do
		apt_in install --no-install-recommends "$p" || {
			echo "!! Secure Boot helper $p could not be installed. Repair the package sources and rebuild the image." >&2
			exit 1
		}
		status=$(inr dpkg-query -W -f '${db:Status-Status}' "$p") || {
			echo "!! Could not check Secure Boot helper $p. Repair the package database and rebuild the image." >&2
			exit 1
		}
		[ "$status" = installed ] || {
			echo "!! Secure Boot helper $p is not installed (status: $status). Repair the package and rebuild the image." >&2
			exit 1
		}
	done
	echo "== $(date -u +%T) GRUB's EFI packages for an offline UEFI install (calamares-settings-sparky-stereo's offline step)"
	O=/usr/share/sparky-stereo/offline-debs
	rm -rf "$R$O"; mkdir -p "$R$O/partial"
	GV=$(inr dpkg-query -W -f '${Version}' grub-efi-amd64-bin) || {
		echo "!! Cannot read the installed GRUB version. Repair grub-efi-amd64-bin and rebuild the image." >&2
		exit 1
	}
	[ -n "$GV" ] || { echo "!! Installed GRUB version is empty; rebuild the image after repairing GRUB." >&2; exit 1; }
	# Let APT resolve and download the complete installation transaction, including missing
	# dependencies, into this repository. Download-only never replaces grub-pc in the live image.
	apt_in -o "Dir::Cache::archives=$O" --download-only --reinstall install \
		"grub-efi=$GV" "grub-efi-amd64=$GV" \
		libjcat1 grub-efi-amd64-signed-template shim-helpers-amd64-signed-template || {
		echo "!! Offline Secure Boot package download failed. Repair the package sources/network and rebuild the image." >&2
		exit 1
	}
	(cd "$R$O" && dpkg-scanpackages -m . > Packages) || {
		echo "!! Offline Packages index could not be generated. Check the downloaded packages and rebuild the image." >&2
		exit 1
	}
	for p in grub-efi grub-efi-amd64 libjcat1 grub-efi-amd64-signed-template shim-helpers-amd64-signed-template; do
		grep -qx "Package: $p" "$R$O/Packages" || {
			echo "!! Offline installation package $p is missing from Packages. Repair the download and rebuild the image." >&2
			exit 1
		}
	done

	# the driver pool (ORDER 614; Daniel, 2026-10-05: "Debian's unmodified broadcom-sta-dkms goes on the ISO and is installed
	# only for a matching card, with its licence shown"): the packages of lists/driver-pool.list and the headers of every
	# kernel in the image, as Debian's own .deb files, in their own folder with their own index. sparky-stereo-hardware
	# installs broadcom-sta-dkms from here, with the network cut, only for a Broadcom card no kernel driver drives, after
	# the person has read the licence and said yes. The folder is not the installer's offline folder (offline-packages
	# removes that one after the installation) and nothing in it is installed by the image. Debian's package is copied as
	# apt fetched it: never unpacked, edited or rebuilt, and its copyright file (Broadcom's agreement) travels inside it
	# (Broadcom's Software License Agreement, 2.1 "complete, unmodified" and 2.3 "a copy of this Agreement accompanies such
	# distribution"). The compiler and make are in the image itself: the image builds its ZFS and NVIDIA modules (zfs-check.py).
	echo "== $(date -u +%T) the driver pool: Debian's packages of lists/driver-pool.list and the headers of the image's kernels, unmodified"
	DP=/usr/share/sparky-stereo/driver-debs
	rm -rf "$R$DP"; mkdir -p "$R$DP/partial"
	pool_names=$(grep -v '^#' /edition-lists/driver-pool.list | grep .) || {
		echo "!! lists/driver-pool.list is empty or unreadable. Repair the list and rebuild the image." >&2
		exit 1
	}
	pool_kernels=$(inr dpkg-query -W -f '${Package}\n' 'linux-image-[0-9]*') || {
		echo "!! Could not list the image's kernels for the driver pool. Repair the package database and rebuild the image." >&2
		exit 1
	}
	pool_kernels=$(printf '%s\n' "$pool_kernels" | grep -v -- '-lc-hr$' || true)
	[ -n "$pool_kernels" ] || { echo "!! The image has no kernel, so the driver pool has no headers to carry. Rebuild the image." >&2; exit 1; }
	pool_headers=$(printf '%s\n' "$pool_kernels" | sed 's/^linux-image-/linux-headers-/')
	# apt-get download fetches exactly these packages (Debian's from Debian, the edition's from its repository, also when that is
	# a flat folder) and copies each file into the folder as apt fetched it; no dependency comes with them
	# shellcheck disable=SC2086 # package names, one word each
	inr sh -c 'cd "$1" && shift && apt-get -o Dpkg::Use-Pty=0 download "$@"' sh "$DP" $pool_names $pool_headers || {
		echo "!! The driver pool download failed. Repair the package sources/network and rebuild the image." >&2
		exit 1
	}
	(cd "$R$DP" && dpkg-scanpackages -m . > Packages) || {
		echo "!! The driver pool's Packages index could not be generated. Check the downloaded packages and rebuild the image." >&2
		exit 1
	}
	# shellcheck disable=SC2086
	for p in $pool_names $pool_headers; do
		grep -qx "Package: $p" "$R$DP/Packages" || {
			echo "!! Driver pool package $p is missing from Packages. Repair the download and rebuild the image." >&2
			exit 1
		}
	done
	printf '%s\n' "Debian's packages, as apt fetched them, unmodified." \
		"They are installed by sparky-stereo-hardware only for hardware that needs them, after the person has read the licence in the package (usr/share/doc/NAME/copyright) and said yes." \
		"Packages is the index the installer checks each file against." >"$R$DP/README" || {
		echo "!! The driver pool's README could not be written. Check the image's disk and rebuild the image." >&2
		exit 1
	}

	apt_in clean
	echo "== $(date -u +%T) the image's apt sources: the build's own sources go; Debian, SparkyLinux (sparky-apt), deb-multimedia and NVIDIA's CUDA repository (sparky-stereo-cuda-repo) stay"
	rm -f $R/etc/apt/sources.list.d/beta-build-*.sources $R/etc/apt/sources.list.d/sparky-stereo-build.sources $R/etc/apt/preferences.d/beta-build-*
	# Debian's source in the format apt asks for (ORDER 660): apt says "some sources can be modernized" while the bootstrap's
	# one-line /etc/apt/sources.list is there. sparky-stereo-apt moves it when it is installed on it, here as on installed
	# machines (queue row 705): /etc/apt/sources.list.d/debian.sources, the same suite and components in the deb822 format. The
	# package is the one writer; the image takes its file, checked against the package's own (debian-source print), and
	# stops when the package left the old file or wrote another one. The copy the package kept of the build's file goes: it
	# records this build, not the machine the image is installed on.
	inr /usr/lib/sparky-stereo-apt/debian-source print > $R/tmp/debian.sources.expected || {
		echo "!! sparky-stereo-apt's debian-source cannot say Debian's source (see above): the image needs sparky-stereo-apt 20261211.705.1 or later and debian-archive-keyring." >&2; exit 1; }
	[ ! -e $R/etc/apt/sources.list ] || {
		echo "!! /etc/apt/sources.list is still in the image: sparky-stereo-apt moves the bootstrap's file when it is installed (its postinst said why it did not, in the build log)." >&2; exit 1; }
	cmp -s $R/tmp/debian.sources.expected $R/etc/apt/sources.list.d/debian.sources || {
		echo "!! /etc/apt/sources.list.d/debian.sources is missing or is not sparky-stereo-apt's (debian-source print): the image must carry the file installed machines get." >&2; exit 1; }
	rm -f $R/tmp/debian.sources.expected $R/var/backups/sparky-stereo-apt/*/etc/apt/sources.list
	[ ! -d $R/var/backups/sparky-stereo-apt ] || find $R/var/backups/sparky-stereo-apt -depth -type d -empty -delete
	# a source file of a package that dpkg parked beside the build's hand-written one (FILE.dpkg-dist) becomes the file, so
	# the image carries the package's own and nothing is left beside it
	for f in $R/etc/apt/sources.list.d/*.dpkg-dist; do
		[ -e "$f" ] && mv "$f" "${f%.dpkg-dist}"
	done
	# the build's own copy of deb-multimedia's key goes once no source names it (the package's source names the keyring package's)
	grep -rqs '/etc/apt/keyrings/deb-multimedia-keyring.pgp' $R/etc/apt/sources.list.d || rm -f $R/etc/apt/keyrings/deb-multimedia-keyring.pgp
	left=$(find $R/etc/apt -name '*.dpkg-*' -o -name '*.list' -size +0 -o -name 'sources.list')
	[ -z "$left" ] || { echo "!! Left in the image's apt configuration: $left. The image must carry deb822 sources only and no parked copy." >&2; exit 1; }
	inr apt-cache policy >/dev/null || { echo "!! apt cannot read the image's sources after the clean-up." >&2; exit 1; }
	rm -f $R/usr/sbin/policy-rc.d $R/etc/dkms/framework.conf.d/beta-build.conf
	# the real os-prober and grub-mkconfig, stubs while the tree was built (rootfs.sh)
	for f in /usr/bin/os-prober /usr/sbin/grub-mkconfig; do
		if inr dpkg-divert --list "$f" | grep -q local; then rm -f "$R$f"; inr dpkg-divert --local --rename --remove "$f"; fi
	done
	rm -f $R/boot/grub/grub.cfg
	if [ -n "${SIGNED_KERNEL:-}" ] && [ -f "$SIGNED_KERNEL" ]; then
		echo "== $(date -u +%T) the stereo kernel signed with the edition's key: $(basename "$SIGNED_KERNEL")"
		cp "$SIGNED_KERNEL" $R/tmp/signed-kernel.deb
		inr dpkg -i /tmp/signed-kernel.deb
		rm -f $R/tmp/signed-kernel.deb
	fi
	if [ -n "${SIGNED_MODULES:-}" ] && [ -d "$SIGNED_MODULES/lib/modules" ]; then
		echo "== $(date -u +%T) DKMS modules signed with the edition's key"
		cp -a "$SIGNED_MODULES/lib/modules/." $R/lib/modules/
		inr depmod -a "$KV"
	fi
	# the boot image of the edition's kernel with the splash chosen above (and the signed modules)
	inr update-initramfs -u -k "$KV"
	cp /build/boot-kernels.py $R/tmp/
	inr python3 /tmp/boot-kernels.py / || { echo "!! a kernel that is not the edition's is in the tree"; exit 1; }
	rm -f $R/tmp/boot-kernels.py
	# Missing ZFS or modules for any shipped kernel must stop image packing.
	cp /build/zfs-check.py $R/tmp/
	inr python3 /tmp/zfs-check.py / || { echo "!! ZFS is not ready in the image; see validation errors above" >&2; exit 1; }
	rm -f $R/tmp/zfs-check.py
	# nothing of zram or zswap of ours in the image, and the zram packages not installed (HOUSE-RULES "zram and zswap:
	# never ours, never on by default; the person may opt in"): every finding names its file and line
	cp /build/zram-check.py $R/tmp/
	inr python3 /tmp/zram-check.py / || { echo "!! zram or zswap is in the image; see the gate's findings above" >&2; exit 1; }
	rm -f $R/tmp/zram-check.py
	# nothing that downloads data while it is installed (a package declaring Sparky-Install-Download-Size, FlightGear's data): the games and
	# their data come when the person chooses them while installing, never on the ISO (Daniel, 2026-11-04; ORDER 399b)
	cp /build/check-no-install-downloads.py $R/tmp/
	inr python3 /tmp/check-no-install-downloads.py / || { echo "!! a package that downloads data while it is installed, or FlightGear's data, is in the image; see the gate's findings above" >&2; exit 1; }
	rm -f $R/tmp/check-no-install-downloads.py
	# DKMS's signing key never ships: one key in the image would be every installed machine's key (dkms-project/dkms
	# #574; dkms signs nothing and makes no key in a chroot unless try_sign_modules=true, #575). Each installed system
	# makes its own and signs the image's DKMS modules at its first boot (dkms-sign-unsigned.service), and GRUB's menu
	# offers to enroll it (sparky-stereo-boot). Said in the build log, with what was found.
	found=
	for f in mok.key mok.pub; do [ -e $R/var/lib/dkms/$f ] && found="$found $f"; done
	found=${found# }
	echo "== $(date -u +%T) DKMS signing key of the chroot: ${found:-none}; removed if found, because one key in the image would be every installed machine's key; each installed system makes its own at its first boot, which signs the image's DKMS modules (dkms-sign-unsigned.service), and GRUB's menu offers to enroll it"
	rm -f $R/var/lib/dkms/mok.key $R/var/lib/dkms/mok.pub
	# each installed system gets its own identity
	: > $R/etc/machine-id; rm -f $R/var/lib/dbus/machine-id
	rm -f $R/etc/nvme/hostid $R/etc/nvme/hostnqn
	rm -f $R/etc/ssh/ssh_host_*
	echo "== $(date -u +%T) the Stereo profile's values"
	# the kernels, menus and certificate of a pack come from the environment (pack.sh's iso step); the image's own
	# profile keeps its defaults: the running kernel, no second kernel, the package's menus and certificate
	C=$R/etc/sparkybackup/sparkybackup-stereo.conf
	sed -i -e "s|^ISOLABELFULL=.*|ISOLABELFULL=\"$LABEL\"|" -e "s|^CUSTOMISO=.*|CUSTOMISO=\"$ISONAME\"|" \
		-e 's|^LIVEKERNEL=.*|LIVEKERNEL="${SPARKY_LIVEKERNEL:-}"|' -e 's|^LIVEKERNEL2=.*|LIVEKERNEL2=""|' \
		-e 's|^BOOTMENUS="\([^"$]*\)"|BOOTMENUS="${SPARKY_BOOTMENUS:-\1}"|' -e 's|^MOKCERT="\([^"$]*\)"|MOKCERT="${SPARKY_MOKCERT:-\1}"|' $C
	grep -q '^OUTDIR=' $C || printf 'OUTDIR="/home/sparkybackup-out"\n' >> $C
	grep -v '^#' $C | grep -v '^$'
fi

if [ "$STEP" = iso ] || [ "$STEP" = all ]; then
	# the packer squashes every top folder of / but a fixed list: the build's own mount points go first
	for m in var/cache/apt/archives stage repo; do mountpoint -q $R/$m && umount $R/$m || true; done
	rmdir $R/stage $R/repo 2>/dev/null || true
	umounts
	# the packer's work folder from the last pack goes first: it would otherwise carry that pack's files (its package
	# list) into this image
	rm -rf /work/sparkybackup-sys
	# an overlay of the root file system: what the packer and the hook change stays in the upper layer, so every
	# pack starts from the same root file system
	O=/lean-merged U=/overlay
	rm -rf $U/upper $U/work; mkdir -p $U/upper $U/work $O
	mount -t overlay overlay -o lowerdir=$R,upperdir=$U/upper,workdir=$U/work $O
	R=$O
	trap 'umounts; umount $O 2>/dev/null || true' EXIT
	mounts
	for m in var/cache/apt/archives stage repo; do mountpoint -q $R/$m && umount $R/$m || true; done
	rmdir $R/stage $R/repo 2>/dev/null || true
	hook=
	if [ "$LEAN" = 1 ]; then
		hook=/usr/lib/dpkg-stereo/presquashfs-hook
		[ -x $R$hook ] || { echo "!! LEAN=1 needs dpkg-stereo's $hook in the image"; exit 1; }
	fi
	# the image's name and label for this pack (a pair of packs from one configured tree differs in name)
	sed -i -e "s|^ISOLABELFULL=.*|ISOLABELFULL=\"$LABEL\"|" -e "s|^CUSTOMISO=.*|CUSTOMISO=\"$ISONAME\"|" $R/etc/sparkybackup/sparkybackup-stereo.conf
	KV=$(inr dpkg-query -W -f '${Depends}' linux-image-sparky-stereo | sed -n 's/^linux-image-\([^ ,]*\).*/\1/p')
	[ -n "$KV" ] && [ -f $R/boot/vmlinuz-$KV ] || { echo "!! the edition's kernel release ($KV) is not in /boot"; exit 1; }
	# the certificate for MokManager, in the packer's work folder (outside the image); the packer writes the menus from
	# what the image and the medium hold (sparky-backup-core-stereo's stereo/gen-menus.py)
	P=/usr/lib/sparkybackup/stereo
	[ -f $R$P/gen-menus.py ] || { echo "!! sparky-backup-core-stereo without stereo/gen-menus.py (20261025 or newer is needed)"; exit 1; }
	rm -rf /work/menus-cert; mkdir -p /work/menus-cert
	cp "${MOKCERT_FILE:-$R$P/secureboot/sparky-stereo-secureboot-2026.der}" /work/menus-cert/sparky-stereo-secureboot-2026.der
	echo "== $(date -u +%T) default live kernel $KV, kernels in /boot: $(ls $R/boot | sed -n 's/^vmlinuz-//p' | tr '\n' ' '); MokManager's certificate: $(sha256sum /work/menus-cert/*.der | cut -c1-64)"
	echo "== $(date -u +%T) LEAN=$LEAN hook=${hook:-none}; top folders of the image: $(ls $R | tr '\n' ' ')"
	echo "== $(date -u +%T) sparkybackup-stereo dist"
	t0=$(date +%s)
	inr env PRESQUASHFS_HOOK="$hook" LEANCODE_JOBS=4 SPARKY_LIVEKERNEL="$KV" \
		SPARKY_MOKCERT=/home/sparkybackup-sys/menus-cert/sparky-stereo-secureboot-2026.der sparkybackup-stereo dist
	echo "== $(date -u +%T) packed in $(( $(date +%s) - t0 )) s (LEAN=$LEAN)"
	# the projection's build record beside the ISO
	for f in lean-code-projection.tsv lean-code-left.tsv; do
		[ -f /work/sparkybackup-sys/$f ] && xz -T1 -c /work/sparkybackup-sys/$f > /out/$ISONAME.${f%.tsv}.tsv.xz
	done
	if [ "$LEAN" = 1 ]; then
		# Bind the successful pre-squashfs pass to the final ISO, not just its name.
		cp /work/sparkybackup-sys/lc-image.json /out/$ISONAME.lc-image.json
		PYTHONPATH="$R/usr/lib/dpkg-stereo" python3 -m lean.release seal-iso \
			"/out/$ISONAME" "/out/$ISONAME.lean-code-projection.tsv.xz" "/out/$ISONAME.lc-image.json"
	fi
	ls -la /out
fi
