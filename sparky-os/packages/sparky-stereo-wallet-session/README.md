# KDE Wallet login defaults

`sparky-stereo-look` supplies the edition’s Plasma session defaults. The companion package installs its architecture-specific PAM module and the Secret Service activation rule. It applies the existing KDE Wallet preference at SDDM login. The GNOME Keyring package and its original login module remain available.

The migration uses the PAM-authenticated login. Before the graphical session starts, the original collection is exposed on a private D-Bus address by GNOME Keyring. Its directory is mounted read-only in the migration process’s mount namespace. KDE Wallet opens on a second private bus with the existing `pam_kwallet` derivation. The migration compares each value and all its attributes before closing the wallet and allowing the ordinary Plasma PAM service to start its normal instance. The desktop’s wallet instance uses the standard `org.freedesktop.secrets` name. The record stores a fingerprint of the original files. An unchanged source is skipped at the next login.

A failed carry keeps the current provider. The edition’s Problems page shows the reason and offers a retry at sign-in through a KDE confirmation dialog. Closing that confirmation leaves the current session and the problem available.

Build a native source closure with `dpkg-buildpackage -F -us -uc` in the edition’s offline build container after resolving the declared build dependencies. The password-store and SDDM fixture tests live in `tests/pim-wallet-ownership`.
