#!/usr/bin/env python3
"""read-trace.py's records line (continuation 7): per client attempt, what the station, device and BSS records said
when the first authentication left, said against the attempt (its access point, the card, another address), never
as an address; a record naming a stale peer read as such; a trace without the record probes read as not captured."""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "read-trace.py")
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


def line(t, ev, rest, task="wpa_supplicant", pid=245):
    return "%16s-%-5d [001] d.... %12.6f: %s: %s\n" % (task, pid, t, ev, rest)


def txd(t, pid):
    w0 = (0x10 << 25) | 62
    w1 = (1 << 31) | 1
    w2 = (1 << 31) | (1 << 13) | 0xb
    w3 = (1 << 28) | (15 << 11)
    w5 = (1 << 10) | pid
    return line(t, "mt1019_txd", "(mt76_connac_write_hw_txp+0x4/0x200 [mt76_connac_lib]) w0=0x%x w1=0x%x w2=0x%x "
                "w3=0x%x w5=0x%x w6=0x4 w7=0xb0000" % (w0, w1, w2, w3, w5), "mt76-tx phy8", 99)


def txs(t, pid):
    return line(t, "mt1019_txs", "(mt7921_mac_add_txs+0x4/0xa0 [mt7921_common]) t0=0x%x t1=0x25 t2=0x10000 "
                "t3=0x%x t4=0x1" % ((1 << 31) | (1 << 15) | (1 << 16), pid << 24), "napi/phy8-0", 98)


def build(peer, with_records=True):
    ls = []
    if with_records:
        ls.append(line(99.0, "mt1019_adddev", "(mt76_connac_mcu_uni_add_dev+0x4/0x2c0 [mt76_connac_lib]) enable=1 "
                       "omac=0 bandidx=0 wcid=19 own=card", "NetworkManager", 300))
        ls.append(line(99.5, "mt1019_addbss", "(mt76_connac_mcu_uni_add_bss+0x4/0x3a0 [mt76_connac_lib]) enable=0 "
                       "wcid=1 vtype=2 bssid=addr-1 ctxfreq=0 phyfreq=2412"))
    else:
        ls.append(line(99.0, "mt1019_adddev", "(mt76_connac_mcu_uni_add_dev+0x4/0x2c0 [mt76_connac_lib]) enable=1",
                       "NetworkManager", 300))
    ls += [
        line(100.0, "rdev_auth", "phy8, netdev:wlp6s0(41), auth type: 0, bssid: addr-2"),
        line(100.0001, "mt1019_staupdate", "(mt7921_mcu_sta_update+0x4/0xd0 [mt7921_common]) enable=1 state=0"),
    ]
    if with_records:
        ls.append(line(100.0002, "mt1019_starec", "(mt76_connac_mcu_sta_cmd+0x4/0x400 [mt76_connac_lib]) idx=1 "
                       "enable=1 state=0 newly=1 peer=%s" % peer))
    ls += [
        line(100.002, "console", "wlp6s0: authenticate with addr-2 (local address=card)"),
        line(100.025, "console", "wlp6s0: send auth to addr-2 (try 1/3)"),
        txd(100.026, 3),
        txs(100.030, 3),
        line(100.300, "console", "wlp6s0: authentication with addr-2 timed out"),
    ]
    return ls


def run(lines):
    with tempfile.TemporaryDirectory() as d:
        tr = os.path.join(d, "trace.txt")
        with open(tr, "w") as fh:
            fh.writelines(lines)
        return subprocess.run([sys.executable, "-I", TOOL, tr], capture_output=True, text=True, check=True).stdout


out = run(build("addr-2"))
rec = [l for l in out.splitlines() if l.startswith("records of attempt 1:")]
r = rec[0] if rec else ""
check("one records line for the attempt", len(rec) == 1)
check("the attempts line count is unchanged", len([l for l in out.splitlines() if l.startswith("attempt ")]) == 1)
check("right peer: station entry 1 named the attempt's access point",
      "station entry 1 named the attempt's access point when the frame left" in r)
check("the station record's state", "entry 1, state none" in r)
check("the device record: the card's own address, own-MAC index 0", "own address the card's own address, own-MAC index 0" in r)
check("the BSS record: disabled, another address, the radio's 2412 MHz",
      "BSS record: disabled, BSSID another address, conn_state field 1 (the driver sends !enable), 2412 MHz (the radio's" in r)
check("no address and no masked name printed in the records line", "addr-" not in r and "card;" not in r and
      not any(c.count(":") == 5 for c in r.split()))
out = run(build("addr-1"))
r = next((l for l in out.splitlines() if l.startswith("records of attempt 1:")), "")
check("stale peer: station entry 1 named another address", "station entry 1 named another address when the frame left" in r)
out = run(build("addr-2", with_records=False))
r = next((l for l in out.splitlines() if l.startswith("records of attempt 1:")), "")
check("a trace without the record probes: not captured", "not captured" in r)
check("no masked name in the records lines", all("addr-" not in l for l in out.splitlines() if l.startswith("records")))


