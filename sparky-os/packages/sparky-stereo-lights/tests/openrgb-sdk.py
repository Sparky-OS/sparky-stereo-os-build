#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
"""openrgb-sdk.py [--port N] COMMAND: an independent OpenRGB SDK client for the proofs (written apart from the applet's C++).

state           JSON: protocol, controllers (name, LEDs, whether every LED is black, the first colour), profiles, the active one
set RRGGBB      every controller in its custom mode, every LED that colour (what OpenRGB's Quick Colors do)
save NAME       save the current colours as a profile (asks for local-client status, which OpenRGB grants on 127.0.0.1)
load NAME       load a profile
record DIR      write the server's raw replies (controller data at protocol 6 and 4, the profile list) as test fixtures
notices DIR     write one controller notice (SignalUpdate) of each kind a colour change causes: a mode change and new colours
animate S FPS   for S seconds, FPS times a second, every LED a new colour (what an effect does to the server)
settings        JSON: OpenRGB's ProfileManager settings (its "Load Profile on Open" is open_profile)
watch S         for S seconds, every controller notice (SignalUpdate) OpenRGB sends, one line each: when, which device, why
                (0: new colours, else the device's data); a client's act shows even on lights OpenRGB reads as black
Layout from OpenRGB 1.0's Documentation/OpenRGBSDK.md; it talks only to OpenRGB's server, never to a device."""
import json
import socket
import struct
import sys
import time

PROTO = 6


class Sdk:
    def __init__(self, port, proto=PROTO):
        self.s = socket.create_connection(("127.0.0.1", port), timeout=5)
        self.buf = b""
        self.send(0, 40, struct.pack("<I", proto))
        h, body = self.wait(40)
        self.proto = min(proto, struct.unpack_from("<I", body)[0])
        self.send(0, 50, b"proof instrument\0")

    def send(self, dev, pid, body=b""):
        self.s.sendall(b"ORGB" + struct.pack("<III", dev, pid, len(body)) + body)

    def more(self):
        data = self.s.recv(65536)
        if not data:
            raise ConnectionError("OpenRGB closed the connection")
        self.buf += data

    def recv(self):
        while len(self.buf) < 16:
            self.more()
        magic, dev, pid, size = struct.unpack_from("<4sIII", self.buf)
        assert magic == b"ORGB", magic
        while len(self.buf) < 16 + size:
            self.more()
        body = self.buf[16:16 + size]
        self.buf = self.buf[16 + size:]
        return (dev, pid), body

    def wait(self, pid):
        while True:
            h, body = self.recv()
            if h[1] == pid:
                return h, body
            if h[1] == 159:  # profile about to load: acknowledge it
                self.send(h[0], 10, struct.pack("<II", 159, 0))


class R:
    def __init__(self, b):
        self.b, self.p = b, 0

    def u16(self):
        v = struct.unpack_from("<H", self.b, self.p)[0]
        self.p += 2
        return v

    def u32(self):
        v = struct.unpack_from("<I", self.b, self.p)[0]
        self.p += 4
        return v

    def s(self):
        n = self.u16()
        v = self.b[self.p:self.p + n].split(b"\0")[0].decode()
        self.p += n
        return v

    def skip(self, n):
        self.p += n


def mode(r, v):
    r.s()
    if v < 6:
        r.u32()
    r.skip(4 * 3)
    if v >= 3:
        r.skip(8)
    r.skip(4 * 3)
    if v >= 3:
        r.skip(4)
    r.skip(8)
    r.skip(4 * r.u16())


def zone(r, v):
    r.s()
    r.skip(16)
    r.skip(r.u16())
    if v >= 4:
        for _ in range(r.u16()):
            r.s()
            r.skip(12)
            if v >= 6:
                r.skip(r.u16())
                r.skip(4)
    if v >= 5:
        r.skip(4)
    if v >= 6:
        r.skip(4)
        for _ in range(r.u16()):
            mode(r, v)
        r.s()


def controller(body, v):
    r = R(body)
    size = r.u32()
    r.u32()
    c = {"name": r.s()}
    c["vendor"] = r.s() if v >= 1 else ""
    for _ in range(4):
        r.s()
    nm = r.u16()
    r.u32()
    for _ in range(nm):
        mode(r, v)
    for _ in range(r.u16()):
        zone(r, v)
    leds = r.u16()
    for _ in range(leds):
        r.s()
        if v < 6:
            r.u32()
    colors = [r.u32() for _ in range(r.u16())]
    if v >= 5:
        for _ in range(r.u16()):
            r.s()
        r.u32()
    if v >= 6:
        dn = r.s()
        r.skip(r.u32())
        c["name"] = dn or c["name"]
    c["parsed_whole"] = r.p == size == len(body)
    c["leds"] = leds
    c["colors"] = colors
    return c


def controllers(sdk):
    sdk.send(0, 0)
    _, body = sdk.wait(0)
    n = struct.unpack_from("<I", body)[0]
    ids = list(struct.unpack_from("<%dI" % n, body, 4)) if sdk.proto >= 6 else list(range(n))
    out = []
    for i in ids:
        sdk.send(i, 1, struct.pack("<I", sdk.proto))
        _, b = sdk.wait(1)
        c = controller(b, sdk.proto)
        c["id"] = i
        out.append(c)
    return out


def profiles(sdk):
    sdk.send(0, 150)
    _, b = sdk.wait(150)
    r = R(b)
    r.u32()
    return [r.s() for _ in range(r.u16())]


