# xpadneo-dkms

xpadneo-dkms 0.10.5-1+stereo3d1+lc1: Debian testing's own source with one patch.

Until 0.1.3 the edition had a package of its own, made from a snapshot of upstream's development line (commit 3879ba0f, 0.10.0+git), because Debian had none.
Debian's package (Michael Lloyd) builds the same module from the v0.10 maintenance line, names the same seven controllers and has newer fixes.
What our snapshot had and Debian's version lacks is the development line's rumble, which `patches/native-rumble.patch` carries (Kai Krakow).
The snapshot had also dropped the deprecated `enable_rolling_axis` option; it stays in, off by default, as upstream's maintenance line has it.

The package asks for `linux-headers-generic`, which the edition's headers packages (`linux-headers-sparky-stereo`, `-v3`, `-rt`) provide.

`prepare.py` corrects Debian's `preinst`, which took the kernel's name for the version in DKMS 3's status lines and left the earlier driver registered: the upgrade from 0.1.3 then stopped at "Could not locate dkms.conf file".
Our 0.1.3 did not take itself out either when more than one kernel was installed: its `prerm` asked `dkms status | grep -q .` under `pipefail`, and `dkms` ends on SIGPIPE once `grep` has its first line.

Build: as [glib2.0's](../glib2.0/README.md), with this folder, for amd64 only (`Architecture: all`).
Proof: `tests/dkms-upgrade.sh`, in a container with the published repository: the published module, the upgrade, the new module for every kernel flavour, the same controllers, the removal. No controller is attached and no module is loaded.
