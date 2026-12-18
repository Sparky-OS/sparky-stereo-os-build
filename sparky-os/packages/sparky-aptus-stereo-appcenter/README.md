Stereo APTus
============

Sparky Stereo OS, Daniel Ramos's edition of SparkyLinux (by Paweł "pavroo" Pijanowski).

This package keeps Paweł Pijanowski’s main APTus pages alongside the edition’s stereo tabs.
It depends on sparky-aptus-appcenter for the shared system helper programs.
The main tree is copied from the source checkout’s 9/ directory and its absolute internal paths are relocated into this package’s namespace at build time.
The installed original package is never overwritten.
It owns paths named sparky-aptus-stereo-appcenter and its own polkit actions.
It never replaces or diverts the original's files.
The start page reads its own main/index.html category links and shows them below the unchanged edition sections.
Unrecognized requests go to the copied main handler, from its own working directory.

System offers compressed RAM swap (zram), absent and off in the edition by default.
The action /usr/lib/sparky-aptus-stereo-appcenter/actions/zram supports status, install and remove.
Status is unprivileged JSON with dpkg installation state, active zram0 swap state and translated display text.
Install and remove require root through the package's polkit policy.
Both this page and the Memory KCM call this same action.
Install explicitly requests Debian's systemd-zram-generator, including when already installed automatically, so apt records the person's choice.
The package depends on kmod so Debian’s generator can load the kernel module when it is first chosen.
It starts dev-zram0.swap immediately after install, using Debian’s configuration and the edition’s inherited-generator guard.
Removal stops the swap first, then its setup service, before removing the package.
A restart is mentioned only when systemd is not running, with that reason.
Failures remain with the shared problems engine and are read on the next page load.
A failed stop or device reset prevents removal; a failed start is retained with its repair.
Removal checks service Result and zero disksize after stopping, not only systemctl’s exit code.
The engine’s explicit repair retries the failed reset through Debian’s generator after swap is inactive.

The ordered sections offer 3D emulation, stereo players/editors/tools, VR and SteamVR, drivers, then System.
The shipped catalogue comes from the edition's image, emulation and role lists, with the VLC Stereo package selected by make-meta.py.
Install and remove use the shared engine.
The installed sparky-stereo-apt only-ours policy determines which names require a trusted edition candidate.
Other entries install APT's candidate from configured signed archives.
Names with no downloadable archive candidate are omitted, except only-ours names whose missing edition build remains a visible problem with Repair.
The system's configured Flathub remote supplies SlimeVR; no remote is added here.
The SlimeVR driver ZIP is downloaded and checked against its pinned SHA-256 before being made available in /var/cache/sparky-aptus-stereo-appcenter.
It is labelled Downloaded; its linked upstream instructions describe registration in SteamVR.
CODESYS 4 is an entry of the store-link kind: a card that says what the program is, who makes it and what the button does, and a button that opens the CODESYS Store in the person's web browser (as the person, never as root); registration, the licence agreement and the download stay with CODESYS, and the package installs and fetches nothing of theirs.
Hardware Setup owns driver choices.

Build with OUT=/scratch/output APTUS_SOURCE=/path/to/the/fork bash build.sh inside the package build container.
The default source is the build repository's APTus submodule.
The recipe uses the shared Lean Code standalone pipeline and retains the authored payload in its source package.

An entry that is not installed shows, beside its button, the install-time downloads it brings: the packages apt would install for it whose control file declares Sparky-Install-Download-Size and Sparky-Install-Download-Source, with the size and the source, on a metered connection (NetworkManager says yes or guess-yes) and, said, when NetworkManager cannot be read (ORDER 399b; Daniel, 2026-11-04: "warn the user with current size on stereo aptus interface or apt depending from where the user came").
The declaration, the metered test, the setting Sparky::Install-Downloads::Announce and the nine languages belong to sparky-stereo-apt (its reader, /usr/lib/sparky-stereo-apt/sparky_install_downloads.py), which apt's own notice uses too: one declaration, one reader, two front ends. This package depends on the version that has it.
FlightGear is an entry since 0.1.4; its data downloader, flightgear-data-installer, declares 1.75 GiB from SourceForge.

Vinci belongs to Multimedia, Video tools, alongside Kdenlive.
KamLynk belongs to Accessories, Devices, with the same accdev_kamlynk key as main.
Neither belongs to a stereo tab.
main-entries.json holds their publisher URLs, hashes, sizes and runtime requirements; catalogue.json remains the stereo catalogue.
The main handler and direct entry backends route these two programs to the same verified action and shared download notice.
Every added entry sentence and label is translated in the ten required languages.
A sync compares URI inventories per page against the fetched main source and keeps the existing edition additions and stereo tabs.
The source and installed-payload checks must find every main URI, both new entry keys, and an unchanged published stereo catalogue.

