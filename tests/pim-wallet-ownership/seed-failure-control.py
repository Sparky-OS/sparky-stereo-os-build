#!/usr/bin/python3
"""Create a synthetic Secret Service fixture for a failed carry."""
import argparse
import socket

import dbus


def main():
    labels = {'mismatch': 'Secret Service/PIM66 control label', 'refusal': ''}
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=labels)
    args = parser.parse_args()
    if socket.gethostname() != 'pim66-guest':
        parser.error('Use the disposable fixture guest')

    name = 'org.freedesktop.secrets'
    root = '/org/freedesktop/secrets'
    bus = dbus.SessionBus()
    service = dbus.Interface(bus.get_object(name, root), 'org.freedesktop.Secret.Service')
    _, session = service.OpenSession('plain', dbus.String('', variant_level=1), signature='sv')
    collection = service.ReadAlias('default', signature='s')
    if collection != root + '/collection/login':
        parser.error('The GNOME Keyring fixture must own the standard service')

    fields = dbus.Dictionary({
        'org.freedesktop.Secret.Item.Label': labels[args.mode],
        'org.freedesktop.Secret.Item.Attributes': dbus.Dictionary({'pim66-control': args.mode}, signature='ss'),
    }, signature='sv')
    secret = (session, dbus.ByteArray(b''), dbus.ByteArray(b'Only in the disposable PIM fixture'), 'text/plain')
    target = dbus.Interface(bus.get_object(name, collection), 'org.freedesktop.Secret.Collection')
    created, prompt = target.CreateItem(fields, secret, False, signature='a{sv}(oayays)b')
    dbus.Interface(bus.get_object(name, session), 'org.freedesktop.Secret.Session').Close()
    if created == '/' or prompt != '/':
        return 1
    print('Seeded synthetic control ' + args.mode)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
