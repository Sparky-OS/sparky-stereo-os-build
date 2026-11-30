#!/usr/bin/env python3
"""Stands in for qemu-system-x86_64 in the guest proof of pass-card.sh and return-card.sh (there is no card and no
second guest to boot): takes QEMU's arguments, opens the passed device's VFIO group as QEMU would and asks the kernel
whether the group is viable (VFIO_GROUP_GET_STATUS), logs that to $MT1019_STUB_LOG, then with -daemonize stays in the
background holding the group, writes -pidfile and serves -monitor until it is asked for system_powerdown."""
import fcntl
import os
import socket
import struct
import sys

VFIO_GROUP_GET_STATUS = (ord(";") << 8) | (100 + 3)  # _IO(VFIO_TYPE, VFIO_BASE + 3), include/uapi/linux/vfio.h


def opt(args, name):
    for i, a in enumerate(args[:-1]):
        if a == name:
            return args[i + 1]
    return None


def main():
    args = sys.argv[1:]
    log = open(os.environ.get("MT1019_STUB_LOG", "/dev/stderr"), "a")
    dev = [args[i + 1] for i, a in enumerate(args[:-1]) if a == "-device" and args[i + 1].startswith("vfio-pci,")]
    host = dev[0].split("host=")[1].split(",")[0] if dev else ""
    grp = os.path.basename(os.readlink("/sys/bus/pci/devices/%s/iommu_group" % host))
    fd = os.open("/dev/vfio/%s" % grp, os.O_RDWR)
    buf = bytearray(struct.pack("II", 8, 0))
    fcntl.ioctl(fd, VFIO_GROUP_GET_STATUS, buf)
    viable = struct.unpack("II", buf)[1] & 1
    print("stub: device %s, VFIO group %s, viable %s; kvm %s; args %d" % (
        host, grp, "yes" if viable else "no", "yes" if os.path.exists("/dev/kvm") else "no", len(args)), file=log)
    log.flush()
    if not viable:
        return 1
    mon = (opt(args, "-monitor") or "").split("unix:")[-1].split(",")[0]
    if "-daemonize" in args:
        if os.fork():
            return 0
        os.setsid()
    pidfile = opt(args, "-pidfile")
    if pidfile:
        with open(pidfile, "w") as f:
            f.write("%d\n" % os.getpid())
    srv = socket.socket(socket.AF_UNIX)
    if os.path.exists(mon):
        os.unlink(mon)
    srv.bind(mon)
    srv.listen(1)
    while True:
        c, _ = srv.accept()
        if b"system_powerdown" in c.recv(256):
            print("stub: system_powerdown received, closing the VFIO group", file=log)
            log.flush()
            os.close(fd)
            return 0


if __name__ == "__main__":
    sys.exit(main())
