#!/usr/bin/env python3
"""nl80211probe.py's element decoder on made beacon bodies: rates with basic ones and selectors, the ERP bits, the
HT operation's protection field, the HE operation's TXOP duration RTS threshold (continuation 11)."""
import importlib.util
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("probe", os.path.join(HERE, "..", "nl80211probe.py"))
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


def el(eid, body):
    return bytes([eid, len(body)]) + bytes(body)


# 2.4 GHz: 1, 2, 5.5, 11 basic; 6..54 extended; ERP with Use_Protection; HT protection 3 (non-HT mixed) and OBSS
ies = (el(1, [0x82, 0x84, 0x8b, 0x96, 0x0c, 0x12, 0x18, 0x24]) + el(3, [1]) + el(42, [0x02]) +
       el(50, [0x30, 0x48, 0x60, 0x6c]) + el(61, [1, 0x00] + list(struct.pack("<H", 0x0013)) + [0] * 18) +
       el(255, [36] + list(struct.pack("<I", (1023 << 4) | (5 << 24) | 4)) + [0xfc, 0xff]))
lines = probe.element_lines(0x0421, ies)
text = "\n".join(lines)
print(text)
check("short preamble and slot read", "short preamble yes, short slot time yes" in text)
check("basic rates marked", "1 (basic), 2 (basic), 5.5 (basic), 11 (basic), 6, 9, 12, 18, 24, 36, 48, 54" in text)
check("ERP Use_Protection 1", "NonERP_Present 0, Use_Protection 1, Barker_Preamble_Mode 0" in text)
check("HT protection 3 named", "HT protection 3 (non-HT mixed)" in text and "OBSS non-HT stations present 1" in text)
check("HE RTS threshold off", "TXOP duration RTS threshold off (1023)" in text and "BSS colour 5" in text)
check("DS channel", "DS parameter set: channel 1" in text)

# 5 GHz: 6, 12, 24 basic with an HT selector; HE threshold 10 (x32 us); HT protection 0
ies5 = (el(1, [0x8c, 0x12, 0x98, 0x24, 0xb0, 0x48, 0x60, 0x6c, 0xff]) +
        el(61, [44, 0x05] + list(struct.pack("<H", 0)) + [0] * 18) +
        el(255, [36] + list(struct.pack("<I", 10 << 4)) + [0xfc, 0xff]))
t5 = "\n".join(probe.element_lines(None, ies5))
print(t5)
check("selector named, not a rate", "selector HT PHY" in t5 and "63.5" not in t5)
check("HT protection 0", "HT protection 0 (none)" in t5)
check("HE threshold 10", "TXOP duration RTS threshold 10 (x32 us)" in t5)
check("truncated element ignored", probe.elements_list(bytes([42, 5, 1])) == [(42, bytes([1]))])
# continuation 16: BSS load (clients), HE capabilities present, spatial reuse parameters
ies16 = (el(11, list(struct.pack("<H", 7)) + [120, 0, 0]) + el(255, [35] + [0] * 21) +
         el(255, [39, 0x06, 0x14]) + el(255, [36] + list(struct.pack("<I", (1023 << 4) | (42 << 24))) + [0xfc, 0xff]))
t16 = "\n".join(probe.element_lines(None, ies16))
print(t16)
check("BSS load: stations and utilization", "BSS load: 7 stations, channel utilization 120 of 255" in t16)
check("HE capabilities present", "HE capabilities present" in t16)
check("spatial reuse decoded with its offset", "PSR disallowed 0, non-SRG OBSS PD SR disallowed 1, non-SRG offset "
      "present 1, SRG information present 0, HESIGA SR value 15 allowed 0, non-SRG OBSS PD max offset 20" in t16)
check("BSS colour 42", "BSS colour 42" in t16)
wmm_off = el(221, bytes([0x00, 0x50, 0xf2, 0x02, 0x01, 0x01, 0x03, 0x00]) + bytes(16))
wmm_on = el(221, bytes([0x00, 0x50, 0xf2, 0x02, 0x01, 0x01, 0x81, 0x00]) + bytes(16))
other = el(221, bytes([0x00, 0x50, 0xf2, 0x04, 0x10, 0x4a]))
tw = "\n".join(probe.element_lines(None, wmm_off + other))
check("WMM parameter element: QoS Info and U-APSD 0 read from the byte",
      "WMM parameter element: QoS Info 0x03 (U-APSD 0, parameter set count 3)" in tw and tw.count("WMM") == 1)
check("WMM parameter element with U-APSD announced reads U-APSD 1",
      "QoS Info 0x81 (U-APSD 1, parameter set count 1)" in "\n".join(probe.element_lines(None, wmm_on)))
print("%d failed" % fails)
sys.exit(1 if fails else 0)
