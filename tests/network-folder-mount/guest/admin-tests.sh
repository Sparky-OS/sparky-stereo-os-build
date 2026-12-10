. /kit/guest/lib.sh
mkdir -p /home/person/Network/t-cifs /home/person/Network/t-nfs /home/person/Network/t-dav /home/person/Network/t-sshfs /home/person/Network/t-rclone
chown -R person:person /home/person/Network
echo "== mount.cifs as the person (setuid), no fstab entry"
P env PASSWD=x timeout 20 mount.cifs //fileserver/docs /home/person/Network/t-cifs -o username=person 2>&1; echo "rc=$?"
echo "== mount.nfs as the person (setuid), no fstab entry"
P timeout 20 mount.nfs 10.68.1.2:/ /home/person/Network/t-nfs 2>&1; echo "rc=$?"
echo "== mount -t nfs4 as the person"
P timeout 20 mount -t nfs4 10.68.1.2:/ /home/person/Network/t-nfs 2>&1; echo "rc=$?"
echo "== mount.davfs as the person"
P timeout 20 mount.davfs http://10.68.1.2:8080/ /home/person/Network/t-dav 2>&1 </dev/null; echo "rc=$?"
echo "== sshfs as the person (password on stdin)"
head -n1 /secrets/person | P timeout 30 sshfs -o password_stdin,StrictHostKeyChecking=accept-new,ServerAliveInterval=5,ServerAliveCountMax=3,reconnect person@fileserver: /home/person/Network/t-sshfs 2>&1; echo "rc=$?"
P findmnt -n -o TARGET,FSTYPE /home/person/Network/t-sshfs; P ls /home/person/Network/t-sshfs | head -3
echo "== rclone smb mount as the person (password in its environment, obscured)"
o=$(P rclone obscure "$(head -n1 /secrets/smb)" 2>/dev/null)
P env RCLONE_SMB_HOST=fileserver RCLONE_SMB_USER=person RCLONE_SMB_PASS="$o" timeout 30 rclone mount :smb:docs /home/person/Network/t-rclone --daemon --daemon-wait 20s 2>&1; echo "rc=$?"
unset o
P findmnt -n -o TARGET,FSTYPE /home/person/Network/t-rclone; P ls /home/person/Network/t-rclone | head -3
echo "== the mounter processes' command lines (secrets must not be there)"
ps -eo user,args | grep -E 'sshfs|rclone' | grep -v grep | sed 's/[A-Za-z0-9_-]\{40,\}/<long>/g'
for p in $(pgrep -x rclone); do tr '\0' '\n' </proc/$p/environ | grep -c RCLONE_SMB_PASS | sed "s/^/rclone pid $p environ has RCLONE_SMB_PASS lines: /"; done
