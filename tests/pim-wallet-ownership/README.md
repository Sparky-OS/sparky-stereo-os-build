# Secret Service ownership and saved WebDAV credentials

Use these bench helpers with two disposable Debian testing containers, one containing the published Plasma packages under test and one serving synthetic mail and DAV.
The guest boots the package set with SDDM, its real PAM stack and the systemd user session.
The SSH-free guest console and QMP both use Unix sockets.
The provider override is an experiment inside the guest.

1. Give both containers a scratch bind mount at `/bench`, a shared read-only copy of these helpers, and the normal HTTPS-only apt helper.
   Start the containers with a core limit of exactly one and a total CPU quota of four.
   Install the published Plasma workspace, desktop, look and KWin together with Debian's SDDM, Breeze greeter, display and PAM packages, Linux kernel and initrd, systemd, D-Bus, KWallet, GNOME Keyring, GVfs backends, libsecret tools, cURL, socat and QEMU.
   Install OpenSSL, Dovecot, Radicale and aiosmtpd in the fixture container.
   Generate a synthetic account password in `/bench/fixture-auth` and a short-lived self-signed certificate and private key in `/bench/fixture-cert.pem` and `/bench/fixture-key.pem` for `pim66-fixture.test`. Keep the credentials restricted to the fixture.
2. Trust the fixture certificate in the guest package root and run `prepare-guest.sh` as root in the builder, passing the artifact owner's numeric `PIM66_UID` and `PIM66_GID`.
   Set up a Docker internal IPv4 bridge with isolated gateway mode and no other interfaces on either container.
   Run `start-fixtures.sh` in the server container and `boot-guest.sh published FIXTURE_IPV4` in the guest container.
   The guest has a connected subnet and four explicit TCP forwards. Its route table must have no default.
3. Wait for the SDDM greeter before running `guestctl.py BENCH published login`.
   The `screenshot` action can read the guest QMP output.
   After a forced logout the greeter can be on an inactive VT. Restart SDDM inside the guest, find the greeter's seat session with `loginctl list-sessions`, and activate that session with `loginctl activate SESSION` before sending keys.
4. Pass `measure-login.sh` to `guestctl.py BENCH published shell` early in login and once Plasma owns its shell name.
   Confirm that the user service manager is active, the PAM login reads `Service=sddm`, and the reported Secret Service executable belongs to the expected package.
   To test all fixture protocols, copy `check-fixtures.py` and the synthetic password into the guest's `/run`, then run it over the guest console.
5. Copy `gvfs-mount.py` to `/run/pim66-gvfs.py`, the synthetic password to `/run/pim66-fixture-auth` readable by the guest user, and `measure-gvfs.sh` to `/run/pim66-gvfs.sh`.
   In a GNOME Keyring-owned login, run the measure script with `seed` and then `reuse`.
   These cases require a first mount with one prompt, successful content read, confirmed item read-back, and a subsequent mount with zero prompts.
   Record the item label and a digest of the guest's original collection.
6. In the same guest, run `switch-guest-provider.sh apply` and log into the same test user.
   Once `measure-login.sh` shows `/usr/bin/ksecretd`, verify the original collection digest and run `measure-gvfs.sh missing`.
   An absent item and one credential prompt distinguish loss of access from a transport failure. Write and retrieve a separate wallet control item through the same Secret Service to confirm the new owner accepts storage.
   Run `switch-guest-provider.sh restore` and log in again. Run the `reuse` case with no supplied password.
7. Shut down the guest, stop the fixture daemons and remove the temporary containers, network and credentials. Preserve outcomes and labels, with credential values omitted.

The three cases are the published owner, a diagnostic owner change and a rollback.
The fixture controls exercise IMAP, SMTP, CalDAV, CardDAV and WebDAV independently of KDE Online Accounts.

## Read and carry through the old daemon

Use a fresh GNOME Keyring-owned login, with the same local DAV test credential saved in its login collection. Install `python3-dbus` in the guest. Copy `probe-original-items.py`, `copy-secret-service-items.py` and `measure-private-carry.sh` into the guest as `/run/pim66-original.py`, `/run/pim66-carry.py` and `/run/pim66-private-carry.sh`.

Run `/usr/bin/python3 /run/pim66-original.py --seed` as the logged-in test user with its session bus in the environment. The probe adds text, binary and map-shaped synthetic items. Keep the generated guest login password in `/run/pim66-pam-fixture` with mode `0400`, owned by the test user. This file is exclusively for the disposable fixture. In the same session, run `bash /run/pim66-private-carry.sh` as the test user.

The locked control must fail before creating an item. The native GNOME daemon on a private bus must return all persistent items after unlocking with the fixture password. The carry compares labels, every attribute and exact values in memory, then reruns without creating a duplicate. It writes only to KWallet's compatibility service. File digests and metadata for the original GNOME store must match around both runs.

GNOME Keyring 51.1 reports `text/plain` even for a secret it accepted with `application/octet-stream`. KWallet 6.32 rejects invalid UTF-8 under that media type. For the synthetic binary control, the carry uses `application/octet-stream` for the value that cannot be decoded as UTF-8 and verifies the original bytes and attributes. Use the copy script without `--repair-gnome-mime` for the rejection control on a clean fixture. Attach attributes after creating the value so that KWallet does not interpret a foreign `type=map` attribute as its own map serialization.

