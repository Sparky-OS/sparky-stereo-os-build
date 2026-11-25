# KDE Wallet session defaults

The regular GNOME Keyring and KDE Wallet PAM modules unlock their own stores. On an existing account the user service reads GNOME's public Secret Service and writes through KDE Wallet's compatibility name. It records a carry only after the values, labels, attributes and original keyring files match. The session retains its current public provider. The next user session selects KDE Wallet when the original contents still match.

The package adds a static activation directory to the systemd user environment. The session bus reads it at startup. The Secret Service descriptor runs the selector on activation. Runtime and personal D-Bus service files have higher priority. The selector uses KDE Wallet's existing Secret Service preference and the carry record.

The native Plasma PAM path can register KDE Wallet itself. The selector also asks systemd to start the native wallet daemon when the user manager has a display. GNOME's socket and service have systemd conditions for the default keyring locations and completed carry record. The status of each login route is established by the disposable bench in `tests/pim-wallet-ownership/native-session`. The Wallet Credential Storage help page explains which native provider is available in a text session and when its credentials are copied.

Run `build-in-container.sh` with the signed edition repository in `SPARKY_REPO_DIR`, the Lean Code archive configuration folder in `SPARKY_LC_ARCHIVE_DIR` and an output folder in `OUT`. The script writes the source closure, the Lean Code binary and its HR companion, the build record and the wiring test log.
