#!/usr/bin/python3
"""Report the first native wallet window mapped by the fixture's compositor."""
import os
from pathlib import Path
import struct
import time
from urllib.error import HTTPError
from urllib.request import urlopen
import re
import sys
import zlib

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from dbus.types import UnixFd
from gi.repository import GLib


def capture_active_window(bus, path):
    source, target = os.pipe()
    with os.fdopen(source, 'rb') as pixels, os.fdopen(target, 'wb') as output:
        fd = UnixFd(output.fileno())
        metadata = bus.call_blocking(
            'org.kde.KWin.ScreenShot2', '/org/kde/KWin/ScreenShot2', 'org.kde.KWin.ScreenShot2',
            'CaptureActiveWindow', 'a{sv}h', ({'include-decoration': dbus.Boolean(True)}, fd), timeout=5)
        del fd
        output.close()
        width, height, stride = (int(metadata[key]) for key in ('width', 'height', 'stride'))
        format_id = int(metadata['format'])
        if not (32 < width <= 1280 and 32 < height <= 800 and stride >= 4 * width):
            raise RuntimeError('The native wallet window returned invalid capture dimensions')
        image = pixels.read(stride * height)
    stamp = time.time_ns() // 1_000_000
    if len(image) != stride * height or format_id not in (4, 5, 6, 16, 17, 18):
        raise RuntimeError('The native wallet window returned an unsupported capture format')
    channels = (2, 1, 0) if format_id in (4, 5, 6) else (0, 1, 2)
    rows = bytearray()
    for line in range(height):
        offset = line * stride
        rgb = bytearray(width * 3)
        for target, source in enumerate(channels):
            rgb[target::3] = image[offset + source:offset + 4 * width:4]
        rows.extend(b'\0' + rgb)
    if len(set(rows)) < 16:
        raise RuntimeError('The captured native wallet window is blank')

    def chunk(name, data):
        return struct.pack('>I', len(data)) + name + data + struct.pack('>I', zlib.crc32(name + data))

    path.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0))
                     + chunk(b'IDAT', zlib.compress(rows)) + chunk(b'IEND', b''))
    return stamp


class PromptWatch(dbus.service.Object):
    def __init__(self, name, bus, case, output):
        super().__init__(name, '/org/sparkyos/Pim66Prompt')
        self.bus = bus
        self.case = case
        self.output = output
        self.seen = False

    @dbus.service.method('org.sparkyos.Pim66Prompt', in_signature='s')
    def Mapped(self, stamp):
        if self.seen or not re.fullmatch(r'[0-9]{13}', stamp):
            return
        self.seen = True
        print(f'native_prompt_mapped_ms={stamp}', flush=True)
        if self.output:
            GLib.idle_add(self.capture)
            return
        # The fixture HTTP server records this request even though the path is absent.
        try:
            with urlopen(f'http://pim66-fixture.test:2525/pim66-prompt-{self.case}', timeout=2):
                pass
        except HTTPError as error:
            if error.code != 404:
                raise

    def capture(self):
        try:
            captured = capture_active_window(self.bus, self.output)
        except (OSError, RuntimeError, dbus.DBusException) as error:
            print(f'native_prompt_capture_error={error}', flush=True)
        else:
            print(f'native_prompt_painted_ms={captured}', flush=True)
        return GLib.SOURCE_REMOVE


def main():
    case, *capture = sys.argv[1:]
    output = Path(capture[0]) if capture else None
    if not re.fullmatch(r'[a-z0-9-]+', case):
        raise SystemExit('Invalid prompt proof case')
    DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    name = dbus.service.BusName('org.sparkyos.Pim66Prompt', bus=bus, do_not_queue=True)
    watch = PromptWatch(name, bus, case, output)
    try:
        GLib.MainLoop().run()
    finally:
        watch.remove_from_connection()


if __name__ == '__main__':
    main()
