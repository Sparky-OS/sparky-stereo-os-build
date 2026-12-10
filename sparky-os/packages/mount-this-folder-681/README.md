# "Mount this folder…" on every network folder Dolphin shows (queue row 681)

kio-extras 4:26.08.3-1+stereo3d5+lc1, from the published +stereo3d2+lc1 (the newest generation on 2026-12-10: published in round r1208a; +stereo3d3 and +stereo3d4, the staged builds of milestone 1 and continuation 1, were never published, and this one generation carries all of them).

A right-click on a network folder offers "Mount this folder…"; the dialog proposes `~/Network/<name>` (created when missing) and "Mount again at login". Samba, SFTP, WebDAV and FTP are mounted there by rclone without the administrator; NFS, and Samba when the person picks "Faster, needs the administrator", are mounted by the kernel after the administrator's password (polkit, `auth_admin`). Every program then opens the folder as a local folder; Places lists it; "Unmount" on the network folder or on the mount folder takes it away. A fish folder, and any other kind with no safe mounter, says why it cannot be mounted.

## Design followed (Daniel's words, as recorded; the main session's readings marked)

- 2026-11-18: "one action we could add here is something like "mount this folder..." that lead to a dialog to choose (and if needed create) a mount point"; "show for all network folders dolhpin shows" (Samba first; the other kinds are the row's continuation).
- 2026-11-25: integrate the project that already does it: rclone's FUSE mount (already listed in Places by KDE's Solid), KIO's password server and KDE Wallet; the only new code is the action, its dialog and the helper that hands KIO's password to rclone.
- 2026-11-01: nothing fails silently: every failure is the unit's status text shown by the dialog, or a desktop notification when no dialog watches (a start at login, a server that stops answering while mounted).
- 2026-10-14 (row 66): "integrate with wallet": the password is read from and kept in KDE Wallet through KIO's password server, and reaches rclone only through a pipe it reads as its configuration (the kernel's Samba route: the helper's standard input, then mount.cifs's `PASSWD_FD`); never a file, a command line, a unit or a log.
- 2026-10-14: "where two paths appear differ, make sure it's a user option then and do both": Samba by rclone (the default) and by the kernel (faster, needs the administrator) are both offered.
- The main session's readings: a real mount every program sees; the mount point defaults under the home folder; "mount again at login" must not hold the login (measured in the continuation).

## Files

- `patches/kio-extras-mount-this-folder.patch`: the code (kio-extras' `mountfolder/`: the KFileItemAction plugin and its dialog, the launcher `kio-mount-folder`, the user units `kio-mount-folder@.service` and `kio-mount-folder-admin@.service`, the administrator's helper `kio-mount-folder-admin` with its polkit action `org.sparkylinux.sparkystereo.mountfolder.admin`, a unit test); development history on the lane's kio-extras branch `order681`. `make-patches.sh KIO_EXTRAS_TREE` writes both patches from that branch.
- `patches/kio-extras-mount-this-folder.po.patch` (a copy of `../../translations/kio-extras-mount-this-folder.po.patch`): the catalogue `kio-extras_mountfolder` in pl, pt_BR, fr, de, es, ja, ko, zh_CN and zh_TW, made by `translations.py` from the template of the sources (`msgfmt -c --check-format` passes for all nine).
- `overlay/control`: the published control with `rclone, fuse3, pkexec, cifs-utils, nfs-common` added to kio-extras' Depends.
- `overlay/kio-extras.install`: the published install file with `usr/share/polkit-1/actions/` added (the helper's polkit action).
- `overlay/kio-extras.install`: the published install file with `usr/share/polkit-1/actions/` (the helper's polkit action).
- `changelog/kio-extras.items`, `next-source.sh PUBLISHED.dsc OUT`, `round.sh WORK PUBLISHED_TREE ARCHIVE_DIR`: as `../kio-extras-thumbnails-642`.

## Dependencies added

- `rclone` (Debian testing 1.75.2-2; the mount), `fuse3` (Debian testing 3.18.3-1; `fusermount3`, which rclone's mount and the helper's clean-up of a stale mount call). Both checked with `apt-cache policy` in a Debian testing container on 2026-12-10.
- `pkexec` (policykit-1 128-1; runs the administrator's helper), `cifs-utils` (7.9; `mount.cifs`), `nfs-common` (`mount.nfs`): the kernel's route. All three are already on every image (SparkyLinux KDE's names list); the Depends keep the route working where someone removed them.

## Proof

The guest rig `tests/network-folder-mount/` (a QEMU guest with its own Samba server); the rows, captures and measurements are the lane's evidence. Skill: `kde-desktop-defaults`, [a network folder as a real mount](https://github.com/Sparky-OS/sparky-stereo-os/blob/main/skills/kde-desktop-defaults/references/network-folder-as-a-real-mount.md).
