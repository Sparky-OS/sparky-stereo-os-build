#!/bin/bash
# Row 681: in the guest, at each boot, as root.
# 1. The person's login password from the run's secrets (never in the image, never on a command line).
# 2. The network namespace "srv" (10.68.1.2, "fileserver") joined to the guest by a veth pair (10.68.1.1), so a server
#    can be stopped (a refused connection) or made silent (its packets dropped inside srv) like a computer on a network.
# 3. The servers, each its own unit in srv: srv-smbd (Samba: docs asks a password, public is open), srv-sshd (SFTP),
#    srv-nfs (NFSv3 and 4, with rpcbind for KIO's nfs worker), srv-dav (rclone's WebDAV on 8080), srv-davs (the same over
#    TLS on 8443, its certificate from a test authority the guest trusts), srv-ftp (vsftpd on 21), and srv-sleepy: a
#    sleeping NAS at 10.68.1.3 ("sleepy") in front of all of them (guest/sleepy.py).
# 4. The command channel: each /results/cmd/NAME.sh runs once as root, NAME.out and NAME.rc beside it.
set -u
say() { echo "MF681 $*"; }
say "setup $(date -u +%FT%TZ) kernel $(uname -r)"
if [ -r /secrets/person ]; then
	pw=$(head -n1 /secrets/person)
	printf 'person:%s\n' "$pw" | chpasswd && say "person password set"
	# the person is the computer's administrator, as the first account of an installed system is (group sudo, which
	# Debian's polkit rules name as the administrators): auth_admin asks for the person's own password
	usermod -aG sudo person
	unset pw
fi
ip netns add srv
ip link add veth-c type veth peer name veth-s
ip link set veth-s netns srv
ip addr add 10.68.1.1/24 dev veth-c; ip link set veth-c up
ip netns exec srv ip addr add 10.68.1.2/24 dev veth-s
ip netns exec srv ip link set veth-s up
ip netns exec srv ip link set lo up
ip netns exec srv ip addr add 10.68.1.3/24 dev veth-s
grep -q " fileserver$" /etc/hosts || echo "10.68.1.2 fileserver" >>/etc/hosts
grep -q " sleepy$" /etc/hosts || echo "10.68.1.3 sleepy" >>/etc/hosts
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
# each server listens on 10.68.1.2 only, so the sleeping NAS can listen on 10.68.1.3
[ -r /kit/guest/smb.conf ] && install -m 644 /kit/guest/smb.conf /etc/samba/smb.conf
systemd-run --unit=srv-smbd "${NS[@]}" /usr/sbin/smbd --foreground --no-process-group
ssh-keygen -A >/dev/null 2>&1
systemd-run --unit=srv-sshd "${NS[@]}" /usr/sbin/sshd -D -o ListenAddress=10.68.1.2 -o PasswordAuthentication=yes -o KbdInteractiveAuthentication=no

mkdir -p /srv/nfs/shared && printf 'Hello from NFS.\n' >/srv/nfs/shared/readme.txt
printf '/srv/nfs/shared 10.68.1.0/24(rw,sync,no_subtree_check,insecure)\n' >/etc/exports
modprobe nfsd
systemd-run --unit=srv-rpcbind "${NS[@]}" /usr/sbin/rpcbind -f -w
sleep 1
systemd-run --unit=srv-nfs "${NS[@]}" -p PrivateMounts=yes -p Type=oneshot -p RemainAfterExit=yes bash -c '
mount -t nfsd nfsd /proc/fs/nfsd
exportfs -ra
rpc.mountd -N 2
rpc.nfsd -H 10.68.1.2 -G 10 -L 10 8'

mkdir -p /srv/dav /srv/ftp
printf 'Hello from WebDAV.\n' >/srv/dav/readme.txt; printf 'Hello from FTP.\n' >/srv/ftp/readme.txt
# every server's folder has the files the away rows read (guest/away.sh)
for d in /srv/nfs/shared /srv/dav /srv/ftp; do
	mkdir -p $d/Projects/2026 && cp /srv/samba/docs/Projects/eight-mebibytes.bin $d/Projects/
done
chown -R person:person /srv/nfs/shared /srv/dav /srv/ftp
if [ -r /secrets/smb ]; then
	install -m 600 /dev/null /run/mf681-rclone.env
	printf 'RCLONE_USER=person\nRCLONE_PASS=%s\n' "$(head -n1 /secrets/smb)" >/run/mf681-rclone.env
	systemd-run --unit=srv-dav "${NS[@]}" -p EnvironmentFile=/run/mf681-rclone.env -p User=person \
		rclone serve webdav --addr 10.68.1.2:8080 /srv/dav
	# a test certificate authority the guest trusts, and the WebDAV server's certificate from it (names fileserver, sleepy)
	d=/run/mf681-tls; mkdir -p $d; chmod 755 $d
	openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 30 -subj /CN=mf681-test-ca \
		-keyout $d/ca.key -out $d/ca.crt 2>/dev/null
	openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj /CN=fileserver -keyout $d/srv.key -out $d/srv.csr 2>/dev/null
	printf 'subjectAltName=DNS:fileserver,DNS:sleepy\n' >$d/ext
	openssl x509 -req -in $d/srv.csr -CA $d/ca.crt -CAkey $d/ca.key -CAcreateserial -days 30 -extfile $d/ext -out $d/srv.crt 2>/dev/null
	chown person $d/srv.key; chmod 600 $d/ca.key $d/srv.key
	cp $d/ca.crt /usr/local/share/ca-certificates/mf681-test-ca.crt && update-ca-certificates >/dev/null 2>&1
	systemd-run --unit=srv-davs "${NS[@]}" -p EnvironmentFile=/run/mf681-rclone.env -p User=person \
		rclone serve webdav --addr 10.68.1.2:8443 --cert $d/srv.crt --key $d/srv.key /srv/dav
fi
mkdir -p /var/run/vsftpd/empty
cat >/run/mf681-vsftpd.conf <<'CONF'
listen=YES
listen_address=10.68.1.2
anonymous_enable=NO
local_enable=YES
write_enable=YES
local_umask=022
local_root=/srv/ftp
pasv_enable=YES
pasv_min_port=30000
pasv_max_port=30010
pasv_promiscuous=YES
pam_service_name=vsftpd
secure_chroot_dir=/var/run/vsftpd/empty
seccomp_sandbox=NO
CONF
systemd-run --unit=srv-ftp "${NS[@]}" /usr/sbin/vsftpd /run/mf681-vsftpd.conf
# the person's key for SFTP, kept in the person's agent in the rows (not the default name, so only the agent offers it)
install -d -o person -g person -m 700 /home/person/.ssh
[ -e /home/person/.ssh/mf681_agent_key ] || runuser -u person -- ssh-keygen -q -t ed25519 -N '' -C mf681-agent -f /home/person/.ssh/mf681_agent_key
install -o person -g person -m 600 /home/person/.ssh/mf681_agent_key.pub /home/person/.ssh/authorized_keys
systemd-run --unit=srv-sleepy "${NS[@]}" python3 -I /kit/guest/sleepy.py 10.68.1.3 10.68.1.2 445 22 8080 8443 21 2049
sleep 2
for u in srv-smbd srv-sshd srv-rpcbind srv-nfs srv-dav srv-davs srv-ftp srv-sleepy; do say "$u $(systemctl is-active "$u")"; done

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
