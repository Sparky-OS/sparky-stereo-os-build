#!/bin/bash
# Row 681: in the guest, at each boot, as root.
# 1. The person's login password from the run's secrets (never in the image, never on a command line).
# 2. The network namespace "srv" (10.68.1.2, "fileserver") joined to the guest by a veth pair (10.68.1.1), so a server
#    can be stopped (a refused connection) or made silent (its packets dropped inside srv) like a computer on a network.
# 3. The servers, each its own unit in srv: srv-smbd (Samba: docs asks a password, public is open), srv-sshd (SFTP),
#    srv-nfs (NFSv4 only), srv-dav (rclone's WebDAV on 8080), srv-ftp (rclone's FTP on 2121).
# 4. The command channel: each /results/cmd/NAME.sh runs once as root, NAME.out and NAME.rc beside it.
set -u
say() { echo "MF681 $*"; }
say "setup $(date -u +%FT%TZ) kernel $(uname -r)"
if [ -r /secrets/person ]; then
	pw=$(head -n1 /secrets/person)
	printf 'person:%s\n' "$pw" | chpasswd && say "person password set"
	unset pw
fi
ip netns add srv
ip link add veth-c type veth peer name veth-s
ip link set veth-s netns srv
ip addr add 10.68.1.1/24 dev veth-c; ip link set veth-c up
ip netns exec srv ip addr add 10.68.1.2/24 dev veth-s
ip netns exec srv ip link set veth-s up
ip netns exec srv ip link set lo up
grep -q " fileserver$" /etc/hosts || echo "10.68.1.2 fileserver" >>/etc/hosts
hostnamectl hostname guest 2>/dev/null || hostname guest
say "namespace srv up: $(ip netns exec srv ip -br addr show veth-s)"

mkdir -p /var/log/samba /run/sshd
printf 'Hello from the share.\n' >/srv/samba/docs/readme.txt
mkdir -p /srv/samba/docs/Projects/2026
head -c 8388608 /dev/zero >/srv/samba/docs/Projects/eight-mebibytes.bin
printf 'Open to everyone.\n' >/srv/samba/public/welcome.txt
chown -R person:person /srv/samba/docs
chmod -R a+rX /srv/samba/public
if [ -r /secrets/smb ]; then
	pw=$(head -n1 /secrets/smb)
	printf '%s\n%s\n' "$pw" "$pw" | smbpasswd -s -a person >/dev/null && say "samba user set"
	unset pw
fi
NS=(-p NetworkNamespacePath=/run/netns/srv)
systemd-run --unit=srv-smbd "${NS[@]}" /usr/sbin/smbd --foreground --no-process-group
ssh-keygen -A >/dev/null 2>&1
systemd-run --unit=srv-sshd "${NS[@]}" /usr/sbin/sshd -D -o PasswordAuthentication=yes -o KbdInteractiveAuthentication=no

mkdir -p /srv/nfs/shared && printf 'Hello from NFS.\n' >/srv/nfs/shared/readme.txt && chown -R person:person /srv/nfs/shared
printf '/srv/nfs/shared 10.68.1.0/24(rw,sync,no_subtree_check,fsid=0)\n' >/etc/exports
modprobe nfsd
systemd-run --unit=srv-nfs "${NS[@]}" -p PrivateMounts=yes -p Type=oneshot -p RemainAfterExit=yes bash -c '
mount -t nfsd nfsd /proc/fs/nfsd
exportfs -ra
rpc.mountd -N 2 -N 3 --no-udp
rpc.nfsd -N 3 -G 10 -L 10 8'

mkdir -p /srv/dav /srv/ftp
printf 'Hello from WebDAV.\n' >/srv/dav/readme.txt; printf 'Hello from FTP.\n' >/srv/ftp/readme.txt
chown -R person:person /srv/dav /srv/ftp
if [ -r /secrets/smb ]; then
	install -m 600 /dev/null /run/mf681-rclone.env
	printf 'RCLONE_USER=person\nRCLONE_PASS=%s\n' "$(head -n1 /secrets/smb)" >/run/mf681-rclone.env
	systemd-run --unit=srv-dav "${NS[@]}" -p EnvironmentFile=/run/mf681-rclone.env -p User=person \
		rclone serve webdav --addr 10.68.1.2:8080 /srv/dav
	systemd-run --unit=srv-ftp "${NS[@]}" -p EnvironmentFile=/run/mf681-rclone.env -p User=person \
		rclone serve ftp --addr 10.68.1.2:2121 --passive-port 30000-30010 /srv/ftp
fi
sleep 2
for u in srv-smbd srv-sshd srv-nfs srv-dav srv-ftp; do say "$u $(systemctl is-active "$u")"; done

mkdir -p /results/cmd
while :; do
	for f in /results/cmd/*.sh; do
		[ -e "$f" ] || continue
		[ -e "${f%.sh}.rc" ] && continue
		bash "$f" >"${f%.sh}.out" 2>&1
		echo $? >"${f%.sh}.rc"
	done
	sleep 1
done
