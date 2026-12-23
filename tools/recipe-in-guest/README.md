# A recipe's build in a QEMU guest

The Lean Code gate of a package build runs programs in bubblewrap, which in a Docker container needs seccomp, AppArmor and the system paths unconfined, for the build user's container and never for root's (`sparky-os/repo/build-provenance.sh`).
Where those may not be relaxed, these scripts run the catalogue-rebuilds recipe's inner script (`sparky-os/packages/catalogue-rebuilds/build-in-container.sh`, unchanged) in a QEMU guest with the edition's own kernel, inside a confined container (only `/dev/kvm` passed):

1. `buildguest-build.sh SCRATCH KERNEL_DEB [OUT]`: the guest's root (`BUILD_IMAGE` plus devscripts, bubblewrap, iproute2, kmod and the kernel's modules; `/sbin/init` is `buildguest-init.sh`), 16 GiB sparse.
2. `catalogue-in-guest.sh WORK SOURCE_DIR DSC PREVIOUS_DIR ENTRY PATCH [PLAIN_OPTION]` with build.sh's own settings (`SPARKY_PUBLISHED_TREE`, `SPARKY_LC_ARCHIVE_DIR`, `SPARKY_BUILD_IMAGE`, `CODE_PATCH`, `CONTROL_*`, `SIBLINGS_DIR`): the same checksum, provenance and inputs at the same paths; QEMU's user networking reaches apt and the gate's archives; WORK receives what build.sh's container leaves there.

The guest brings its own `/run/as-build-user.sh`, which the recipes' inner scripts run their build and gate steps through: a plain `runuser`, because the guest has its own kernel and its root cannot reach the host's settings (`buildguest-init.sh`).
`buildguest-build.sh` puts the init into the root image, so a guest root made before 2026-12-23 stops at "/run/as-build-user.sh: No such file or directory": make it again.

Settings: `DOCKER_HOST`, `PREFIX` (container names), `CONTAINER_IDS` (a file collecting their IDs), `SCRATCH`, `BUILD_IMAGE`, `TOOLS_IMAGE`, `INITRD_DIR`.
First used for plasma-nm 4:6.7.4-2+stereo3d3+lc1 (row 1016).

`recipe-in-guest.sh RECIPE_DIR WORK SOURCE_DIR DSC` does the same for a per-package recipe that takes `SOURCE_DSC`, `BUILD_ROOT`, `OUT`, `LEAN_TOOLKIT`, `SPARKY_LC_ARCHIVE_CONFIG` and `SPARKY_LC_SCRATCH` (as kf6-networkmanager-qt's and network-manager's do), with `SPARKY_PUBLISHED_TREE` (at `/repo` for the link gate), `SPARKY_LC_ARCHIVE_DIR` and `SPARKY_BUILD_IMAGE`: the guest installs the source's build dependencies, bubblewrap and what Lean Code's source preparation adds (gcc, node-acorn, nodejs, perl, python3, python3-yaml), and runs the recipe as an ordinary user with nothing on its standard input (in the guest it would be the serial console, where a prompt such as dch's waits for ever); both runners give the guest no IPv6 (`-netdev user,ipv6=off`), which Docker's bridge could not route; the guest's init runs the input share's `run.sh` when there is one, else the catalogue's inner script.
First used for network-manager 1.58.1-1+stereo3d1+lc1 (row 1016).

`twin-in-guest.sh RECIPE_DIR WORK AMD64_OUT PREVIOUS_DIR` builds a recipe's i386 twin from the amd64 build's +lc1 source package in an i386 build guest (`buildguest-build.sh SCRATCH KERNEL_DEB buildguest-i386` with `PLATFORM=linux/386` and an i386 `BUILD_IMAGE`: the edition's 64-bit kernel runs the 32-bit root, `CONFIG_IA32_EMULATION`); the recipe brings its steps as `build-i386-in-container.sh` (the ones its `build-i386.sh` runs in an i386 container) and the comparison of the twins as `check-twins.py`, which runs at the end.
First used for network-manager's i386 packages (row 1016).
