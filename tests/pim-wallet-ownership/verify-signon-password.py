#!/usr/bin/python3
"""Match a synthetic SignOn password digest against its Secret Service entry."""
import hashlib
import json
import sys

import dbus

sys.dont_write_bytecode = True
sys.path.insert(0, '/usr/libexec/sparky-stereo-wallet-session')
from wallet_carry import Provider


def main():
    identity, digest = sys.argv[1:]
    with Provider(dbus.SessionBus(), 'org.freedesktop.secrets') as wallet:
        values = (wallet.read(item) for item in wallet.items(wallet.default_collection()))
        record, = (item for item in values if item.label == 'accounts/' + identity)
        account = json.loads(record.data)
        if not any(hashlib.sha256(value.encode()).hexdigest() == digest
                   for value in account.values()):
            raise SystemExit('SignOn item did not have the expected value')
        print(f'SignOn password read back correctly from accounts/{identity}')


if __name__ == '__main__':
    main()