Use `switch-guest-provider.sh apply`, relogin through SDDM and wait for Plasma and KDE Wallet. Run `measure-gvfs.sh reuse`. The prior red case uses `missing` on a fresh guest without the carry. The expected positive result is zero prompts, the same fixture content and a saved item in `kdewallet` with the same label. Compare the original keyring hashes again and remove the disposable guest and any test password files when done.

## First login with the staged wallet package

Install the staged wallet session package in a new guest, together with its declared dependencies, before the first sign-in. Start `measure-first-wallet.sh` in the guest immediately before signing in through SDDM. The probe waits for the user bus and requests Secret Service while Plasma is still starting. It must see `/usr/bin/ksecretd` with its login collection unlocked and must store and retrieve a disposable Secret Service item without additional input. The published session bus allows 120 seconds for activation. This check allows up to 85 seconds so that a software-rendered guest can complete KWin and kcminit startup.

## Installed application controls

Build `measure-wallet-apis.cpp` with Qt Core, `qtkeychain-qt6-dev` and `libsignon-qt6-dev`. Run it as the test user in the actual SDDM session. The identity ID identifies the `accounts/ID` entry. Run `verify-signon-password.py ID DIGEST` in the same session. The check opens the wallet entry through Secret Service and matches the generated password digest against the values in the returned JSON map. The deprecated SignOn `verifySecret` method is a separate path and can return error 4 even after the storage extension wrote the record.

Build `measure-signon-token.cpp` with Qt Core, the public signond extension headers and `libsignon-extension.so.1`. Pass the installed `libkeyring-kwallet.so` path and the synthetic identity ID. This exercises the storage extension's method data without a real OAuth request.

Install the image's `libvlc5`, `vlc-plugin-base` and `pinentry-gnome3` in the guest. On the isolated network, use `vlc-keystore.py --save-test-password /run/pim66-fixture-auth` once and then use `vlc-keystore.py` without an input file. It selects the installed libsecret plugin and plays the HTTPS fixture's silent WAV through VLC's dummy audio sink. The save case accepts the first login dialog and requests persistent storage. A reuse case requires playback with zero dialogs.

Run `pinentry-cache.py seed /run/pim66-fixture-auth` as the test user with the environment of the Plasma session. Enter the synthetic passphrase in its own prompt and select the save checkbox. `pinentry-cache.py reuse /run/pim66-fixture-auth` verifies the `PASSWORD_FROM_CACHE` status and compares the value without printing it. Run both application reuse cases under GNOME Keyring before switching and again under KDE Wallet after the same account signs in.

## Failure and retry controls

Seed the `mismatch` mode with the original provider active. KDE Wallet normalizes the label after the `Secret Service/` folder prefix, so read-back differs. Seed `refusal` on a fresh control or after deliberately deleting just the mismatch fixture through the old provider. GNOME Keyring accepts the empty label and KDE Wallet rejects it. For the locked case, change only the disposable user's login hash, keeping the GNOME Keyring password and files intact. Restore the test hash after measuring the failure.

For each case, capture both original file digests, the public provider and a single Problems record. The record supplies the localized reason and a `retry` action. Once the synthetic fault is removed, run that action, accept its explicit KDE confirmation and sign in normally. Check all three consumer credentials again and require that the problem is cleared. Two further real logins must create no new carry record.

`check-wallet-carry.py EVIDENCE_DIR NEW_OUTPUT_DIR` checks saved receipts, returns nonzero for a missing or mismatched row and writes measured load and a TSV table. The scripts above perform the live operations used to collect the receipts.

## Live replay with the native providers

Pass the staged wallet session package and a new evidence directory to `native-session/run-wallet-proof.sh`. It installs the signed r1123a Plasma set and Debian inputs in disposable containers, then disconnects the proof endpoints from their setup network. It boots fresh and previously used QEMU test accounts, enters the real SDDM sessions, seeds and checks native application credentials, injects the three failure controls and measures the successive logins. The separate console probe boots a third overlay. The replay records its load, per-claim results and the guest receipts. It exits nonzero when a row diverges. The output directory lives on the lane SSD.

`PIM66_PREPARED` can point to an existing bench with the same input files and two isolated containers. The run still boots new overlays. The Docker service names, lane socket and signed pool are defined in the replay script. The disposable fixture input reaches the guest through its private serial console and real greeter. The replay avoids printing both synthetic passwords.

The earlier test that changed PAM and diverted vendor files remains as a measured comparison. The current package reads both providers through their public D-Bus interfaces from the ordinary user session. `native-session/measure-activation-dirs.sh` tests D-Bus descriptor priority under the packaged daemon. `measure-displayless-wallet.sh` captures the native Qt startup abort under GDB with both display variables removed. The latter runs only inside the isolated container with the lane's core limit.

## Compare static and bounded activation

Run `native-session/run-wallet-proof.sh --static CANDIDATE_DEB LEGACY_DEB NEW_OUTPUT_DIRECTORY`. The static archive is the development package with the systemd environment drop-in. Use 0.2.3 for the legacy pre-bus ordering control. The isolated two-core guest records the actual Secret Service provider, write and lookup results, credential request duration, VLC save and reuse, the user unit graph and load. Receipts distinguish a failure from a login route the runner could not enter. When the static route fails a console request, the runner also checks a disposable two-second pre-bus selector and its fault cases. Those units live only in the guest comparison overlay.
