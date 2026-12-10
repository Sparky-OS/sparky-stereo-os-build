#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, queue row 681: writes this folder's two patches from the kio-extras work tree (branch order681 on
# upstream's v26.08.3, f9b94e7): the code, and the nine catalogues translations.py makes from the template of the
# sources (xgettext with KDE's keywords, as kio-extras' Messages.sh). The catalogues patch is copied to
# ../../translations/, where the edition keeps every translation it adds.
#   make-patches.sh KIO_EXTRAS_TREE
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TREE=$(cd "${1:?kio-extras tree}" && pwd)
BASE=f9b94e7
W=$(mktemp -d "${TMPDIR:-/tmp}/mount-this-folder-681-po-XXXXXX")
trap 'rm -rf "$W"' EXIT
git -C "$TREE" rev-parse --verify -q "$BASE^{commit}" >/dev/null || { echo "the tree lacks the base $BASE" >&2; exit 2; }
[ -z "$(git -C "$TREE" status --porcelain -- mountfolder CMakeLists.txt)" ] || { echo "the tree has uncommitted changes" >&2; exit 2; }
{
	cat <<'EOF'
Description: "Mount this folder…" on every network folder Dolphin shows
 A KFileItemAction plugin offers "Mount this folder…" on a network folder and
 "Unmount" on a mounted one. Samba, SFTP, WebDAV and FTP are mounted by rclone at
 the chosen folder (the user unit kio-mount-folder@.service runs the helper
 kio-mount-folder, which reaches the folder through KIO, takes the password
 through KIO's password server and KDE Wallet, and gives rclone its remote in a
 configuration read from a pipe). NFS, and Samba when the person chooses it, are
 mounted by the kernel through kio-mount-folder-admin, run by pkexec with the
 polkit action org.sparkylinux.sparkystereo.mountfolder.admin (auth_admin), which checks the
 source, the target and its own fixed options itself. fish, and any kind with no
 safe mounter, is said as not mountable. Edition only (queue row 681).
Author: Daniel Campos Ramos
Origin: vendor, https://github.com/Sparky-OS/sparky-stereo-os-build/tree/main/sparky-os/packages/mount-this-folder-681
Forwarded: not-needed
Last-Update: 2026-12-10
---
EOF
	git -C "$TREE" diff "$BASE" HEAD -- CMakeLists.txt mountfolder
} >"$HERE/patches/kio-extras-mount-this-folder.patch"
(cd "$TREE/mountfolder" && xgettext --from-code=UTF-8 -C --kde -ci18n -ki18n:1 -ki18nc:1c,2 -ki18np:1,2 -ki18ncp:1c,2,3 \
	-kxi18n:1 -kxi18nc:1c,2 -kxi18np:1,2 -kxi18ncp:1c,2,3 --package-name=kio-extras -o "$W/kio-extras_mountfolder.pot" ./*.cpp)
python3 -I "$HERE/translations.py" "$W/kio-extras_mountfolder.pot" "$W/po"
{
	cat <<'EOF'
Description: "Mount this folder…" (kio-extras_mountfolder) in pl, pt_BR, fr, de, es, ja, ko, zh_CN and zh_TW
 Made by sparky-os/packages/mount-this-folder-681/translations.py from the template of
 mountfolder/*.cpp. A first draft with AI assistance, pending review by native speakers.
Author: Daniel Campos Ramos
Forwarded: not-needed
Last-Update: 2026-12-10
---
EOF
	for l in pl pt_BR fr de es ja ko zh_CN zh_TW; do
		msgfmt -c --check-format -o /dev/null "$W/po/$l/kio-extras_mountfolder.po"
		diff -u --label /dev/null --label "b/po/$l/kio-extras_mountfolder.po" /dev/null "$W/po/$l/kio-extras_mountfolder.po" || true
	done
} >"$HERE/patches/kio-extras-mount-this-folder.po.patch"
cp "$HERE/patches/kio-extras-mount-this-folder.po.patch" "$HERE/../../translations/kio-extras-mount-this-folder.po.patch"
grep -c '^+msgid ' "$HERE/patches/kio-extras-mount-this-folder.po.patch" | sed 's/^/catalogue entries in the nine languages: /'
wc -l "$HERE/patches/kio-extras-mount-this-folder.patch"
