# sparky-stereo-hotspot: the guest proofs (row 1016)

The hotspot's proofs in a KVM guest with simulated radios (`mac80211_hwsim`), as skill `drivers`, reference "A hotspot that comes up where devices can join it", describes.
The guest has what a hotspot meets on a person's machine: the published edition kernel, Debian's NetworkManager, wpa_supplicant and hostapd, Debian's `docker.io` (its daemon makes the real `DOCKER-USER` chain and the drop policy), polkit, the published problems engine, and the upstream-signed regulatory database with Brazil's domain.

1. `guest-build.sh SCRATCH KERNEL_DEB PROBLEMS_DEB [OUT]` builds `SCRATCH/OUT/{root.ext4,initrd.gz,vmlinuz}` (settings: `BASE_IMAGE`, a `debian:testing` image pinned by its amd64 digest; `TOOLS_IMAGE`, an image with qemu-system-x86, e2fsprogs, busybox-static, cpio, kmod, xz-utils and zstd; `PREFIX` for the container names; `CONTAINER_IDS`, a file that collects their IDs).
2. `STAGE=FOLDER guest-run.sh SCRATCH SCENARIO [MINUTES]` boots one scenario with `sparky-stereo-hotspot_*_amd64.deb` from `FOLDER`; results in `SCRATCH/results/SCENARIO` (`proof.log` holds every `CHECK PASS` or `CHECK FAIL`). The guest runs a copy of this folder, so an edit here never reaches a running guest.
3. `languages.sh DEB`, run as root in a throwaway container with `locales` and the problems engine: every message in the ten languages.

Scenarios (each with its red, today's behaviour in the same guest): `start`, `rule`, `move`, `nojoin`, `override`, `firewall`, `band24` (boots with the world domain), `uplink`, `pkexec`; `explore` and `explore-drop` record the station events and the access point as they are.
`guest/hwsim_medium.py` is row 1019's radio medium (lane mt7922-linux-side-1019) with a frequency filter added.