The published sparky-stereo-apt reader has nine language catalogues.
This package supplies the maintained reader's Spanish catalogue in a locale overlay and links the other nine catalogues to their existing owner.
The same installed reader still owns metered detection, settings, formatting and messages; no detector or second message set is implemented here.
An explicit SPARKY_INSTALL_DOWNLOADS_LANG override remains respected.

An entry's tools (ORDER 565).
Daniel, 2026-11-14: "only when someone install vinci - same for anything that needs this sort of dependancy".
A program an entry offers may need packages to run (Vinci: podman, distrobox, fuse3 and bsdextrautils; KamLynk: fuse3; a Flatpak entry: flatpak).
The entry declares them (`tools` in its row, or its kind's list in tools.py), and this package never depends on them.
Before the person installs, the entry's page says which tools are missing, how many packages apt would install for them and their download and disk sizes, read from `apt-get -s`; on a metered connection they join the program's own download in the shared notice.
The action refuses, with apt's reason, a tool that cannot be installed, before anything is downloaded; it downloads the program and verifies it, downloads the tools' archives, and only then installs.
Tools already installed are not reinstalled, upgraded or mentioned; one that apt had installed automatically is marked manual while the entry is installed, so apt's autoremove cannot take it from under the program.
Removing the entry removes no tool: those the entry brought or marked are marked as automatically installed unless another installed entry declares them, and apt decides from there.

DisplayCAL (0.1.10): an entry of Tools and utilities that is offered and not installed by default, with the sentence that it requires calibrator hardware and apt's sizes before the button; `actions/entry status ID` answers for one entry, which the Info Centre's Stereo 3D and Deep Colour page uses to offer "Install DisplayCAL" (ORDER 575).

Vinci (0.1.11): the entry pins Vinci 0.4.9, its release address, its size and its SHA-256; the download is refused and said when the bytes do not match (ORDER 589).

A program its maker publishes only as binaries (ORDER 40, 0.1.19).
SenseCom (SenseGlove's program that finds and connects their haptic gloves) and the SenseGlove API's two libraries are entries of the kind "tree": no source exists that the edition could build, so nothing of theirs is in this package, rebuilt or mirrored.
The row carries the address of a pinned file list (stereo/vendor/NAME.json: the maker's repository at one commit, and for each file its size, SHA-256 and mode) and that list's own SHA-256.
The action fetches the licence first and shows it, then every different file from the maker (the Unity player that the maker's tree holds twice is fetched once), checks each file against the list, installs the tools the entry declares, and only then puts the folder in place at once, with a link and a menu entry.
A wrong SHA-256, no network, an old glibc, a folder that is not ours, a damaged list and a missing Bluetooth adapter are each said in the person's language, and nothing is installed after a failure; nothing is accepted for the person: the maker's licence is MIT.
The maker's own updater stays in its files and is not run by the entry; a newer version arrives by a newer pin.

Codex CLI (OpenAI) and Claude Code (Anthropic) are entries of the kind "maker" on Accessories, Chatbot: tools whose makers release often and which update themselves.
Nothing of either is pinned in this package (no version, size or checksum; nothing refreshes one): when the person asks, the entry reads the maker's current release, says its size, fetches it as that person, verifies it against what the maker signs at that moment (OpenAI's Sigstore bundle; Anthropic's OpenPGP-signed manifest) and places it in that person's home where the maker's own installer puts it, so that `codex update` and `claude update` keep it current; the verifier (cosign, gpgv) comes with the entry.
The card shows the version as the tool answers it, and Uninstall, which leaves the person's settings and sign-in.

OpenLogi (AprilNEA) is an entry of the kind "signed-deb" on Accessories, Devices: a program whose maker publishes a Debian package signed with minisign.
Nothing of its release is pinned in this package (no version, size or checksum, no copy of the program): the entry reads the maker's current release where the maker's own installer reads it, says its size, fetches the package, its signature and the SHA256SUMS as an account with no rights, verifies the copies in a folder only the administrator enters (the signature against the maker's key, then exactly one SHA256SUMS entry) and installs the verified copy with apt.
minisign comes at install time, fetched from apt's authenticated archives and run from a private folder; it is never installed (since 0.1.30). A newer copy the maker's own update put there is left as it is; removal is apt's and keeps the person's OpenLogi settings.
Hardware Setup installs it for a Logitech device by running this entry's action (actions/entry openlogi install), so the verified download exists once; it only recommends this app center (this package depends on Hardware Setup), and says so when the app center is not installed.
Since 0.1.30: the root copy of each fetched file refuses links and anything but a regular file, bounded by its announced size; a latest-release answer that is not a redirect to the maker's release page, or a tag that is not a version number, is said and nothing is installed.
