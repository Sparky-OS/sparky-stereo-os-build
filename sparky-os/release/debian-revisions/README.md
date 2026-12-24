# The edition's sources on a newer Debian revision

Debian publishes a new revision of a package the edition builds. `../follow-debian-revision.py` carries the edition's published source onto it: `debian/` is merged with the old Debian revision as the base, every patch of the edition is applied with no fuzz, and `fates.tsv` says what became of each one.

One folder per source holds `successor.json` and what a person had to resolve:

- `old`, `new`, `edition` and their `_sha256`: the three source packages.
- `version`, `items`: the new version and its changelog entry.
- `patches`: a fate for each patch that does not stay as it is (`replace`, `without`, `drop`), with the reason.
- `debian_patches`: what becomes of a patch of Debian's that the published source had changed or left out.
- `resolved`: a packaging file both sides changed in the same place, resolved by hand.
- `add_patches`: a patch this step needs.

The numbers of `plasma-wayland-protocols` are a promise between programs already installed. Upstream's 1.22 and 1.23 used a capability bit and an event position that the edition's output protocol had published for something else, so the edition's stay and upstream's additions follow them (output device 34, output configuration 32). KWin writes the version it implements, 33, in its own source.
