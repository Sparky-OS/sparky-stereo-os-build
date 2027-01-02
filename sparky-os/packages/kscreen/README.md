# kscreen (Display Settings) recipe

Display Settings (`kcm_kscreen`) is KDE's page; the edition adds the 3D modes, the stereo pair, depth, timing, glasses, the eye swap and the extra menus.

## Where the added strings' translations live

- **The code half** is in `patches/` (`stereo-and-anaglyph-resolution.patch`, `s9-*`, `s11-*`, `s12-*`, and the published source's own series).
- **The eight-language translations of the 3D strings are not in this repository.** They live only in the published source package, in `debian/patches/`: `kscreen-stereo.po.patch` (56 strings in pl, pt_BR, fr, de, ja, ko, zh_CN, zh_TW), `kscreen-glasses.po.patch`, `kscreen-swap-eyes.po.patch`, `kscreen-pair-labels.po.patch`, `kscreen-arrangement-view.po.patch`, `kscreen-dp-frame-sequential.po.patch` and `kscreen-wdisplays-menus.po.patch`. `sparky-os/translations/` still holds the last three (with Spanish added), but not the first four; commit 2120e503b retired them from the tree because stereo3d8 carried them.
- **Every successor must carry them.** A successor is made from the published source (`prepare-source-NN.sh` with `lc-successor.py --in-place --overlay`), and the overlay's `patches/series` is the whole new series: it must name each of those `.po.patch` files, as `overlay-stereo3d13/patches/series` does (line 3 and the three after `s9-0006`). Dropping a line from the series drops that language's strings from the next package with no error.
- **Spanish** is `sparky-os/translations/kscreen-spanish-display-settings.po.patch` (100 strings), copied byte for byte into `overlay-stereo3d14/patches/` and named last in its series. Its 37 strings from `arrangement-view`, `dp-frame-sequential` and `wdisplays-menus` also stand as Spanish hunks in the tree copies of those patches: a build that applies the tree copies instead of the published ones must drop those 37 from this file, or the catalogue gets each twice (msgfmt refuses the duplicate).

## The check

`python3 -I sparky-os/tests/translations-shipped.py --only kscreen-spanish-display-settings.po.patch STAGE` fails on any added string the built package's `.mo` lacks. To see what a built package answers in a language, read `usr/share/locale/LL/LC_MESSAGES/kcm_kscreen.mo` with Python's `gettext.GNUTranslations` (see skills `edition-packaging`, adding-a-required-language).

## Automatic and the transmission resolution (+stereo3d17)

`prepare-source-17.sh PUBLISHED_16_DIR OUT TOOLKIT` takes the published +16 closure and adds `overlay-stereo3d17/`: the page of a screen the compositor can choose a mode for has Automatic first in its resolution list (the default; any other resolution ends it), and a screen sent over a link has a Transmission resolution beside it (Automatic, or the panel's size at 1, 3/4, 2/3, 1/2 and 1/3, never above the panel), translated in the ten languages by `kscreen-transmission-resolution.po.patch`.
It Build-Depends on and depends on libkscreen +stereo3d13 and checks `HAVE_KSCREEN_TRANSMISSION_SIZE` at configure time; `build-17.sh` takes libkscreen +13 and the protocol +15 as EXTRA.

## A phone's or headset's labels (+stereo3d18)

`prepare-source-18.sh STAGED_17_DIR OUT TOOLKIT` takes the staged +17 closure and adds `overlay-stereo3d18/`: on the page of a screen the compositor chooses a mode for, a resolution whose modes put two eyes side by side reads "3840 × 1080 (1920 × 1080 per eye)", as the transmission resolution does, and a size with a plain mode as well reads "1920 × 1080 (16:9, in 3D 960 × 1080 per eye)"; its split-eye refresh entry reads "60.00 Hz (3D side by side, one eye on each half of the screen)" instead of asking to turn the display's 3D on by hand.
An ordinary screen keeps its labels (test `headsetlabels`); the two new strings are translated by `kscreen-headset-labels.po.patch`.
`build-18.sh` takes the staged +17 binaries as PREVIOUS and libkscreen +13 and the protocol +15 as EXTRA.

## Color intensity beside Brightness, and KWin's sRGB setting beside the color profile (+stereo3d19)

`prepare-source-19.sh PUBLISHED_18_DIR OUT TOOLKIT` takes the published +18 closure (round r1208a's pool) and adds `overlay-stereo3d19/`: every screen with libkscreen's `ColorIntensity` capability (the compositor applies it; KWin +stereo3d78 on every DRM output it draws with OpenGL) gets a Color intensity row below Brightness, a slider from 0 to 200 % in steps of 10 and a spin box in steps of 5, 100 % the picture as it is, with a tooltip that names the graphics drivers' word, digital vibrance, once.
KWin's own setting that stretches sRGB content towards the screen's gamut (`sdrGamutWideness`, upstream's "sRGB color intensity") is kept where it does something, beside the color profile, as "Stretch sRGB colors" with a tooltip that says so; only one control is called intensity.
The value is saved with the configuration and, like the sRGB setting, needs no revert countdown. `HAVE_KSCREEN_COLOR_INTENSITY` is checked at configure time and grepped by `debian/rules`; the source Build-Depends on libkscreen-dev +stereo3d14 and kscreen Depends on libkf6screen8 +stereo3d14.
The five new strings are translated in nine languages by `kscreen-colour-intensity.po.patch`; the row's label is KDE's own word for "sRGB color intensity" in each catalogue without "sRGB".
`build-19.sh` takes the published +18 binaries as PREVIOUS and libkscreen +14 and the protocol +16 as EXTRA, libkscreen +14 also in the siblings list.

## A change that was not applied is said (+stereo3d20)

`prepare-source-20.sh PUBLISHED_19_DIR OUT TOOLKIT` takes the published +19 closure and adds `overlay-stereo3d20/`: four programs of this source dropped the result of `KScreen::SetConfigOperation`, and a change the screen service refused looked made.

- The daemon logs `Config not applied: REASON` and raises the desktop's notification; the display widget raises the same one (`Utils::notifyNotApplied()` in `common/`, over `org.freedesktop.Notifications`, each replacing the one before).
- The display switch overlay (Meta+P) comes back with the reason over its buttons; the HDR calibrator shows it and, when it was closing, closes once it was seen.

The reason is libkscreen's own sentence. With libkscreen +stereo3d17 that is what the library or the service refuses; a refusal of the compositor itself comes through the service since libkscreen +stereo3d18. The notification's title is new: `kscreen-not-applied.po.patch` has it in nine languages, each from that catalogue's words for Display Settings' "Couldn't apply display configuration: %1", and the overlay uses that sentence itself.
Display Settings showed the reason already and is unchanged.
It Build-Depends on and depends on libkscreen +stereo3d17; `build-20.sh` takes the published +19 binaries as PREVIOUS and libkscreen +17 as EXTRA, also in the siblings list.

## The overlay waits for the answer (+stereo3d21)

`prepare-source-21.sh DIR_OF_20 OUT TOOLKIT` takes the +20 closure and adds `overlay-stereo3d21/`.

- The display switch overlay ends a minute after it was shown. That minute stops at a choice and starts again after a refusal, so a choice whose answer comes late is still told.
- When the overlay cannot read the screens, the desktop's notification says why, to the person who pressed the key. The daemon's failed first reading is a warning in the journal, since nobody acted.
- `clean-texts-21.py` takes request numbers and quoted requests out of thirteen patches and the older changelog entries; it stops when one is left or when the number of files is another.

It Build-Depends on and depends on libkscreen +stereo3d18, whose service reports what the compositor refuses and whose sentences are in nine catalogues.
`build-21.sh` takes the published +19 binaries as PREVIOUS and libkscreen +18 as EXTRA, also in the siblings list.

## A restarted compositor is said (+stereo3d22)

`prepare-source-22.sh DIR_OF_21 OUT TOOLKIT` takes the +21 closure. No code changes: with libkscreen +stereo3d19, which it Build-Depends on and depends on, a choice the compositor did not answer before it restarted ends with a reason, and the overlay shows it as it shows every refusal. One patch header names its author without an address.

Limits:

- The overlay keeps the reading it started with. After a screen is unplugged, or after the compositor restarted, each choice is refused with `There is no screen with the id ...` until the overlay is closed.
- The HDR calibrator ends with a fault of its own when the compositor restarts, with a change out or without: `hdrcalibrator/hdrhelper.cpp` destroys the colour manager that Qt's extension template destroys too. The published build does the same.
- Display Settings waits for its change in a loop of its own, inside the click. When the compositor restarts Qt has removed the mouse that the click came from, and the window mostly ends with a fault in Qt when the loop returns; opened in System Settings, System Settings ends with it. Of the two runs seen where the window lived on, one read the screens again and worked, and one stayed greyed without a word. Before, the window stayed and took no click, its own close button included.
- The display widget's page disables its buttons without a reason when its first reading fails.

`build-22.sh` takes the published +19 binaries as PREVIOUS and libkscreen +19 as EXTRA, also in the siblings list.
