# network-manager (the edition's)

Debian's network-manager 1.58.1-1 with the edition's patches, built by `build.sh` (row 1016):

- `ap-secondary-channel-below.patch`: an access point on the upper 20 MHz channel of its 40 MHz pair (5 GHz: 40, 48, 56, 64, 104, 112, 120, 128, 136, 144, 153, 161, 169, 177; 2.4 GHz: 8 and above) asks wpa_supplicant for the secondary channel below (`ht40=-1`); Debian's and upstream's NetworkManager ask above only, so hostapd served such a channel at 20 MHz without an error, or did not start it (48 at 80 MHz).
- `channels-5-9-ghz.patch`: channels 169, 173 and 177 are valid 5 GHz channels (the table ended at 165).

Upstream searched first (GitHub mirror's history of the files, GitLab issues and merge requests, Debian's bugs, the mailing list): no fix or report for either; both are written in the maintainers' own technique (upstream's lookup tables of 5763b9b4de and 499427a84e).
The wired link negotiation of ORDER 671 joins this series when it is built.

Proof: NetworkManager's own tests, green on the patched tree and red on Debian's code (`tools/nm-tests.sh` in the lane), and a hotspot served 40 and 80 MHz wide on 161 and 48 in the proof guest (`tests/sparky-stereo-hotspot`, case `nmwidth`).
`sparky-stereo-hotspot` reads the installed version (`+stereo3d`) and asks the width on such channels only with this build.
The build runs in a QEMU guest where a container cannot give bubblewrap what the Lean Code gate needs: `tools/recipe-in-guest/recipe-in-guest.sh sparky-os/packages/network-manager WORK SOURCE_DIR network-manager_1.58.1-1.dsc`.