def active(sdk):
    sdk.send(0, 156)
    _, b = sdk.wait(156)
    return b.split(b"\0")[0].decode()


def main():
    args = sys.argv[1:]
    port = 6742
    if args[:1] == ["--port"]:
        port = int(args[1])
        args = args[2:]
    sdk = Sdk(port)
    cmd = args[0]
    if cmd == "state":
        cs = controllers(sdk)
        print(json.dumps({
            "protocol": sdk.proto,
            "controllers": [{"id": c["id"], "name": c["name"], "leds": c["leds"], "parsed_whole": c["parsed_whole"],
                             "all_black": all((x & 0xFFFFFF) == 0 for x in c["colors"]),
                             "first": "%02x%02x%02x" % (c["colors"][0] & 0xFF, (c["colors"][0] >> 8) & 0xFF, (c["colors"][0] >> 16) & 0xFF) if c["colors"] else None} for c in cs],
            "profiles": profiles(sdk), "active": active(sdk)}, ensure_ascii=False))
    elif cmd == "set":
        rgb = int(args[1], 16)
        color = (rgb >> 16) | (rgb & 0xFF00) | ((rgb & 0xFF) << 16)  # RGBColor is 0x00BBGGRR
        for c in controllers(sdk):
            sdk.send(c["id"], 1100)
            sdk.send(c["id"], 1050, struct.pack("<IH", 6 + 4 * len(c["colors"]), len(c["colors"])) + struct.pack("<I", color) * len(c["colors"]))
        time.sleep(0.5)
        print("set", args[1])
    elif cmd == "save":
        sdk.send(0, 52, struct.pack("<I", 1 | 4 | (1 << 16)))
        time.sleep(0.3)
        sdk.send(0, 151, args[1].encode() + b"\0")
        time.sleep(1.0)
        print("profiles", profiles(sdk))
    elif cmd == "record":
        import os
        os.makedirs(args[1], exist_ok=True)
        sdk.send(0, 0)
        _, body = sdk.wait(0)
        n = struct.unpack_from("<I", body)[0]
        ids = list(struct.unpack_from("<%dI" % n, body, 4))
        # the server answers in the version agreed when the connection began, so each version gets its own connection
        for proto in (6, 4):
            conn = sdk if proto == PROTO else Sdk(port, proto)
            for k, i in enumerate(ids):
                # before protocol 6 the id is the index (OpenRGBSDK.md, Device IDs)
                conn.send(i if proto >= 6 else k, 1, struct.pack("<I", proto))
                _, b = conn.wait(1)
                open(os.path.join(args[1], "controller-%d-p%d.bin" % (k, proto)), "wb").write(b)
        sdk.send(0, 150)
        _, b = sdk.wait(150)
        open(os.path.join(args[1], "profiles.bin"), "wb").write(b)
        print("recorded", len(ids), "controllers")
    elif cmd == "notices":
        import os
        os.makedirs(args[1], exist_ok=True)
        other = Sdk(port)
        c = controllers(other)[0]
        n = len(c["colors"])
        other.send(c["id"], 1100)
        other.send(c["id"], 1050, struct.pack("<IH", 6 + 4 * n, n) + struct.pack("<I", 0x00336699) * n)
        got = {}
        deadline = time.time() + 5
        while len(got) < 2 and time.time() < deadline:
            h, b = sdk.recv()
            if h[1] == 1150 and h[0] == c["id"]:
                got.setdefault(struct.unpack_from("<I", b, 4)[0], b)
        for reason, b in sorted(got.items()):
            open(os.path.join(args[1], "notice-reason%d-p%d.bin" % (reason, sdk.proto)), "wb").write(b)
        print("recorded notices", sorted(got), "of", c["name"], "with", n, "LEDs")
    elif cmd == "animate":
        seconds, fps = float(args[1]), float(args[2])
        cs = controllers(sdk)
        for c in cs:
            sdk.send(c["id"], 1100)
        sent, start = 0, time.time()
        while time.time() - start < seconds:
            color = (sent * 37) & 0xFFFFFF or 1
            for c in cs:
                n = len(c["colors"])
                sdk.send(c["id"], 1050, struct.pack("<IH", 6 + 4 * n, n) + struct.pack("<I", color) * n)
            sent += 1
            time.sleep(max(0.0, start + sent / fps - time.time()))
        print("animated", sent, "frames")
    elif cmd == "settings":
        sdk.send(0, 52, struct.pack("<I", (1 << 4) | (1 << 16)))
        sdk.send(0, 250, b"ProfileManager\0")
        _, b = sdk.wait(250)
        print(b.split(b"\0")[0].decode())
    elif cmd == "watch":
        seconds, start, seen = float(args[1]), time.time(), 0
        sdk.s.settimeout(0.5)
        while time.time() - start < seconds:
            try:
                h, b = sdk.recv()
            except socket.timeout:
                continue  # what was read so far stays in the buffer
            except ConnectionError:
                print("%.3f closed" % time.time(), flush=True)
                break
            if h[1] == 1150:
                print("%.3f notice device %d reason %d" % (time.time(), h[0], struct.unpack_from("<I", b, 4)[0]), flush=True)
                seen += 1
        print("notices", seen)
    elif cmd == "load":
        sdk.send(0, 152, args[1].encode() + b"\0")
        time.sleep(1.0)
        print("active", active(sdk))


if __name__ == "__main__":
    main()
