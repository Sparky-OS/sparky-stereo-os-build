# KDE Wallet session defaults

The regular GNOME Keyring and KDE Wallet PAM modules unlock their own stores. On an existing account the user service reads GNOME's public Secret Service and writes through KDE Wallet's compatibility name. It records a carry only after the values, labels, attributes and original keyring files match. The session retains its current public provider. The next user session selects KDE Wallet when the original contents still match.

An account without a saved keyring uses KDE Wallet from its first graphical login. System Settings keeps KDE Wallet's existing Secret Service preference. A personal override in the D-Bus data directory also keeps priority over the edition's selection.

The early user unit supplies a transient D-Bus activation file. The wallet then registers through the native Plasma PAM service. In wallet sessions the GNOME socket and service are skipped by systemd conditions. The original vendor files remain installed.
