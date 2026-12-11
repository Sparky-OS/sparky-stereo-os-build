# Plasma leave-screen recovery actions

Rebuild Debian testing's plasma-workspace 4:6.7.4-2 with two actions in the
Ctrl+Alt+Esc leave screen. Task manager launches KDE System Monitor through
KDE's application launcher. Close a frozen window dismisses the greeter and
uses KWin's existing interactive window selection. Power and session actions
are retained. New text uses KDE's translation mechanism.

The patch is from the owning v6.7.4 clone, branch
`partner/kde-desktop-defaults`, commit `398f332ed4`. KDE's package, components
and greeter own the interface; no separate helper is added to the desktop.

Run `build-stereo3d2-from-debian.sh` inside a freshly updated Debian testing container, as the
invoking user. Set `OUT` to the pending package directory and `BUILD_ROOT` to
scratch. Debian's control, rules and existing patches are retained. It builds
source archives and all binaries at `4:6.7.4-2+stereo3d2`. Its nocheck profile
remains separate from kde-ci-local and the frozen-client integration checks.
Apply the edition's existing provenance helper before staging binaries.

The second patch is Nicolas Fella's exact three-line Qt QML linkage fix from
Plasma/6.7, upstream aa326ad917ab59a84f47ca60d3a319acb07b0019. The bare tag
fails to find qqml.h with current KDE CI Frameworks. This fix is identical in
the CI comparison branch and the recovery-action branch (a2b6d4fc62).

The lane uses an owned Debian filesystem and fakeroot for package-manager
identity while the kernel UID remains 1000. Services are blocked by
policy-rc.d. No package is installed on the host.

The edition's look package separately supplies Ctrl+Shift+Esc through a desktop
entry in KDE's supported global-shortcut directory. It retains the upstream
shortcut and the daemon's user override. No application menu entry is added.

The third patch is Tobias Fella's exact QFileInfo include from upstream
08383f4b1df0451480ec68ccf78713bc56507ad4 (bug 526210). The Qt 6.13 control
fails in unchanged iconsmodel.cpp without this include. It is shared by
the control and recovery branches.

## 4:6.7.4-2+stereo3d3 (ORDER 291)

`build.sh WORK PREVIOUS_DIR SOURCE_DIR` builds 4:6.7.4-2+stereo3d3+lc1 through Lean Code, as the kwin recipe does:
the plain +stereo3d2 source (`sparky-os/repo/plain-from-lc.py --no-build-depends --edition-entry` on the published
+stereo3d2+lc1 source, whose single changelog entry also lists the edition's changes) plus `patches/s3-*`, then the
link and start gate against the published +stereo3d2+lc1 builds. The three patches above are in that source already.

`patches/s3-0001` is invent danielcamposramos/plasma-workspace `lock-wallpaper-below-291` (on v6.7.4): the image
wallpaper's TransientImage reads its image again when its texture is released, so that it shows in a new window (the
lock screen moves its wallpaper into a window of its own below the prompt). Test: `testtransientimage`.

## 4:6.7.4-2+stereo3d6 (ORDER 359)

Ctrl+Alt+Esc opens the logout screen; the look package makes Ctrl+Alt+Del open System Monitor.
Ctrl+Esc and Ctrl+Shift+Esc continue to open System Monitor, and Meta+Ctrl+Esc keeps KWin’s Kill Window action.
The default belongs to startkde/session-shortcuts/main.cpp, which registers the existing ksmserver/Log Out action with KGlobalAccel.
Saved assignments win, and System Settings’ Reset to defaults restores the edition’s assignment.
The patch is committed in the edition’s plasma-workspace fork on order359-time-shortcuts.

## 4:6.7.4-2+stereo3d15 (rows 679 and 680)

`build-launchers.sh WORK PREDECESSOR SIBLINGS PREVIOUS` builds the successor of the published +stereo3d14+lc1 (row 190)
with the two patches of `overlay-stereo3d15`, from the edition's plasma-workspace fork, branch `order679` on v6.7.4:

- `launchers-of-missing-programs.patch`: the task manager hides a pinned launcher whose program is not installed (its
  `applications:` entry is in no menu, or its desktop file is gone), where Plasma showed the "unknown" icon; the launcher
  stays in the list and shows again in its place when the program is installed (a KSycoca change refilters the model).
  KDE's bug 438611 asks for this and is open; upstream's master keeps showing such a launcher with fallback data
  (1a9cf89a). Kicker's favourites already leave an uninstalled program out (plasma-desktop !6586). Test:
  `tasksmodeltest` (`test_hideLaunchersOfMissingPrograms`), built by `test-job-launchers.sh` from the same tree at the
  end of the job, since Debian builds with `BUILD_TESTING=OFF`; it runs on Xvfb with openbox, because on Qt's offscreen
  platform no launcher row reaches the model and without a window manager upstream's `test_moveBug444816` fails on the
  original model too. `test-launchers.sh WORK` runs the tests alone on a finished WORK.
