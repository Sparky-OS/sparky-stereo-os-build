# Kubik translations

[Kubik](https://github.com/dionatansimioni/kubik) by Dionatan Simioni is a tiling style for KDE Plasma 6.
The source is licensed under GPL-3.0-or-later.

## Source

Use the [0.13.5 tag archive](https://codeload.github.com/dionatansimioni/kubik/tar.gz/refs/tags/kubik-v0.13.5) at commit `e6a407e590b294770ff84b267e6841813e46b0df`.
Its SHA-256 is `d1e5b4ae339a9ff317ea50c17640cc6e08123300480a4c4ebfc0fa7c93214022`.
The installer archive on the release page contains generated files.
The tag archive includes the TypeScript sources and the manager's CMake project.

## Translation patch

Apply `patches/0001-translate-kubik.patch` with `patch --fuzz=0 -p1` at the source root.
The patch adds Polish, French, German, Spanish, Japanese, Korean, Simplified Chinese and Traditional Chinese to the tray catalogues, plugin metadata and desktop entry.
It builds on the Google partner's translations for 0.13.4 and the terminology of KDE's translation teams.
The heading “Tile windows on these screens” now covers every window on the selected screens.
The release keeps the old `AllDesktopsOff` setting readable while the tray writes `ScreensOff`.

## Source checks

In an isolated build environment with the locked Node dependencies already available, run these commands from the source root.

```sh
set -eu
cd kubik
mkdir -p tray/contents/code
npm run typecheck
npm test
npm run build
for po in tray/po/*.po; do
    lang=${po##*/}
    dest=tray/contents/locale/${lang%.po}/LC_MESSAGES
    msgfmt --check --check-format -o /dev/null "$po"
    node tools/msgfmt.mjs "$po" "$dest/plasma_applet_io.github.dionatansimioni.kubik.mo"
done
```

Expect 58 messages per catalogue in this release.
Check the nine compiled files before archiving the widget.
The upstream build command compiles only Brazilian Portuguese.
English comes from the source.
The manager's `src/manager/logic.ts` and the shortcut labels in `src/kwin/keys.ts` have separate language tables outside this patch.

## Manager and shortcut translations

Apply `patches/0002-translate-manager-shortcuts.patch` the same way as the first patch.
Run `node /path/to/check-texts.cjs` in the directory containing `src/manager` with Debian's esbuild on PATH.
The check loads the compiled tables, formats all 38 manager messages and checks 19 shortcut labels for each language.
It compares the action names and key sequences with the originals so translations cannot change the stored bindings.

## Build the edition package

Prepare the signed edition archive and the runtime dependency closure before disconnecting the builder.
Use a file URI in `SPARKY_LC_ARCHIVE_CONFIG`, list the authenticated local dependency archives in `SPARKY_LC_SIBLINGS_FILE` and give the link gate a writable `SPARKY_LC_SCRATCH` outside the empty build directory.
Supply the recipe date and image identity with `repo/build-provenance.sh`.
Install the build dependencies in debian/control plus devscripts, bubblewrap, python3-yaml and node-acorn in the builder.
Run `bash build.sh /path/to/tag.tar.gz /path/to/empty` without network access.
The source package carries all three patches. Its binary build typechecks the application sources with Debian TypeScript, bundles them with Debian esbuild and compiles every tray catalogue with gettext.
The manager links the edition Qt. CMake suppresses the AppImage search path.

Open Kubik in the applications menu to choose the tiling style for the current account.
The tray follows the session service. Its tiling control and Meta+Y pause the layout.
The manager turns the whole style off and restores the previous shortcut assignments.
On activation the account stores an undo job in its XDG state directory and an autostart entry.
The job also handles removal during a session or at the next Plasma login, then removes itself.
