#!/usr/bin/python3
# Row 498 rig: a virtual smart card for vsmartcard's vpcd reader (pcscd's ifd-vpcd), written for this test because
# python3-virtualsmartcard 3.3+dfsg-2 does not start on Debian testing (its CryptoUtils falls back to Python 2's `sha`).
# vpcd's protocol (vsmartcard, ifd-vpcd.c): the card connects to vpcd's port; every message is a 2-byte big-endian
# length and a payload; a 1-byte payload is a control (0 power off, 1 power on, 2 reset, 4 send the answer to reset),
# anything longer an APDU, answered with the response APDU.
#   vcard.py --atr HEX [--port 35963] [--card plain|openpgp]
# plain: answers every APDU with 6D 00 (an unknown card); openpgp: enough of the OpenPGP card 3.4 for OpenSC's openpgp
# driver to bind and list a token (no keys, no PIN is ever checked: VERIFY answers 69 82).
import argparse
import socket
import struct
import sys
import time

AID = bytes.fromhex('D27600012401 0304 0005 00000498 0000'.replace(' ', ''))
HIST = bytes.fromhex('0031F573C00160059000')


def tlv(tag, value):
    t = tag.to_bytes(2 if tag > 0xFF else 1, 'big')
    n = len(value)
    length = bytes([n]) if n < 0x80 else (bytes([0x81, n]) if n < 0x100 else bytes([0x82]) + n.to_bytes(2, 'big'))
    return t + length + value


def openpgp_objects():
    ext = bytes.fromhex('7D000BFE080000FF0000')
    rsa = bytes.fromhex('010800002000')
    pw = bytes.fromhex('007F7F7F030003')
    disc = (tlv(0xC0, ext) + tlv(0xC1, rsa) + tlv(0xC2, rsa) + tlv(0xC3, rsa) + tlv(0xC4, pw) +
            tlv(0xC5, bytes(60)) + tlv(0xC6, bytes(60)) + tlv(0xCD, bytes(12)))
    ard = tlv(0x4F, AID) + tlv(0x5F52, HIST) + tlv(0x73, disc)
    return {
        0x006E: tlv(0x6E, ard),
        0x004F: AID,
        0x5F52: HIST,
        0x0065: tlv(0x65, tlv(0x5B, b'Row 498 Fixture') + tlv(0x5F2D, b'en') + tlv(0x5F35, b'9')),
        0x005E: b'',
        0x5F50: b'',
        0x7F21: b'',
        0x007A: tlv(0x7A, tlv(0x93, bytes(3))),
        0x00C4: pw,
        0x00C0: ext,
        0x00C5: bytes(60),
        0x00C6: bytes(60),
        0x00CD: bytes(12),
        0x0101: b'', 0x0102: b'', 0x0103: b'', 0x0104: b'',
    }


class Card:
    def __init__(self, kind):
        self.kind = kind
        self.selected = False
        self.objects = openpgp_objects() if kind == 'openpgp' else {}
        self.pending = b''

    def answer(self, apdu, log):
        if len(apdu) < 4:
            return b'\x67\x00'
        cla, ins, p1, p2 = apdu[:4]
        if self.kind != 'openpgp':
            return b'\x6D\x00'
        if ins == 0xA4 and p1 == 0x04:
            n = apdu[4] if len(apdu) > 4 else 0
            name = apdu[5:5 + n]
            if AID.startswith(name) and n >= 6:
                self.selected = True
                return tlv(0x6F, tlv(0x84, AID)) + b'\x90\x00'
            return b'\x6A\x82'
        if ins == 0xA4:
            return b'\x6A\x82'
        if ins == 0xCA:
            tag = (p1 << 8) | p2
            if tag in self.objects:
                data = self.objects[tag]
                le = apdu[-1] if len(apdu) == 5 else 256
                if le and len(data) > (le or 256):
                    self.pending = data[le:]
                    rest = len(self.pending)
                    return data[:le] + bytes([0x61, min(rest, 0xFF)])
                return data + b'\x90\x00'
            return b'\x6A\x88'
        if ins == 0xC0 and self.pending:
            data, self.pending = self.pending[:256], self.pending[256:]
            return data + (bytes([0x61, min(len(self.pending), 0xFF)]) if self.pending else b'\x90\x00')
        if ins == 0x20:
            # VERIFY: a PIN is never checked here (row 498: no PIN in any test)
            return b'\x69\x82'
        if ins == 0x47:
            return b'\x6A\x88'
        return b'\x6D\x00'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--atr', required=True)
    ap.add_argument('--port', type=int, default=35963)
    ap.add_argument('--card', default='plain', choices=['plain', 'openpgp'])
    ap.add_argument('--log', default='')
    a = ap.parse_args()
    atr = bytes.fromhex(a.atr.replace(':', '').replace(' ', ''))
    card = Card(a.card)
    log = open(a.log, 'a') if a.log else None
    for _ in range(50):
        try:
            s = socket.create_connection(('127.0.0.1', a.port))
            break
        except OSError:
            time.sleep(0.2)
    else:
        print('vcard: vpcd does not answer on port %d' % a.port, file=sys.stderr)
        return 1

    def recv(n):
        b = b''
        while len(b) < n:
            c = s.recv(n - len(b))
            if not c:
                raise EOFError
            b += c
        return b
    try:
        while True:
            (n,) = struct.unpack('!H', recv(2))
            msg = recv(n)
            if n == 1:
                if msg[0] == 4:
                    s.sendall(struct.pack('!H', len(atr)) + atr)
                elif msg[0] in (0, 1, 2):
                    card.selected = False
                continue
            rsp = card.answer(msg, log)
            if log:
                log.write('%s -> %s\n' % (msg.hex(), rsp.hex()))
                log.flush()
            s.sendall(struct.pack('!H', len(rsp)) + rsp)
    except (EOFError, OSError):
        return 0


if __name__ == '__main__':
    sys.exit(main())
