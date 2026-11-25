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
