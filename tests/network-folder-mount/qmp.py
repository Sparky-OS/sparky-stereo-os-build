#!/usr/bin/python3 -I
"""A person's hands and eyes on a Plasma guest, through QEMU's own QMP (no program in the session).
From row 1016's kit (tests/sparky-stereo-hotspot/plasma/qmp.py); row 681 adds rclick, dclick and typefile.

  qmp.py SOCKET shot FILE.png            the screen as the guest's display shows it (QMP screendump, PNG)
  qmp.py SOCKET click X Y [W H]          the USB tablet moved to pixel X,Y of a W x H display (default 1280 x 800),
                                         then the left button pressed and released
  qmp.py SOCKET rclick X Y [W H]         the same with the right button (a context menu)
  qmp.py SOCKET dclick X Y [W H]         two left clicks
  qmp.py SOCKET move X Y [W H]           the pointer only
  qmp.py SOCKET keys KEY [KEY...]        one chord of QEMU key codes (e.g. ctrl alt t; ret; esc)
  qmp.py SOCKET type TEXT                plain ASCII text, one key at a time
  qmp.py SOCKET typefile FILE            the first line of FILE, typed (a secret never on a command line)
  qmp.py SOCKET wheel X Y N [W H]        the pointer to X,Y, then N wheel steps (negative: up)
"""
import json
import socket
import sys
import time


class Qmp:
    def __init__(self, path):
        self.s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.s.connect(path)
        self.f = self.s.makefile('rwb')
        self.read()  # greeting
        self.cmd('qmp_capabilities')

    def read(self):
        while True:
            line = self.f.readline()
            if not line:
                raise SystemExit('QMP closed')
            msg = json.loads(line)
            if 'event' not in msg:
                return msg

    def cmd(self, name, **args):
        self.f.write(json.dumps({'execute': name, 'arguments': args} if args else {'execute': name}).encode() + b'\n')
        self.f.flush()
        reply = self.read()
        if 'error' in reply:
            raise SystemExit(f'{name}: {reply["error"]}')
        return reply.get('return')

    def move(self, x, y, w, h):
        ax = round(x * 32767 / max(1, w - 1))
        ay = round(y * 32767 / max(1, h - 1))
        self.cmd('input-send-event', events=[{'type': 'abs', 'data': {'axis': 'x', 'value': ax}},
                                             {'type': 'abs', 'data': {'axis': 'y', 'value': ay}}])

    def click(self, x, y, w, h, button='left'):
        self.move(x, y, w, h)
        time.sleep(0.15)
        self.cmd('input-send-event', events=[{'type': 'btn', 'data': {'button': button, 'down': True}}])
        time.sleep(0.08)
        self.cmd('input-send-event', events=[{'type': 'btn', 'data': {'button': button, 'down': False}}])

    def keys(self, names):
        self.cmd('send-key', keys=[{'type': 'qcode', 'data': n} for n in names])


QCODES = {' ': 'spc', '-': 'minus', '.': 'dot', '/': 'slash', '_': ('shift', 'minus'), ':': ('shift', 'semicolon'),
          '@': ('shift', '2'), '=': 'equal', ',': 'comma', '~': ('shift', 'grave_accent')}


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    q = Qmp(argv[1])
    verb = argv[2]
    if verb == 'shot':
        q.cmd('screendump', filename=argv[3], format='png')
    elif verb in ('click', 'rclick', 'dclick', 'move'):
        x, y = int(argv[3]), int(argv[4])
        w, h = (int(argv[5]), int(argv[6])) if len(argv) > 6 else (1280, 800)
        if verb == 'move':
            q.move(x, y, w, h)
        elif verb == 'rclick':
            q.click(x, y, w, h, 'right')
        else:
            q.click(x, y, w, h)
            if verb == 'dclick':
                time.sleep(0.08)
                q.click(x, y, w, h)
    elif verb == 'typefile':
        with open(argv[3], encoding='ascii') as f:
            text = f.readline().rstrip('\n')
        for ch in text:
            code = QCODES.get(ch)
            if code is None:
                code = ('shift', ch.lower()) if ch.isupper() else (ch,)
            q.keys(list(code) if isinstance(code, tuple) else [code])
            time.sleep(0.05)
    elif verb == 'wheel':
        x, y, n = int(argv[3]), int(argv[4]), int(argv[5])
        w, h = (int(argv[6]), int(argv[7])) if len(argv) > 7 else (1280, 800)
        q.move(x, y, w, h)
        button = 'wheel-down' if n > 0 else 'wheel-up'
        for _ in range(abs(n)):
            q.cmd('input-send-event', events=[{'type': 'btn', 'data': {'button': button, 'down': True}}])
            q.cmd('input-send-event', events=[{'type': 'btn', 'data': {'button': button, 'down': False}}])
            time.sleep(0.05)
    elif verb == 'keys':
        q.keys(argv[3:])
    elif verb == 'type':
        for ch in argv[3]:
            code = QCODES.get(ch)
            if code is None:
                code = ('shift', ch.lower()) if ch.isupper() else (ch,)
            q.keys(list(code) if isinstance(code, tuple) else [code])
            time.sleep(0.05)
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
