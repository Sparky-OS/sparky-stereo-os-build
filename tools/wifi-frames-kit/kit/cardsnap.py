#!/usr/bin/env python3
"""Snapshots of the card's own counters and power table while a test runs, and what changed between two of them.

  cardsnap.py take IF DIR LABEL      writes DIR/LABEL-ethtool.txt (every "ethtool -S IF" counter, read through the
                                     same SIOCETHTOOL requests ethtool makes: ETHTOOL_GSSET_INFO, ETHTOOL_GSTRINGS,
                                     ETHTOOL_GSTATS; v7.3.4 include/uapi/linux/ethtool.h:1114-1119, 1139-1144,
                                     1900-1929, sockios.h:102) and, for an mt76 radio, one file per
                                     debugfs entry below, read only: LABEL-txpower_sku.txt and so on
  cardsnap.py diff DIR BEFORE AFTER  one line: every counter that changed (name +delta), then one line per debugfs
                                     entry: "same" or "differs" (both files are kept for the reading)

Debugfs entries read (drivers/net/wireless/mediatek/mt76/mt7921/debugfs.c in v7.3.4, mt7921_init_debugfs()):
  txpower_sku       the per-rate power limits the firmware holds for the current channel (a firmware query,
                    mt7921_get_txpwr_info, under the driver's own lock)
  tx_stats          aggregation and per-rate transmit counters kept by the driver
  runtime-pm, deep-sleep, idle-timeout, runtime_pm_stats   the low-power settings and the time spent awake and dozing
Never read or written: chip_reset, fw_debug, regidx/regval (writing them acts on the chip), acq and xmit-queues
(register reads), eeprom and otp (they hold the card's address). Nothing here writes anywhere but DIR.
Prints no address: the counters and these entries hold none.
"""
import array
import ctypes
import fcntl
import os
import socket
import struct
import sys

SIOCETHTOOL = 0x8946
ETHTOOL_GSTRINGS, ETHTOOL_GSTATS, ETHTOOL_GSSET_INFO = 0x1B, 0x1D, 0x37
ETH_SS_STATS, ETH_GSTRING_LEN = 1, 32
DEBUGFS = ("txpower_sku", "tx_stats", "runtime-pm", "deep-sleep", "idle-timeout", "runtime_pm_stats")


def _ioctl(ifname, buf):
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        ifr = struct.pack("16sP", ifname.encode()[:15], ctypes.addressof(buf)).ljust(40, b"\0")
        fcntl.ioctl(s.fileno(), SIOCETHTOOL, ifr)
    finally:
        s.close()


def ethtool_stats(ifname):
    """[(name, value)] in the driver's order, as `ethtool -S IF` lists them"""
    info = ctypes.create_string_buffer(struct.pack("IIQI", ETHTOOL_GSSET_INFO, 0, 1 << ETH_SS_STATS, 0))
    _ioctl(ifname, info)
    _cmd, _res, mask, n = struct.unpack("IIQI", info.raw[:20])
    if not mask & (1 << ETH_SS_STATS) or n == 0:
        return []
    strings = ctypes.create_string_buffer(struct.pack("III", ETHTOOL_GSTRINGS, ETH_SS_STATS, n) +
                                          b"\0" * (n * ETH_GSTRING_LEN))
    _ioctl(ifname, strings)
    names = [strings.raw[12 + i * ETH_GSTRING_LEN:12 + (i + 1) * ETH_GSTRING_LEN].split(b"\0", 1)[0].decode()
             for i in range(n)]
    stats = ctypes.create_string_buffer(struct.pack("II", ETHTOOL_GSTATS, n) + b"\0" * (8 * n))
    _ioctl(ifname, stats)
    values = array.array("Q", stats.raw[8:8 + 8 * n])
    return list(zip(names, values))


def mt76_dir(ifname):
    try:
        phy = open("/sys/class/net/%s/phy80211/name" % ifname).read().strip()
    except OSError:
        return None, None
    d = os.path.join("/sys/kernel/debug/ieee80211", phy, "mt76")
    return phy, (d if os.path.isdir(d) else None)


def take(ifname, out, label):
    os.makedirs(out, exist_ok=True)
    try:
        st = ethtool_stats(ifname)
        with open(os.path.join(out, label + "-ethtool.txt"), "w") as fh:
            for k, v in st:
                fh.write("%s: %d\n" % (k, v))
        print("%s: %d ethtool counters of %s" % (label, len(st), ifname))
    except OSError as e:
        print("%s: ethtool counters of %s could not be read: %s" % (label, ifname, e.strerror))
    phy, d = mt76_dir(ifname)
    if not d:
        drv = os.path.basename(os.path.realpath("/sys/class/net/%s/device/driver" % ifname)) if os.path.exists(
            "/sys/class/net/%s/device/driver" % ifname) else "no device driver"
        print("%s: no mt76 debugfs for %s (%s, radio %s): power table not read" % (label, ifname, drv, phy or "?"))
        return 0
    for name in DEBUGFS:
        p = os.path.join(d, name)
        if not os.path.exists(p):
            continue
        try:
            with open(p, "rb") as fh:
                data = fh.read(1 << 20)
            with open(os.path.join(out, "%s-%s.txt" % (label, name)), "wb") as fh:
                fh.write(data)
        except OSError as e:
            with open(os.path.join(out, "%s-%s.txt" % (label, name)), "w") as fh:
                fh.write("not read: %s\n" % e.strerror)
    print("%s: mt76 debugfs of %s read (%s)" % (label, phy, ", ".join(n for n in DEBUGFS if os.path.exists(
        os.path.join(d, n)))))
    return 0


def read_counters(path):
    out = {}
    try:
        for line in open(path):
            k, _, v = line.rstrip("\n").rpartition(": ")
            if k:
                out[k] = int(v)
    except (OSError, ValueError):
        pass
    return out


def diff(out, before, after):
    a = read_counters(os.path.join(out, before + "-ethtool.txt"))
    b = read_counters(os.path.join(out, after + "-ethtool.txt"))
    if not a or not b:
        print("counters: not compared (a snapshot is missing)")
    else:
        ch = ["%s %+d" % (k, b[k] - a[k]) for k in b if k in a and b[k] != a[k]]
        print("counters changed (%s to %s): %s" % (before, after, ", ".join(ch) if ch else "none"))
    for name in DEBUGFS:
        pa, pb = (os.path.join(out, "%s-%s.txt" % (x, name)) for x in (before, after))
        if os.path.exists(pa) and os.path.exists(pb):
            same = open(pa, "rb").read() == open(pb, "rb").read()
            print("%s: %s" % (name, "same before and after" if same else "differs (both kept: %s, %s)" % (
                os.path.basename(pa), os.path.basename(pb))))
    return 0


def main(argv):
    if len(argv) == 5 and argv[1] == "take":
        return take(argv[2], argv[3], argv[4])
    if len(argv) == 5 and argv[1] == "diff":
        return diff(argv[2], argv[3], argv[4])
    sys.exit(__doc__)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
