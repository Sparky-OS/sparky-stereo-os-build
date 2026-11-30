#!/usr/bin/env python3
"""Name the fields of a MediaTek Wi-Fi efuse map read through set c18's debugfs file (row 1019, continuation 11).

  efuse-read.py DUMP [--compare REFERENCE]

DUMP is the text of /sys/kernel/debug/ieee80211/phyN/mt76/mt1019_efuse (one line per 16-byte block: offset, the
firmware's valid word, the bytes, "--" for a byte blanked in the kernel). REFERENCE is another map in the same text
form (efuse-reference-from-page.py makes one from a page's hex table) or a raw 2560-byte .bin.

mt7921 itself names only five places in its map (mt7921/mt7921.h:160-168). Every other name below comes from a
sibling's map, another chip's layout: mt7615/eeprom.h with its MT7663 part (the connac1 mobile chip before mt7921)
and mt7915/eeprom.h (connac2 access points). So a value printed under such a name is a lead to check against a second
map or the maker, never a reading of what the MT7922 means there. The bytes of any field that is an address in one of
those maps are never printed, blanked or not.
"""
import argparse
import re
import sys

SIZE = 0xa00

# (offset, length, name, source, decoder)
FIELDS = [
    (0x000, 2, "chip id", "mt7921.h:160 MT_EE_CHIP_ID", "u16"),
    (0x002, 2, "version", "mt7921.h:161 MT_EE_VERSION", "u16"),
    (0x004, 6, "address", "mt7921.h:162 MT_EE_MAC_ADDR", "address"),
    (0x00a, 6, "second address", "mt7915/eeprom.h MT_EE_MAC_ADDR2", "address"),
    (0x034, 1, "NIC_CONF_0: TX and RX path masks", "mt7615/eeprom.h:59-60 (mt7663 reads it too)", "nic_conf0"),
    (0x037, 1, "NIC_CONF_1 high byte: TSSI 2.4 and 5 GHz (external amplifier when clear)",
     "mt7615/eeprom.h:64-65, 106-114", "nic_conf1"),
    (0x03e, 1, "WIFI_CONF: band selection", "mt7615/eeprom.h:67", "band_sel_54"),
    (0x050, 1, "DDIE FT version", "mt7915/eeprom.h MT_EE_DDIE_FT_VERSION", "hex"),
    (0x052, 1, "CALDATA_FLASH: TX DPD and RX calibration in flash", "mt7615/eeprom.h:56-57", "caldata"),
    (0x062, 1, "DO_PRE_CAL", "mt7915/eeprom.h MT_EE_DO_PRE_CAL", "hex"),
    (0x07c, 1, "WIFI_CONF (named by mt7921, never read by it)", "mt7921.h:163 MT_EE_WIFI_CONF", "hex"),
    (0x089, 1, "5 GHz rate power delta", "mt7615/eeprom.h MT7663_EE_5G_RATE_POWER", "delta"),
    (0x0be, 1, "2.4 GHz rate power delta", "mt7615/eeprom.h MT_EE_2G_RATE_POWER", "delta"),
    (0x0d5, 1, "5 GHz rate power delta", "mt7615/eeprom.h MT_EE_5G_RATE_POWER", "delta"),
    (0x0e3, 1, "TX0 2.4 GHz target power", "mt7615/eeprom.h MT7663_EE_TX0_2G_TARGET_POWER", "power"),
    (0x0f3, 1, "TX1 2.4 GHz target power (0x0e3 + 0x10)", "mt7615/eeprom.c:183", "power"),
    (0x0f2, 1, "external amplifier 2.4 GHz target power", "mt7615/eeprom.h MT_EE_EXT_PA_2G_TARGET_POWER", "power"),
    (0x139, 6, "second address in the public MT7961 default map", "Ezurio Sona MT320 table", "address"),
    (0x190, 1, "WIFI_CONF0: TX path, RX path, band selection", "mt7915/eeprom.h:57-59", "wifi_conf0"),
    (0x193, 1, "WIFI_CONF3: TX path per band", "mt7915/eeprom.h:62-63", "wifi_conf3"),
    (0x197, 1, "WIFI_CONF7: TSSI per band and path", "mt7915/eeprom.h:64-66, 155-168", "wifi_conf7"),
    (0x19a, 1, "DO_PRE_CAL (v2)", "mt7915/eeprom.h MT_EE_DO_PRE_CAL_V2", "hex"),
    (0x1b0, 1, "HW_CONF1: TX path mask", "mt7615/eeprom.h:62 MT7663_EE_HW_CONF1", "hw_conf1"),
    (0x245, 3, "TX0 5 GHz target power, groups 0-2", "mt7615/eeprom.h MT7663_EE_TX0_5G_G0_TARGET_POWER", "power"),
    (0x252, 4, "2.4 GHz rate deltas (first four)", "mt7915/eeprom.h:68-70 MT_EE_RATE_DELTA_2G", "delta"),
    (0x29d, 4, "5 GHz rate deltas (first four)", "mt7915/eeprom.h MT_EE_RATE_DELTA_5G", "delta"),
    (0x2b5, 3, "TX1 5 GHz target power, groups 0-2", "mt7615/eeprom.h MT7663_EE_TX1_5G_G0_TARGET_POWER", "power"),
    (0x2fc, 3, "TX0 2.4 GHz power (and the next two)", "mt7915/eeprom.h MT_EE_TX0_POWER_2G", "power"),
    (0x34b, 3, "TX0 5 GHz power (and the next two)", "mt7915/eeprom.h MT_EE_TX0_POWER_5G", "power"),
    (0x55b, 1, "HW_TYPE: bit 0 encapsulation (picks the CLC table)", "mt7921.h:164-168, mcu.c:430", "hw_type"),
    (0x9a0, 1, "ADIE FT version", "mt7915/eeprom.h MT_EE_ADIE_FT_VERSION", "hex"),
]
ADDRESS_FIELDS = [(o, n) for o, n, _, _, d in FIELDS if d == "address"]


