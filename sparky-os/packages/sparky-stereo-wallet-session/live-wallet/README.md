# Default wallet for a nonpersistent live boot

KDE Wallet 6.32.0 created these two files through its native Secret Service and password dialog. Create a collection labelled `kdewallet` with alias `default` in a new disposable graphical session, choose Blowfish and leave the password fields empty. Verify that `ReadAlias('default')` points to `kdewallet` and the collection's `Items` property is empty before taking the wallet file and its salt.

The two files travel together. In another empty native session, confirm that the daemon opens the seed and reads back a disposable value without a display. The equivalent session without the seed must fail that check. The package copies this seed only on a nonpersistent live boot with an empty native wallet directory.
