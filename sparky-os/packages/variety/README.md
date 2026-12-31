# variety

Variety 0.9.3-1+stereo3d1+lc1: Debian testing's own source with the edition's slideshow.

- `patches/stereo-wallpapers.patch`: the stereo layout in the metadata, display modes and filters per eye with the pair repacked and marked, MPO kept, the Wikimedia Commons stereo source with its credits, the Stereo Image wallpaper type in the KDE script.
- `patches/edition-slideshow.patch`: the shipped settings, the start at a new account's first login, the metered connection, the notices shown once, what each wallpaper type can show, the word for flat sources (its header has the whole list).
- `translations/variety-stereo-wallpapers-catalogues.patch`, `translations/variety-slideshow-catalogues.patch`: the sentences of the two in the edition's languages.
- `prepare.py`: the autostart entry in `/etc/skel`.

Build: as [glib2.0's](../glib2.0/README.md), with this folder.
The fork's tests come with the patches (`tests/TestWallpaperType.py`, `TestFlatWord.py`, `TestShippedDefaults.py`); Debian's build runs none, so they are run on the unpacked source.
