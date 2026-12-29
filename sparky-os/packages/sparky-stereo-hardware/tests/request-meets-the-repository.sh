#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/29
# Copyright 2026 under the GNU GPL3 License
# Can apt meet the request Hardware Setup forms for each NVIDIA driver branch, against a tree of the edition's repository?
# The package's own setup_nvidia forms each request from the tree's indexes, and apt simulates it under that branch's pins.
# Nothing is installed: every apt-get but a simulation and every dpkg change is replaced by a line in the output.
#
#   request-meets-the-repository.sh TREE        TREE: a repository tree (dists/mashtabba and pool), read only
#
# Run in a throwaway Debian testing container whose apt sources hold Debian testing (main contrib non-free
# non-free-firmware). NVIDIA's CUDA source, the key and the pins are read from TREE's own packages. The container needs
# the network, or index files in /var/lib/apt/lists that already hold Debian's and NVIDIA's.
# HARDWARE_ACTIONS: another actions.sh to judge (default: the one beside this test). BRANCHES: default "open legacy-580xx".
# ARCHITECTURES: the sets to judge, a space between them (default "amd64 amd64,i386").
# Exit status: 0 every request can be met, 1 one cannot, 2 it could not be judged.
set -uo pipefail
[[ -e /.dockerenv ]] || { echo 'request-meets-the-repository: run it in a container' >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
TREE=$(cd "${1:?a repository tree}" && pwd) || exit 2
ACTIONS=${HARDWARE_ACTIONS:-$HERE/../lib/actions.sh}
read -r -a branches <<<"${BRANCHES:-open legacy-580xx}"
read -r -a architectures <<<"${ARCHITECTURES:-amd64 amd64,i386}"
T=$(mktemp -d) || exit 2
trap 'rm -rf "${T:?}"' EXIT
cannot() { echo "CANNOT JUDGE: $*"; echo "request-meets-the-repository: did not finish"; exit 2; }
[[ -r $ACTIONS ]] || cannot "no actions.sh at $ACTIONS"
[[ -r $TREE/dists/mashtabba/Release ]] || cannot "no dists/mashtabba/Release in $TREE"

# a private apt: the container's sources but the edition's, then TREE; its own lists, pins and cache
mkdir -p "$T/apt/sources.list.d" "$T/apt/preferences.d" "$T/lists/partial" "$T/cache/archives/partial" "$T/unpacked"
for f in /etc/apt/sources.list /etc/apt/sources.list.d/*; do
	[[ -f $f ]] || continue
	grep -qE 'repo\.sparkyos\.org|sparky-stereo-os|file:/' "$f" && continue
	cp "$f" "$T/apt/sources.list.d/${f##*/}"
