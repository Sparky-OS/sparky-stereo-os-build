#!/usr/bin/python3
"""Read the synthetic GNOME keyring through its own Secret Service."""
import argparse
import sys

import dbus

ROOT = '/org/freedesktop/secrets'
SERVICE = 'org.freedesktop.Secret.Service'
COLLECTION = 'org.freedesktop.Secret.Collection'
ITEM = 'org.freedesktop.Secret.Item'
BUS = 'org.freedesktop.secrets'
PROPS = 'org.freedesktop.DBus.Properties'


def interface(bus, path, name):
    return dbus.Interface(bus.get_object(BUS, path, introspect=False), name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--seed', action='store_true')
    parser.add_argument('--expect-locked', action='store_true')
    args = parser.parse_args()
    bus = dbus.SessionBus()
    service = interface(bus, ROOT, SERVICE)
    _, session = service.OpenSession('plain', dbus.String('', variant_level=1), signature='sv')
    try:
        collections = interface(bus, ROOT, PROPS).Get(SERVICE, 'Collections', signature='ss')
        default = service.ReadAlias('default', signature='s')
        login = next((path for path in collections if path.endswith('/login')), None)
        if not login:
            print('login collection missing')
            return 1
        if args.seed:
            collection = interface(bus, login, COLLECTION)
            for label, attrs, value, mime in (
                ('PIM66 opaque', {'pim66-case': 'opaque', 'identifier': 'coração'}, b'\x00\xffdata', 'application/octet-stream'),
                ('PIM66 text', {'pim66-case': 'text', 'identifier': 'coração'}, b'fixture-only', 'text/plain'),
                ('PIM66 foreign map', {'pim66-case': 'map', 'type': 'map'}, b'{ "two": 2, "one": 1 }', 'application/octet-stream'),
            ):
                props = dbus.Dictionary({f'{ITEM}.Label': label, f'{ITEM}.Attributes': dbus.Dictionary(attrs, signature='ss')}, signature='sv')
                path, prompt = collection.CreateItem(props, (session, dbus.ByteArray(b''), dbus.ByteArray(value), mime), False, signature='a{sv}(oayays)b')
                assert path != '/' and prompt == '/', 'Synthetic item unexpectedly requires a prompt'
        total = 0
        for path in collections:
            props = interface(bus, path, PROPS)
            locked = bool(props.Get(COLLECTION, 'Locked', signature='ss'))
            items = props.Get(COLLECTION, 'Items', signature='ss')
            # A locked collection may expose no items. The lock is the control.
            if locked:
                print(f'collection={path.rsplit("/", 1)[-1]} locked=yes visible_count={len(items)}')
                if path == login and args.expect_locked:
                    return 0
                if path == login or items:
                    return 2
                continue
            if args.expect_locked and path == login:
                print('login collection unexpectedly unlocked')
                return 1
            found = service.GetSecrets(dbus.Array(items, signature='o'), session, signature='aoo', byte_arrays=True)
            if set(found) != set(items):
                print('unlocked read count differs from visible item count')
                return 3
            for item, (_, _, value, mime) in found.items():
                attrs = interface(bus, item, PROPS).Get(ITEM, 'Attributes', signature='ss')
                assert mime and isinstance(bytes(value), bytes)
                assert all(isinstance(key, str) and isinstance(value, str) for key, value in attrs.items())
            total += len(found)
            print(f'collection={path.rsplit("/", 1)[-1]} locked=no read_count={len(found)} default={path == default}')
        print(f'total_read={total}')
        return 0 if total >= 3 else 1
    finally:
        interface(bus, session, 'org.freedesktop.Secret.Session').Close(signature='')


if __name__ == '__main__':
    sys.exit(main())
