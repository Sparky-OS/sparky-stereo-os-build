#!/usr/bin/python3
"""Measure a credential carry between two providers in the disposable guest."""
import argparse
import os
from collections import Counter
from dataclasses import dataclass, replace
import socket
import sys
import traceback

import dbus

ROOT = '/org/freedesktop/secrets'
SERVICE = 'org.freedesktop.Secret.Service'
COLLECTION = 'org.freedesktop.Secret.Collection'
ITEM = 'org.freedesktop.Secret.Item'
PROPERTIES = 'org.freedesktop.DBus.Properties'
PUBLIC = 'org.freedesktop.secrets'
WALLET = 'org.kde.secretservicecompat'
ABSENT = '/'


class ProbeError(Exception):
    pass


@dataclass(frozen=True)
class Entry:
    label: str
    attributes: tuple
    data: bytes
    media_type: str


class Provider:
    def __init__(self, bus, name):
        self.bus = bus
        self.owner = bus.get_name_owner(name)
        self.service = self.interface(ROOT, SERVICE)
        _, self.session = self.service.OpenSession('plain', dbus.String('', variant_level=1), signature='sv')

    def __enter__(self):
        return self

    def __exit__(self, *_exc):
        self.interface(self.session, 'org.freedesktop.Secret.Session').Close(signature='')

    def interface(self, path, name):
        return dbus.Interface(self.bus.get_object(self.owner, path, introspect=False), name)

    def properties(self, path, name):
        return self.interface(path, PROPERTIES).GetAll(name, signature='s')

    def items(self, collection):
        properties = self.properties(collection, COLLECTION)
        if properties['Locked']:
            raise ProbeError('collection-locked')
        return properties['Items']

    def persisted_items(self):
        properties = self.properties(ROOT, SERVICE)
        volatile = self.service.ReadAlias('session', signature='s')
        result = [item for path in properties['Collections'] if path != volatile for item in self.items(path)]
        return Counter(self.read(item) for item in result)

    def default_collection(self):
        path = self.service.ReadAlias('default', signature='s')
        if path == ABSENT:
            raise ProbeError('no-default-collection')
        return path

    def read(self, path):
        obj = self.interface(path, ITEM)
        properties = self.properties(path, ITEM)
        if properties['Locked']:
            raise ProbeError('item-locked')
        _, _, value, media = obj.GetSecret(self.session, signature='o', byte_arrays=True)
        attrs = tuple(sorted((str(k), str(v)) for k, v in properties['Attributes'].items()))
        return Entry(str(properties['Label']), attrs, bytes(value), str(media))

    def create(self, collection, entry):
        # Set attributes after storing the original MIME type and bytes. KWallet's
        # CreateItem otherwise interprets a foreign attribute named type=map.
        properties = dbus.Dictionary({f'{ITEM}.Label': entry.label}, signature='sv')
        secret = (self.session, dbus.ByteArray(b''), dbus.ByteArray(entry.data), entry.media_type)
        path, prompt = self.interface(collection, COLLECTION).CreateItem(properties, secret, False, signature='a{sv}(oayays)b')
        if path == ABSENT or prompt != ABSENT:
            raise ProbeError('create-item-refused')
        return path

    def set_attributes(self, path, attributes):
        self.interface(path, PROPERTIES).Set(ITEM, 'Attributes', dbus.Dictionary(dict(attributes), signature='ss', variant_level=1), signature='ssv')

    def delete(self, path):
        if self.interface(path, ITEM).Delete(signature='') != ABSENT:
            raise ProbeError('undo-requires-prompt')


def wallet_representation(entry):
    # GNOME Keyring always advertises text/plain, even after accepting binary.
    if entry.media_type == 'text/plain':
        try:
            entry.data.decode('utf-8')
        except UnicodeDecodeError:
            return replace(entry, media_type='application/octet-stream')
    return entry


def carry(source, target, repair_mime):
    original = source.persisted_items()
    wanted = Counter()
    for entry, count in original.items():
        wanted[wallet_representation(entry) if repair_mime else entry] += count
    if not wanted:
        raise ProbeError('source-items-missing')
    default = target.default_collection()
    initial = set(target.items(default))
    already = Counter(target.read(path) for path in initial)
    created = []
    pending_label = None
    try:
        for entry, count in (wanted - already).items():
            for _ in range(count):
                pending_label = entry.label
                path = target.create(default, entry)
                if path in initial or path in created:
                    raise ProbeError('unexpected-existing-item')
                created.append(path)
                pending_label = None
                target.set_attributes(path, entry.attributes)
                if target.read(path) != entry:
                    raise ProbeError('item-read-back-mismatch')
        if source.persisted_items() != original:
            raise ProbeError('source-changed-during-probe')
        actual = Counter(target.read(path) for path in target.items(default))
        if (wanted - actual) or sum(actual.values()) != len(initial) + len(created):
            raise ProbeError('wallet-contents-read-back-mismatch')
    except (ProbeError, dbus.DBusException):
        if pending_label is not None:
            # The published Wallet can register a new item before rejecting its
            # value. The bench owns the isolated wallet and has no other writer.
            added_paths = set(target.items(default)) - initial - set(created)
            for path in added_paths:
                failed = target.read(path)
                if failed.label == pending_label and not failed.data:
                    created.append(path)
        for path in reversed(created):
            target.delete(path)
        raise
    print(f'source-items={sum(wanted.values())} target-created={len(created)} target-reused={sum((wanted & already).values())}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-bus', required=True, help='Private GNOME keyring D-Bus address')
    parser.add_argument('--repair-gnome-mime', action='store_true')
    args = parser.parse_args()
    if socket.gethostname() != 'pim66-guest':
        parser.error('Run only in the disposable PIM guest')
    if args.source_bus == os.environ.get('DBUS_SESSION_BUS_ADDRESS'):
        parser.error('Supply a bus separate from the Plasma session bus')
    live = dbus.SessionBus()
    source = dbus.bus.BusConnection(args.source_bus)
    try:
        with Provider(source, PUBLIC) as old, Provider(live, WALLET) as wallet:
            carry(old, wallet, args.repair_gnome_mime)
    except ProbeError as error:
        print(f'carry-result=failed reason={error}', file=sys.stderr)
        return 1
    except dbus.DBusException as error:
        print(f'carry-result=failed dbus-error={error.get_dbus_name()}', file=sys.stderr)
        print("steps=" + ",".join(frame.name for frame in traceback.extract_tb(error.__traceback__)[-5:]), file=sys.stderr)
        for reason in ("Secret value contains invalid UTF-8", "Item label is missing", "Item label is invalid", "Item label is not a string", "Invalid signature"):
            if reason in error.get_dbus_message():
                print(f"known-error={reason}", file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