def load(path):
    """the map as a list of 2560 values (None: blanked or missing) and the valid words per block"""
    data = open(path, "rb").read()
    if len(data) == SIZE and not data.lstrip().startswith(b"#"):
        return list(data), {}
    m, valid = [None] * SIZE, {}
    for line in data.decode("utf-8", "replace").splitlines():
        r = re.fullmatch(r"\s*([0-9a-fA-F]{3})\s+(\S+):((?:\s+(?:[0-9a-fA-F]{2}|--)){16})\s*", line)
        if not r:
            continue
        off = int(r.group(1), 16)
        if off % 16 or off >= SIZE:
            continue
        valid[off] = r.group(2)
        for i, b in enumerate(r.group(3).split()):
            m[off + i] = None if b == "--" else int(b, 16)
    return m, valid


def is_address_byte(off):
    return any(o <= off < o + n for o, n in ADDRESS_FIELDS)


def delta(v):
    if not v & 0x80:
        return "off"
    return "%+.1f dB" % ((1 if v & 0x40 else -1) * (v & 0x3f) / 2)


def decode(kind, vals):
    if kind == "address":
        return "an address field: not printed"
    if any(v is None for v in vals):
        return "blanked or not read"
    v = vals[0]
    if kind == "u16":
        return "0x%04x" % (vals[0] | vals[1] << 8)
    if kind == "hex":
        return " ".join("0x%02x" % x for x in vals)
    if kind == "nic_conf0":
        return "0x%02x: TX mask %d, RX mask %d" % (v, v >> 4, v & 0xf)
    if kind == "nic_conf1":
        return "0x%02x: TSSI 2.4 GHz %s, TSSI 5 GHz %s" % (v, "on" if v & 0x20 else "off (external amplifier)",
                                                          "on" if v & 0x40 else "off (external amplifier)")
    if kind == "band_sel_54":
        return "0x%02x: band selection %d" % (v, (v >> 4) & 3)
    if kind == "caldata":
        return "0x%02x: TX DPD in flash %d, RX calibration in flash %d" % (v, v & 1, (v >> 1) & 1)
    if kind == "delta":
        return ", ".join("0x%02x (%s)" % (x, delta(x)) for x in vals)
    if kind == "power":
        return ", ".join("0x%02x (%.1f dBm)" % (x, x / 2) for x in vals)
    if kind == "wifi_conf0":
        return "0x%02x: TX path %d, RX path %d, band selection %d" % (v, v & 7, (v >> 3) & 7, v >> 6)
    if kind == "wifi_conf3":
        return "0x%02x: TX path band 0 %d, band 1 %d" % (v, v & 3, (v >> 4) & 3)
    if kind == "wifi_conf7":
        return "0x%02x: TSSI path 0 2.4 GHz %d, path 0 5 GHz %d, path 1 5 GHz %d" % (v, v & 1, (v >> 2) & 1,
                                                                                    (v >> 4) & 1)
    if kind == "hw_conf1":
        return "0x%02x: TX path mask %d" % (v, v & 7)
    if kind == "hw_type":
        return "0x%02x: encapsulation bit %d" % (v, v & 1)
    return "?"


