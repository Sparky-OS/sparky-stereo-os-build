#!/usr/bin/python3
"""Create or clear an expendable test item using GNOME Keyring's public API."""
import sys

import dbus

SERVICE = 'org.freedesktop.Secret.Service'
ITEM = 'org.freedesktop.Secret.Item'
COLLECTION = 'org.freedesktop.Secret.Collection'
ROOT = '/org/freedesktop/secrets'
PUBLIC = 'org.freedesktop.secrets'


def main():
    bus = dbus.SessionBus()
    service = dbus.Interface(bus.get_object(PUBLIC, ROOT), SERVICE)
    action = sys.argv[1]
    default = service.ReadAlias('default')
    if action == 'lock':
        locked, prompt = service.Lock(dbus.Array([default], signature='o'))
        assert prompt == '/' and default in locked
        return
    if action == 'delete':
        matches, locked = service.SearchItems({'pim66-fault': 'active'})
        assert not locked and len(matches) == 1
        for path in matches:
            assert dbus.Interface(bus.get_object(PUBLIC, path), ITEM).Delete() == '/'
        return
    label = {'mismatch': 'Secret Service/PIM66 control label', 'refusal': ''}[action]
    _, session = service.OpenSession('plain', dbus.String('', variant_level=1))
    properties = {ITEM + '.Label': label,
                  ITEM + '.Attributes': dbus.Dictionary({'pim66-fault': 'active'}, signature='ss')}
    collection = dbus.Interface(bus.get_object(PUBLIC, default), COLLECTION)
    item, prompt = collection.CreateItem(properties,
        (session, dbus.ByteArray(b''), dbus.ByteArray(b'pim66-fault-fixture'), 'text/plain'), False)
    assert prompt == '/' and item != '/'


if __name__ == '__main__':
    main()
