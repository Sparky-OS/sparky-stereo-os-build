# network-manager (the edition's)

Debian's network-manager 1.58.1-1 with the edition's patches, built by `build.sh` (row 1016):

- `ap-secondary-channel-below.patch`: an access point on the upper 20 MHz channel of its 40 MHz pair (5 GHz: 40, 48, 56, 64, 104, 112, 120, 128, 136, 144, 153, 161, 169, 177; 2.4 GHz: 8 and above) asks wpa_supplicant for the secondary channel below (`ht40=-1`); Debian's and upstream's NetworkManager ask above only, so hostapd served such a channel at 20 MHz without an error, or did not start it (48 at 80 MHz).
- `channels-5-9-ghz.patch`: channels 169, 173 and 177 are valid 5 GHz channels (the table ended at 165).
- `wired-link-negotiation-automatic.patch` (row 671): the automatic wired profile ("Wired connection N", `new_default_connection()`) and the profile completed for a card connected with no profile and no ethernet setting asked for (`complete_connection()`, as `nmcli device connect` sends it) carry `802-3-ethernet.auto-negotiate yes` with speed and duplex unset, so the link is negotiated (Plasma: Link negotiation Automatic). The property's own default stays `no`, so a stored profile without the key and every profile a person makes or edits keep their value; Ignore and Manual stay selectable and are honoured. `NetworkManager.conf`'s `[connection]` defaults cannot set this property (ethernet: cloned-mac-address, generate-mac-address-mask, mtu, wake-on-lan only). Test: `/defname/default_wired_setting` in `src/core/tests/test-wired-defname.c` (`tests/network-manager-wired-link/unit-test.sh`), rows in a guest with emulated cards (`tests/network-manager-wired-link`).

Upstream searched first (GitHub mirror's history of the files, GitLab issues and merge requests, Debian's bugs, the mailing list): no fix or report for the first two; both are written in the maintainers' own technique (upstream's lookup tables of 5763b9b4de and 499427a84e).
For the third (2026-12-09): `new_default_connection()` is the same on NetworkManager main (dd36b36b3e) as in 1.58.1; no merge request, issue or Debian bug asks for it; the default became `no` in 12b9d30ae6 (Francesco Giudici, NetworkManager 1.6), when NetworkManager began to apply the link properties. The e1000e loops reported with Automatic (GitLab #366 = Debian #950576, #762) were NetworkManager faults fixed in 1.22.8 and 1.32.12, whose fixes 1.58.1 carries.

Proof: NetworkManager's own tests, green on the patched tree and red on Debian's code (`tools/nm-tests.sh` in the lane), and a hotspot served 40 and 80 MHz wide on 161 and 48 in the proof guest (`tests/sparky-stereo-hotspot`, case `nmwidth`).
`sparky-stereo-hotspot` reads the installed version (`+stereo3d`) and asks the width on such channels only with this build.
The build runs in a QEMU guest where a container cannot give bubblewrap what the Lean Code gate needs: `tools/recipe-in-guest/recipe-in-guest.sh sparky-os/packages/network-manager WORK SOURCE_DIR network-manager_1.58.1-1.dsc`.

## The i386 twin

libnm0, gir1.2-nm-1.0 and libnm-dev are `Multi-Arch: same`, and Steam's 32-bit set (`steam-libs:i386`) depends on `libnm0:i386`: on a machine with Steam an amd64 build alone would take `libnm0:i386`, and Steam's set with it, out of the plan, or be kept back.
So the i386 packages are built from the amd64 build's own +lc1 source package, at the same version (`build-i386.sh WORK AMD64_OUT PREVIOUS_DIR`, its steps in `build-i386-in-container.sh`), with the amd64 build's options and profiles (`nocheck parallel=4`, profile `nocheck`, read from its buildinfo), Debian testing's build dependencies as the amd64 build had, and Debian's 1.58.1-1+b1 i386 packages as the link gate's predecessor.
`check-twins.py AMD64_OUT I386_WORK` then compares each `Multi-Arch: same` pair: every path both architectures ship must be the same bytes or link to the same target, and both carry one version (green on Debian's own twins, red on a copy with one changed file).
Where a container may not run unconfined: `tools/recipe-in-guest/twin-in-guest.sh sparky-os/packages/network-manager WORK AMD64_OUT PREVIOUS_DIR`, in an i386 guest root (`buildguest-build.sh` with `PLATFORM=linux/386`).
Both architectures are built from the same commit of this folder: a change here dates the source anew, so the amd64 packages are rebuilt with it.
