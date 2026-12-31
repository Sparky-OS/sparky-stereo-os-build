# libunibreak

libunibreak 8.0.1-1+lc1: Debian testing's own source with Lean Code and no patch of ours, for amd64 and i386.

Not for the repository as things stand.
The repository carries libunibreak only for `libunibreak7`, which Debian testing no longer has and the edition's Krita is linked with; Debian's own `libunibreak8`, `libunibreak-dev` and `libunibreak-doc` are the ones a machine takes (`apt/make-only-ours.py` lists them, at priority 400).
This source makes `libunibreak8` and no `libunibreak7`, so a repository that takes it in the old one's place loses two things:

- Krita cannot be newly installed (`Depends: libunibreak7 (>= 5.1) but it is not installable`) until it is rebuilt;
- on a machine with Debian's `libunibreak-dev`, `libunibreak8` is kept back at Debian's build, because the development package asks for exactly its own version and ours stands below Debian's.

The end of the carry is a Krita rebuilt on Debian's `libunibreak8`; then the source leaves the repository with its entries of `make-only-ours.py`.
If the edition is to ship its own `libunibreak8` instead, `libunibreak-dev` and `libunibreak-doc` leave that list first: with them out, the plan upgrades both packages together.
Build: as [glib2.0's](../glib2.0/README.md), with this folder.
