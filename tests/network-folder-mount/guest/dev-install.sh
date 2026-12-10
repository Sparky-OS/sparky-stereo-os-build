#!/bin/bash
# Row 681: in the guest, as root: put a work build of the mountfolder targets (dev-build.sh's files, shared as /stage/dev)
# where the package installs them, so a row runs the work tree before a package exists. The package's own rows install
# the .deb instead. Paths are read from the generated unit, never guessed.
set -euo pipefail
D=/stage/dev
libexec=$(sed -n 's#^ExecStart=\(.*\)/kio-mount-folder %f$#\1#p' "$D/kio-mount-folder@.service")
plugins=$(dirname "$(find /usr/lib -path '*/plugins/kf6/kfileitemaction' -type d | head -n1)")/kfileitemaction
install -D -m 755 "$D/kio-mount-folder" "$libexec/kio-mount-folder"
install -D -m 755 "$D/kio-mount-folder-admin" "$libexec/kio-mount-folder-admin"
install -D -m 644 "$D/mountfolderplugin.so" "$plugins/mountfolderplugin.so"
install -D -m 644 "$D/kio-mount-folder@.service" /usr/lib/systemd/user/kio-mount-folder@.service
install -D -m 644 "$D/kio-mount-folder-admin@.service" /usr/lib/systemd/user/kio-mount-folder-admin@.service
install -D -m 644 "$D/org.sparkylinux.sparkystereo.mountfolder.admin.policy" /usr/share/polkit-1/actions/org.sparkylinux.sparkystereo.mountfolder.admin.policy
for mo in "$D"/locale/*/kio-extras_mountfolder.mo; do
	[ -e "$mo" ] || continue
	l=$(basename "$(dirname "$mo")")
	install -D -m 644 "$mo" "/usr/share/locale/$l/LC_MESSAGES/kio-extras_mountfolder.mo"
done
systemctl --user -M person@ daemon-reload 2>/dev/null || true
echo "installed into $libexec and $plugins: $(sha256sum "$libexec/kio-mount-folder" "$libexec/kio-mount-folder-admin" "$plugins/mountfolderplugin.so" | cut -c1-12 | tr '\n' ' ')"