done
[[ ! -e $T/apt/sources.list.d/sources.list ]] || mv "$T/apt/sources.list.d/sources.list" "$T/apt/sources.list.d/base.list"
printf 'deb [trusted=yes] file:%s mashtabba main\n' "$TREE" >"$T/apt/sources.list.d/tree.list"
cp /var/lib/apt/lists/*_* "$T/lists/" 2>/dev/null || true
export APT_CONFIG=$T/apt.conf

# apt_index ARCHITECTURES: read every index for this set of architectures (amd64 or amd64,i386)
apt_index() {
	cat >"$T/apt.conf" <<CONF
Dir::State::Lists "$T/lists";
Dir::Cache "$T/cache";
Dir::Etc::SourceList "/dev/null";
Dir::Etc::SourceParts "$T/apt/sources.list.d";
Dir::Etc::Preferences "/dev/null";
Dir::Etc::PreferencesParts "$T/apt/preferences.d";
APT::Sandbox::User "root";
APT::Architectures { "${1//,/\"; \"}"; };
Acquire::Languages "none";
CONF
	command apt-get update >"$T/update.log" 2>&1
}

# unpack PACKAGE: the newest PACKAGE of the tree, unpacked under $T/unpacked/PACKAGE
unpack() {
	local file
	file=$(command apt-cache show --no-all-versions "$1" 2>/dev/null | sed -n 's/^Filename: //p' | head -n1)
	[[ -n $file && -r $TREE/$file ]] || cannot "the tree has no package $1"
	dpkg-deb -x "$TREE/$file" "$T/unpacked/$1" || cannot "$file cannot be unpacked"
}
pins() { cp "$T/unpacked/$1"/etc/apt/preferences.d/* "$T/apt/preferences.d/" || cannot "$1 ships no pins"; }

apt_index amd64 || cannot "apt-get update failed: $(tail -n3 "$T/update.log")"
for package in sparky-stereo-apt sparky-stereo-hardware sparky-stereo-cuda-repo sparky-stereo-nvidia-driver-lock sparky-stereo-nvidia-legacy-580xx-driver-lock; do
	unpack "$package"
done
cp "$T/unpacked/sparky-stereo-cuda-repo/usr/share/sparky-stereo-cuda-repo/sparky-stereo-cuda.sources" "$T/apt/sources.list.d/" || cannot "no CUDA source in sparky-stereo-cuda-repo"
sed -i "s#/usr/share/keyrings/cuda-archive-keyring.gpg#$T/unpacked/sparky-stereo-cuda-repo&#" "$T/apt/sources.list.d/sparky-stereo-cuda.sources"

status=0
for set in "${architectures[@]}"; do
	for branch in "${branches[@]}"; do
		rm -f "$T"/apt/preferences.d/*
		pins sparky-stereo-apt
		pins sparky-stereo-hardware
		pins sparky-stereo-cuda-repo
		case $branch in
			open) pins sparky-stereo-nvidia-driver-lock ;;
			legacy-580xx) pins sparky-stereo-nvidia-legacy-580xx-driver-lock ;;
			*) cannot "unknown branch $branch" ;;
		esac
		apt_index "$set" || cannot "apt-get update failed: $(tail -n3 "$T/update.log")"
		# a missing outside index must not read as a request that cannot be met
		for arch in ${set//,/ }; do
			[[ $(command apt-cache show "libc6:$arch" 2>/dev/null) == 'Package: libc6'* ]] || cannot "no index of Debian testing for $arch"
		done
		[[ $'\n'$(command apt-cache show libnvidia-egl-xcb1 2>/dev/null) == *$'\nVersion: 1:'* ]] || cannot "no index of NVIDIA's CUDA repository"
		(
			set +u
			# shellcheck source=../lib/actions.sh
			source "$ACTIONS"
			# the four names below are read by the sourced file
			# shellcheck disable=SC2034
			ROOT=$T/root WORK=$T/work SHARE=$HERE/../lang
			mkdir -p "$ROOT" "$WORK"
			: >"$WORK/plan"
			: >"$WORK/errors"
			package_installed() { return 1; }
			foreign_i386() { [[ $set == *i386* ]]; }
			dpkg() { :; }
			# what setup_nvidia would change: only a simulation reaches apt
			env() {
				while [[ $1 == *=* ]]; do shift; done
				if [[ " $* " == *' --simulate '* ]]; then
					shift
					printf 'REQUEST apt-get %s\n' "$*"
					command apt-get "$@" >"$WORK/simulation" 2>&1
					local code=$?
					printf 'REQUEST exit %s\n' "$code"
					grep -E '^(E|W):|not found' "$WORK/simulation"
					return "$code"
				fi
				return 0
			}
			setup_nvidia "$branch"
		) >"$T/run.log" 2>&1
		code=$?
		echo "== branch $branch, architectures $set"
		grep -E '^(REQUEST|ERROR|E:)|not found' "$T/run.log"
		if ((code == 0)) && grep -qx 'REQUEST exit 0' "$T/run.log"; then
			echo "PASS $branch $set"
		else
			echo "FAIL $branch $set (setup_nvidia exit $code)"
			status=1
		fi
	done
done
if ((status)); then
	echo "request-meets-the-repository: failed, on $TREE with $ACTIONS"
else
	echo "request-meets-the-repository: passed, on $TREE with $ACTIONS"
fi
exit "$status"