def summary(m, valid, label):
    blocks = [m[i:i + 16] for i in range(0, SIZE, 16)]
    read = sum(1 for b in blocks if any(x is not None for x in b))
    nonzero = sum(1 for b in blocks if any(x not in (None, 0) for x in b))
    ff = sum(1 for b in blocks if b and all(x == 0xff for x in b))
    words = sorted(set(valid.values())) if valid else []
    return "%s: %d of 160 blocks read, %d with a non-zero byte, %d all 0xff%s" % (
        label, read, nonzero, ff, "; valid words seen: %s" % ", ".join(words) if words else "")


def runs(m, test, minlen=8):
    """offset ranges of at least minlen consecutive bytes that pass test (address fields left out)"""
    out, start = [], None
    for i in range(SIZE + 1):
        ok = i < SIZE and m[i] is not None and not is_address_byte(i) and test(m[i])
        if ok and start is None:
            start = i
        elif not ok and start is not None:
            if i - start >= minlen:
                out.append((start, i - 1))
            start = None
    return out


def runs_text(m):
    """runs shaped like MediaTek power tables, found by shape alone: target powers in half dBm (0x14-0x30, 10 to 24
    dBm) and rate deltas in the form both siblings use (bit 7 enable, bit 6 increase, 5:0 half dB)"""
    power = runs(m, lambda v: 0x14 <= v <= 0x30)
    deltas = runs(m, lambda v: v & 0x80 and (v & 0x3f) <= 0x10)
    fmt = lambda rs: ", ".join("0x%03x-0x%03x" % r for r in rs) or "none"
    return ["# runs shaped like target powers (8 or more bytes in 0x14-0x30): %s" % fmt(power),
            "# runs shaped like rate deltas (8 or more bytes with bit 7 set and at most 8 dB): %s" % fmt(deltas)]


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("dump")
    ap.add_argument("--compare")
    a = ap.parse_args(argv[1:])
    m, valid = load(a.dump)
    if all(v is None for v in m):
        print("no block of the efuse map was found in %s" % a.dump)
        return 1
    ref = load(a.compare) if a.compare else None
    print("# %s" % summary(m, valid, "this map"))
    if ref:
        print("# %s" % summary(ref[0], ref[1], "the reference"))
    print("# every name but mt7921's own five is another chip's layout: a value is a lead, not a reading")
    for off, n, name, src, kind in FIELDS:
        here = decode(kind, m[off:off + n])
        line = "0x%03x %-62s %s" % (off, "%s [%s]" % (name, src), here)
        if ref:
            line += " | reference: %s" % decode(kind, ref[0][off:off + n])
        print(line)
    for line in runs_text(m):
        print(line)
    if ref:
        for line in runs_text(ref[0]):
            print(line.replace("# runs", "# the reference's runs"))
        diff = [o for o in range(0, SIZE, 16)
                if any(not is_address_byte(o + i) and m[o + i] is not None and ref[0][o + i] is not None and
                       m[o + i] != ref[0][o + i] for i in range(16))]
        print("# blocks whose bytes differ from the reference (address fields left out): %d of 160%s" % (
            len(diff), ": " + ", ".join("0x%03x" % o for o in diff[:40]) + (" ..." if len(diff) > 40 else "")
            if diff else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
