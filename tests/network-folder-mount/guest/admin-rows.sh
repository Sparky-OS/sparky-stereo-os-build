#!/bin/bash
# Row 681, in the guest as root: the kernel route's helper (kio-mount-folder-admin) on its own, as pkexec runs it (root,
# PKEXEC_UID naming the person), green and red. Each row prints its exit code and what the kernel's table holds after it.
# The polkit side (the administrator's password asked in the session) is proved separately, through the action.
set -u
H=$(sed -n 's#.*exec.path">\(.*\)</annotate>.*#\1#p' /usr/share/polkit-1/actions/org.sparkylinux.sparkystereo.mountfolder.admin.policy)
N=/home/person/Network
row() { # NAME EXPECTED_CODE UID ARGS... (standard input from $IN)
	local name=$1 want=$2 uid=$3; shift 3
	local err; err=$(printf '%b' "${IN:-}" | env -i PKEXEC_UID="$uid" "$H" "$@" 2>&1 >/dev/null); local rc=$?
	printf '%-28s want %-3s got %-3s %s  %s\n' "$name" "$want" "$rc" "$([ "$rc" = "$want" ] && echo PASS || echo FAIL)" "$err"
}
mounted() { awk -v m="$1" '$5==m{for(i=6;i<=NF;i++) if($i=="-"){print $(i+1), $(i+2), $(i+3); break}}' /proc/self/mountinfo; }
id visitor >/dev/null 2>&1 || useradd -m -u 1001 -s /bin/bash -c Visitor visitor
runuser -u person -- mkdir -p "$N/nfs-green" "$N/smb-green" "$N/full" "$N/real"
runuser -u person -- touch "$N/full/something"
runuser -u visitor -- mkdir -p /home/visitor/Network/v
chmod 755 /home/visitor
install -d -o root -g root "$N/rootowned"
ln -sfn /etc "$N/link-to-etc"
ln -sfn "$N/real" "$N/link-dir"
echo "helper: $H"
echo "== green"
row nfs-mount 0 1000 mount nfs fileserver:/srv/nfs/shared "$N/nfs-green"
echo "   table: $(mounted "$N/nfs-green")"
echo "   the person lists it: $(runuser -u person -- ls "$N/nfs-green" | tr '\n' ' ')"
echo "   record: $(cat /run/kio-mount-folder/* 2>/dev/null | tr '\n' ' ')"
IN="person\n\n$(head -n1 /secrets/smb)\n" row cifs-mount 0 1000 mount cifs //fileserver/docs "$N/smb-green"
echo "   table: $(mounted "$N/smb-green")"
echo "   owner seen by the person: $(stat -c %U "$N/smb-green/readme.txt"); writes: $(runuser -u person -- sh -c "echo w > $N/smb-green/admin-row.txt" && echo ok)"
echo "   the Samba password in any process environment but the test WebDAV servers' own (srv-dav, srv-davs): $(for f in $(grep -l -a -F -f /secrets/smb /proc/[0-9]*/environ 2>/dev/null); do grep -q srv-dav "${f%environ}cgroup" || echo "$f"; done | wc -l), in the journal: $(journalctl --no-pager -o cat | grep -c -F -f /secrets/smb), in /run: $(grep -r -l -F -f /secrets/smb /run 2>/dev/null | tr "\n" " ")(the test servers' own /run/mf681-rclone.env expected)"
echo "== red"
row no-pkexec-uid 3 "" mount nfs fileserver:/srv/nfs/shared "$N/real"
err=$(runuser -u person -- env PKEXEC_UID=1000 "$H" mount nfs fileserver:/srv/nfs/shared "$N/real" 2>&1); rc=$?
printf '%-28s want %-3s got %-3s %s  %s\n' person-runs-it-directly 3 "$rc" "$([ "$rc" = 3 ] && echo PASS || echo FAIL)" "$err"
row root-as-caller 3 0 mount nfs fileserver:/srv/nfs/shared "$N/real"
row symlink-target 11 1000 mount nfs fileserver:/srv/nfs/shared "$N/link-to-etc"
row symlink-above-target 11 1000 mount nfs fileserver:/srv/nfs/shared "$N/link-dir/x"
row dotdot-target 11 1000 mount nfs fileserver:/srv/nfs/shared "$N/real/../real"
row target-not-owned 12 1000 mount nfs fileserver:/srv/nfs/shared "$N/rootowned"
row second-callers-folder 12 1000 mount nfs fileserver:/srv/nfs/shared /home/visitor/Network/v
row not-empty 13 1000 mount nfs fileserver:/srv/nfs/shared "$N/full"
row already-mounted 14 1000 mount nfs fileserver:/srv/nfs/shared "$N/nfs-green"
row option-in-nfs-path 10 1000 mount nfs "fileserver:/srv/nfs/shared,suid" "$N/real"
row option-in-cifs-share 10 1000 mount cifs "//fileserver/docs,uid=0" "$N/real"
row option-in-cifs-host 10 1000 mount cifs "//fileserver,port=139/docs" "$N/real"
IN="person,uid=0\n\nx\n" row option-in-user-name 10 1000 mount cifs //fileserver/docs "$N/real"
IN="person\nWG,uid=0\nx\n" row option-in-domain 10 1000 mount cifs //fileserver/docs "$N/real"
row unknown-kind 2 1000 mount ext4 /dev/vda "$N/real"
echo "   after the red rows, mounts at the targets: $(for t in real link-to-etc rootowned full; do mounted "$N/$t"; done; mounted /etc; mounted /home/visitor/Network/v) (none expected)"
row unmount-not-ours 30 1000 unmount /home/person
IN="person\n\n$(head -n1 /secrets/smb)\n" row visitor-mounts 0 1001 mount cifs //fileserver/public /home/visitor/Network/v
row unmount-second-callers 30 1000 unmount /home/visitor/Network/v
echo "   visitor's mount still there: $(mounted /home/visitor/Network/v)"
row visitor-unmounts 0 1001 unmount /home/visitor/Network/v
echo "== unmount"
runuser -u person -- sh -c "cd $N/nfs-green && sleep 8" &
sleep 1
row unmount-busy 31 1000 unmount "$N/nfs-green"
wait
row unmount-nfs 0 1000 unmount "$N/nfs-green"
row unmount-cifs 0 1000 unmount "$N/smb-green"
echo "   left in the table: $(mounted "$N/nfs-green")$(mounted "$N/smb-green") (none expected); records left: $(ls /run/kio-mount-folder | grep -vc stage)"
rm -f /srv/samba/docs/admin-row.txt