# continuation 11: the records' own bytes (probe mt1019_mcusend), a station record for 5 GHz and a BSS record still
# on channel 1 with an ERP basic PHY; the address bytes inside them must never be printed
def arrays(b):
    b = bytes(b) + bytes(256 - len(b))
    return " ".join("b%d={%s}" % (i, ",".join("0x%x" % x for x in b[i * 64:(i + 1) * 64])) for i in range(4))


import struct  # noqa: E402
addr = [0x02, 0x11, 0x22, 0x33, 0x44, 0x55]
sta = bytes([0, 1]) + struct.pack("<H", 4) + bytes([0, 0, 0, 0])          # sta_req_hdr: bss 0, wlan 1, 4 TLVs
sta += struct.pack("<HHI", 0x00, 20, 0x10002) + bytes([1, 1]) + struct.pack("<H", 0) + bytes(addr) + struct.pack("<H", 3)
sta += struct.pack("<HHH", 0x15, 12, 0x0015) + bytes([0x08, 0, 0, 0, 0, 0])                  # PHY: OFDM, basic 0x15
sta += struct.pack("<HHH", 0x01, 16, 0x3fc0) + bytes(10)                                    # RA: OFDM 6..54
sta += struct.pack("<HHI", 0x07, 12, 0) + bytes([0, 0, 0, 0])                                # STATE: none
# the BSS basic TLV with active 1, as mt7921 sends it for a station
bss = bytes([0, 0, 0, 0]) + struct.pack("<HH", 0, 32) + bytes([1, 0, 0, 0]) + struct.pack("<I", 0x10000) + \
    bytes([1, 0]) + bytes(addr) + struct.pack("<HH", 0, 100) + bytes([1, 0x44]) + struct.pack("<HH", 0, 0x02) + bytes([0, 0])
rlm = bytes([0, 0, 0, 0]) + struct.pack("<HH", 2, 16) + bytes([1, 1, 0, 0, 2, 2, 0, 0, 0, 1, 0, 0])
extra = [
    line(99.6, "mt1019_mcusend", "(mt76_mcu_skb_send_and_get_msg+0x4/0x400 [mt76]) cmd=131074 len=%d %s" % (len(bss), arrays(bss))),
    line(99.61, "mt1019_mcusend", "(mt76_mcu_skb_send_and_get_msg+0x4/0x400 [mt76]) cmd=131074 len=%d %s" % (len(rlm), arrays(rlm))),
    line(100.00025, "mt1019_mcusend", "(mt76_mcu_skb_send_and_get_msg+0x4/0x400 [mt76]) cmd=131075 len=%d %s" % (len(sta), arrays(sta))),
]
ls = build("addr-2")
ls = sorted(ls + extra, key=lambda l: float(l.split(":")[0].split()[-1]))
out = run(ls)
r = next((l for l in out.splitlines() if l.startswith("records of attempt 1:")), "")
print(r)
check("the station record's bytes: PHY type OFDM, basic 0x15, legacy OFDM 6..54, state 0",
      "station record's bytes: PHY type OFDM, basic rates 0x15, legacy rates OFDM 6/9/12/18/24/36/48/54, state 0" in r)
check("the BSS record's bytes: PHY mode and an ERP non-HT basic PHY",
      "BSS record's bytes: active, PHY mode G+AX 2.4 GHz, non-HT basic PHY ERP" in r)
check("the BSS channel and band", "BSS channel: 1, band 2.4 GHz" in r)
check("no address byte from the records' bytes printed", "0x11" not in r and "11:22" not in r and "2,17,34" not in r)

# the same trace through maskmap.py, as trace-joins.sh writes it: the messages become decoded fields, no byte array
# and no address survives, and the reader gives the same records line from them
MASK = os.path.join(HERE, "..", "maskmap.py")
with tempfile.TemporaryDirectory() as d:
    raw, masked = os.path.join(d, "trace.raw"), os.path.join(d, "trace.txt")
    with open(raw, "w") as fh:
        fh.writelines(ls)
    subprocess.run([sys.executable, "-I", MASK, raw, masked], check=True)
    text = open(masked).read()
    out2 = subprocess.run([sys.executable, "-I", TOOL, masked], capture_output=True, text=True, check=True).stdout
mc = [l for l in text.splitlines() if "mt1019_mcusend" in l]
print(mc[-1] if mc else "")
check("maskmap: the messages keep no byte array", mc and not any("b0=" in l or "{0x" in l for l in mc))
check("maskmap: the station record's peer and the BSSID become names",
      any("rec=1" in l and "peer=addr-" in l for l in mc) and any("rec=2" in l and "bssid=addr-" in l for l in mc))
check("maskmap: no address in any form", not any(":11:22:33" in l or "0x11" in l for l in mc))
r2 = next((l for l in out2.splitlines() if l.startswith("records of attempt 1:")), "")
check("the reader gives the same records line from the rewritten messages", r2 == r and r)
print("%d failed" % fails)
sys.exit(1 if fails else 0)