- `browser-default-stereo-browser.patch`: the Default Applications page's Defaults selects sparky-stereo-browser.desktop,
  the browser sparky-stereo-look's /etc/xdg/kde-mimeapps.list names, where it selected Falkon when Falkon was installed.

No new string and no new exported symbol. SIBLINGS holds the edition packages apt takes from our repository when Debian's
come first (Qt, KDE Frameworks, KWin, the screensavers and their family).

## A desktop Plasma creates (row 677, continuations 3 and 4)

`LATER_VERSION=V LATER_PREDECESSOR=DSC LATER_PREDECESSOR_SHA256=SUM build-later-desktops.sh WORK PREDECESSOR SIBLINGS
PREVIOUS` builds V+lc1 on the source closure in PREDECESSOR (DSC, checked against SUM), adding
`overlay-later-desktops/later-desktops-wallpaper-type.patch` after its series. PREVIOUS holds the predecessor's binaries
for the link gate; SIBLINGS may be empty. Continuation 3 measured the first form of the patch as +stereo3d15 on the
published +stereo3d14 (recipe 98ada8e3, never shipped: the +stereo3d15 above is lane 679's); continuation 4 builds the
second as 4:6.7.4-2+stereo3d16 on lane 679's +stereo3d15, its two patches first, then this one.

The patch makes a desktop Plasma creates (a new account's, a screen connected later, the desktops of a new activity)
take the wallpaper type the global theme names in its defaults, `[Desktop][org.kde.plasma.desktop] WallpaperPlugin`,
where it would otherwise get libplasma's built-in `org.kde.image` (`ContainmentPrivate::defaultWallpaperPlugin`, read in
`Containment::restore`), whatever the account's other desktops are on, and the settings the defaults name for it as its
own `[General]` group (`[Desktop][org.kde.plasma.desktop][General]`, written through its configuration scheme as
Plasma's scripting writes them: sparky-stereo-look names `arrangement=1`). ShellCorona does it on `containmentCreated`
(emitted for a new containment only), on desktops only; a desktop loaded from the configuration and panels are left. A
named type that is not installed is not set: the log says so and the person is told through the problems engine
(`sparky-stereo-look`, key `wallpaper-type-not-installed`, message LOCAL3, cleared once the type is installed);
the engine's library is loaded from `PLASMA_SPARKY_STEREO_PROBLEMS_LIBRARY` (CMake, default the edition's path).
sparky-stereo-look names the type and the settings there, their one place. The source of the patch is the edition's
plasma-workspace tree of row 677 (branch `order677-later-desktops`, on the published +stereo3d14 source with its series
applied); test: shelltest's four `testNewDesktop*` functions (Debian's build does not run the tests).

## A panel whose opacity was never set (row 685, continuation 1)

`PANEL_VERSION=V PANEL_PREDECESSOR=DSC PANEL_PREDECESSOR_SHA256=SUM build-panel-default.sh WORK PREDECESSOR SIBLINGS
PREVIOUS` builds V+lc1 on the source closure in PREDECESSOR (rows 677 and 676's accepted 4:6.7.4-2+stereo3d16), adding
`overlay-panel-default/`'s two patches after its series, as 4:6.7.4-2+stereo3d17:

- `upstream-scripting-setopacitymode.patch`: upstream's 0c85cad8 by Luis Bocanegra (merge request 6938, after the 6.7.4
  base): Plasma's scripting set a panel's opacity through `QWindow::setOpacity` with the mode's number when the panel had a
  window, so a layout's `panel.opacity = "translucent"` set no mode in a running session.
- `panel-opacity-from-look.patch`: a panel whose opacity was never set (one the person adds, one a layout made without
  naming it) takes the global theme's default for panels, `[Desktop][org.kde.plasma.desktop][Panel] Opacity=adaptive|
  opaque|translucent` in its `contents/defaults` (else the shell package's `[Desktop][Panel] Opacity`), read by
  `ShellCorona::defaultPanelOpacity()` beside the wallpaper type above and used by `PanelView::defaultOpacityMode()` and by
  scripting's `panel.opacity` before the panel has a window. A theme that names none keeps Plasma's Adaptive; a value
  that is none of the three is logged and not used; a panel's own value always wins. The edition's looks name
  translucent (sparky-stereo-look and the Kubabbar looks from 20261210.685.2). PanelView writes the default it took into
  the panel's own `panelOpacity` at its first setup, as Plasma does for any default that differs from Adaptive.
