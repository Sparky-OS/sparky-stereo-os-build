# sparky-stereo-throw: Throw the desktop to televisions and Google Cast devices (queue rows 81 and 888)

A Chromecast, a Google TV, a TV with Google Cast built in or a television that plays from the network (DLNA) becomes one more screen of Stereo KWin.
The person throws the desktop to it from the Throw page in System Settings or with `sparky-stereo-throw throw <id>`.

## What a Throw does

1. **Discovery:** DNS-SD `_googlecast._tcp` through KDNSSD (Avahi); each device as it names itself (TXT `fn`), its model (`md`) and identity (`id`).
2. **The device table** (`data/devices.json`, installed in `/usr/share/sparky-stereo-throw/`): what each model plays in H.264 and the mode its screen gets.
   A model not in the table gets the first Chromecast's limits (1920x1080 at 30 frames a second, H.264 level 4.1), and the person is told once (row 81's review).
3. **The network screen:** the screencast protocol's version 7 request (`stream_virtual_output_with_properties`), its name the device's identity, its description the device's name, the table's mode, not a headset.
   KWin +stereo3d66 makes it a screen like the others: a monitor's 3D formats and eye swap in Display Settings, the person's choice kept per device, "Throw to" in the window menu.
   KWin gives the protocol to this program through `org.sparky.throw.desktop` (`X-KDE-Wayland-Interfaces`, its `Exec` the daemon's installed path).
4. **The stream:** KPipeWire's encoder on the screen's PipeWire node in the codec the device takes (the table's pick: the first one in its row this computer encodes; or the person's choice on the device's page), in the container that follows the codec (Matroska for H.264, fragmented MP4 for HEVC, WebM for VP8 and VP9), on a small HTTP server, a random path per Throw.
   VP9 is not offered yet: KPipeWire 6.7.4's VP9 encoder gives no picture for a live screen (libvpx's 25 frames of lag, which upstream KPipeWire sets to 0), and a VP9 choice is refused with that reason; AV1 waits for an AV1 encoder in KPipeWire.
   A device that connects gets the current group of pictures at once, then the live packets, so a still screen shows too.
   The server listens on this computer's address that faces the device and answers that device only; a connection that sends no request within 5 seconds is closed.
   The picture and the sound travel unencrypted between this computer and the device, as the device's own player fetches them.
5. **The sound:** a PipeWire sink named "Throw: <device>" exists while the Throw runs; the person chooses it as any output, and what plays into it travels in the same stream. Its format is a choice on the device's page: by default the best stereo sound the stream carries that has not failed on that device (24-bit PCM, lossless, in Matroska; FLAC in MP4; Opus in WebM, which carries Opus or Vorbis only), or PCM 16 bit, FLAC, Opus, AAC, Vorbis, MP3, Dolby Digital or Dolby Digital Plus 5.1 (a stereo source then plays on the front speakers; nothing is upmixed). What a device played, or did not start playing, is kept for it by its identity. A speaker or a group gets a Throw of the sound alone (FLAC in Ogg).
   The picture keeps coming on a still screen: KPipeWire encodes the last frame again at the mode's rate, as a receiver's player waits for the next picture of a live stream.
6. **The channel:** CASTv2 over TLS on the device's port, with no device authentication asked (as pychromecast and GNOME Network Displays send); `LAUNCH` of the Default Media Receiver (`CC1AD845`), `LOAD` of the stream as `LIVE`.
   The heartbeat is answered and watched: three missed PONGs and the device is gone, which is said.
   A Throw the device does not play within 60 seconds is ended and said with what the device reported; every message of the channel is in the debug log (`QT_LOGGING_RULES=org.sparky.throw.debug=true`), the stream's token taken out.
   The device plays once its time has run past a second: a real Chromecast says PLAYING at its time 0 and then buffers there with some sounds.
   `sparky-stereo-throw status ID` gives the times a person lives with (milliseconds since the epoch): `loadAt`, `firstPlayingAt`, `statusAt` (the device's last status) and `readerZeroAt` (the stream's time 0 for the device, on this computer's clock); at `statusAt` the device is `(statusAt - readerZeroAt) / 1000 - currentTime` seconds behind the screen.
7. **Saying what happened:** a running Throw's events through KNotification (`sparkystereothrow.notifyrc`).
   Every failure is kept in the edition's problems engine under `throw:<id>` until a Throw to that device works again, in the person's language.

## What a device lets the PC set

Without the person's Google account: what it says about itself (`/setup/eureka_info?params=device_info,name` and `build_info` on HTTPS 8443, then HTTP 8008, as pychromecast reads it), its receiver's status, and its volume and mute (`SET_VOLUME` on the receiver namespace).
Everything else the Google Home app changes (name, time zone and language, Wi-Fi, restart and reset, ambient screen, guest mode, speaker groups) needs the device's local key (`cast-local-authorization-token`), which only the Home app's own sign-in obtains.
KDE's Online Accounts Google account does not give it yet (row 81's study; skill `stereo-serving`, the Throw reference).

## The words

`po/tools/strings.py` is the one source of every sentence: its context, the English and the nine translations.
- **A sentence enters the table when it enters the code**, in English with `{}` for its translations; then `po/tools/make-po.py` writes the catalogues, which are never edited by hand.
- **The build holds this** (`debian/rules`). `check-sources.py` stops it at a sentence the code shows and the table lacks, at a translation call it cannot read, does not know or that reads another catalogue, at plain words of two or more outside such a call (one word only in the places it knows), at a file it cannot read or does not know, and at a sentence of the table that nothing shows; each is named with its file, and its line where it has one.
  `check-po.py` stops it at a lost or changed `%N`, the name "Throw" translated away (the word alone: "Throws the desktop" is the verb) and a wrong number of plural forms; `make-po.py --check` at a catalogue, or a translated key of the three files below, that is not the table's, and at a key of those files it does not know: a new one goes into the table when a person reads it, else into its list of keys a program reads.
  It reads those keys as their readers do (a JSON parser; the Desktop Entry rules, where spaces around "=" are part of neither side), and stops at a key given twice, at a carriage return inside a line, at a byte-order mark and at a byte that is not UTF-8.
- **Nothing takes the language from the person.** `check-sources.py` stops at a call, in C++ or QML, that sets or unsets LANG, LANGUAGE, a variable LC_... or XDG_DATA_DIRS, sets the locale, Qt's default locale or Qt's own language, at such a function named without a call, at a write to `environ`, at a line of a unit, a D-Bus service file or a desktop entry that does it for the program it starts, and at a script or a file of variables in `debian` that does; its header says which and why, and which it does not see.
  It stops the forms that `tests/words-forms.py` plants; the forms it is known to pass are a list in its header, and a form nobody planted may pass.
- **A literal that is no sentence** (a protocol's word, a state a script reads) gets a line in `po/tools/not-sentences.txt`: the literal, its file, the reason.
- **Translations still owed do not stop the build.** Its last line says them, "LANGUAGES: N sentences owed in M languages" or "LANGUAGES: complete", and `sparky-stereo-throw_VERSION.languages.json` beside the packages names them; the `.buildinfo` and the `.changes` list that file.
- **Three files carry translated keys of their own:** the notifications' names (`data/sparkystereothrow.notifyrc`), the desktop file and the page's name, description and keywords (`kcm/kcm_sparkystereo_throw.json`). Their texts are in the table too (`FILES`), and `make-po.py` writes the keys.
- **A translation equal to its English counts as owed**, unless `SAME` in the table names the sentence, the languages and the reason (a name, a codec).
- **The translators' page** and its two lists are made by `po/tools/make-input.py RECIPE_DIR OUT_DIR BUILD_COMMIT`, from the table, the code, `sentences.py` (what the code does not say by itself), `codes.py`, `pointers.py` and the installed catalogues.
  It replaces all three files or none (`together.py`): a missing name, a link or a folder in a file's place, a full disk, a failed rename or a signal leaves the three as they were, with nothing beside them; only what no program can catch (SIGKILL, a power cut) can end it between two renames.
  It then leaves a folder `.together-...` with the old files beside them; the next run names it, says what it holds and goes on.
  It needs a clone of this repository (`codes.py` reads the translations of 0.4.8 from its history) and the desktop's catalogues in `/usr/share/locale`; it says so where they are missing.

## Proofs

- `tests/castmessage-check.py`: the hand-written CastMessage against pychromecast's generated module, both ways, and chunked messages written from openscreen's `cast_channel.proto` (run by `dh_auto_test`).
- `tests/words-check.sh`: every sentence the code shows is in the table, the table has no fault, the catalogues are what the table gives, and each check fails on a copy made bad; translations still owed are said, never a fault.
  One step, `tests/words-forms.py`, plants the known forms of a text in the code, one at a time, and expects the stop that names it, or no stop for the forms the header lists as known to pass; whoever finds a new form plants it there first.
- `tests/page-maker.py`: the page-maker stopped in each way, its three files byte for byte old or byte for byte new, nothing beside them; `--writing-alone` leaves out the stops that need the installed catalogues.
- `tests/loopback/`: a whole session in a container with no network: Avahi on a dummy interface announcing software Cast devices (`tests/fake-cast-device.py`), a headless Stereo KWin +stereo3d66, the daemon.
  Its rows: discovery, the stream as the device fetched it (ffprobe), the pair on the thrown screen, the failures, the unknown model, the read side and the volume, and the page in System Settings.
  Part D's rows: a software device whose player is Chromium in a media element, the picture that keeps coming, the sound by the table and by choice, a device that says PLAYING once and then buffers, the words in another language, and a client of KPipeWire that did not ask for a constant rate (Spectacle, where the rig image has it); `THROW_ROWS=cost` runs the still screen's cost alone.

## Licence

GPL-2.0-or-later (Daniel, 2026-10-14), matching KRdp.
GNOME Network Displays (GPL-3.0-or-later) was read, never copied.
