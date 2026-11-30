#!/usr/bin/env python3
"""Print the headers of an MT7921/MT7922 firmware pair the way mt76 reads them (no disassembly).

RAM code: the trailer at the end and the region table right before it (struct mt76_connac2_fw_trailer and
struct mt76_connac2_fw_region, mt76_connac_mcu.h:178-200 in v7.3.4; read by mt76_connac2_load_ram()).
Patch: struct mt76_connac2_patch_hdr and its sections (mt76_connac_mcu.h:145-176; mt76_connac2_load_patch()).
Usage: fw-headers.py RAM_CODE.bin PATCH.bin
"""
import struct
import sys


def ram(path):
    d = open(path, "rb").read()
    t = d[-36:]
    chip, eco, n, fmt_ver, fmt_flag = t[0], t[1], t[2], t[3], t[4]
    fw_ver = t[7:17].decode("ascii", "replace").strip("\0 ")
    date = t[17:32].decode("ascii", "replace").strip("\0 ")
    crc = struct.unpack("<I", t[32:36])[0]
    print("RAM %s: %d bytes; chip_id 0x%02x eco 0x%02x regions %d format_ver %d format_flag 0x%02x fw_ver '%s' build '%s' crc 0x%08x" % (
        path.split("/")[-1], len(d), chip, eco, n, fmt_ver, fmt_flag, fw_ver, date, crc))
    base = len(d) - 36 - n * 40
    off = 0
    for i in range(n):
        r = d[base + i * 40: base + (i + 1) * 40]
        dcrc, dlen, dblk = struct.unpack("<III", r[0:12])
        addr, ln = struct.unpack("<II", r[16:24])
        feat, typ = r[24], r[25]
        print("  region %d: addr 0x%08x len %7d feature_set 0x%02x type %d decomp_len %d decomp_blk %d" % (
            i, addr, ln, feat, typ, dlen, dblk))
        off += ln
    print("  sum of region lengths %d, file bytes before the table %d" % (off, base))


def patch(path):
    d = open(path, "rb").read()
    date = d[0:16].decode("ascii", "replace").strip("\0 ")
    plat = d[16:20].decode("ascii", "replace").strip("\0 ")
    hwsw, pver = struct.unpack(">II", d[20:28])
    dp, subsys, feature, nreg, crc = struct.unpack(">IIIII", d[32:52])
    print("PATCH %s: %d bytes; build '%s' platform '%s' hw_sw_ver 0x%08x patch_ver 0x%08x desc: patch_ver 0x%08x subsys 0x%08x feature 0x%08x regions %d" % (
        path.split("/")[-1], len(d), date, plat, hwsw, pver, dp, subsys, feature, nreg))
    hdr = 96
    for i in range(nreg):
        s = d[hdr + i * 64: hdr + (i + 1) * 64]
        typ, offs, size = struct.unpack(">III", s[0:12])
        addr, ln, key, align = struct.unpack(">IIII", s[12:28])
        print("  section %d: type 0x%08x offs %d size %d addr 0x%08x len %d sec_key_idx %d align_len %d" % (
            i, typ, offs, size, addr, ln, key, align))


if __name__ == "__main__":
    ram(sys.argv[1])
    patch(sys.argv[2])
