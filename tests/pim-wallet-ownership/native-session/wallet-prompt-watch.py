#!/usr/bin/python3
"""Report the first native wallet window mapped by the guest's compositor."""
from urllib.error import HTTPError
from urllib.request import urlopen
import re
import sys

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib


class PromptWatch(dbus.service.Object):
    def __init__(self, name, case):
        super().__init__(name, '/org/sparkyos/Pim66Prompt')
        self.case = case
        self.seen = False

    @dbus.service.method('org.sparkyos.Pim66Prompt', in_signature='s')
    def Mapped(self, stamp):
        if self.seen or not re.fullmatch(r'[0-9]{13}', stamp):
            return
        self.seen = True
        print(f'native_prompt_mapped_ms={stamp}', flush=True)
        if self.case == 'native':
            return
        # The fixture HTTP server records this request even though the path is absent.
        try:
            with urlopen(f'http://pim66-fixture.test:2525/pim66-prompt-{self.case}', timeout=2):
                pass
        except HTTPError as error:
            if error.code != 404:
                raise


def main():
    case, = sys.argv[1:]
    if not re.fullmatch(r'[a-z0-9-]+', case):
        raise SystemExit('Invalid prompt proof case')
    DBusGMainLoop(set_as_default=True)
    name = dbus.service.BusName('org.sparkyos.Pim66Prompt', bus=dbus.SessionBus(), do_not_queue=True)
    watch = PromptWatch(name, case)
    try:
        GLib.MainLoop().run()
    finally:
        watch.remove_from_connection()


if __name__ == '__main__':
    main()
