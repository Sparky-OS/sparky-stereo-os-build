# Plasma runner currency refresh

Rebuild Debian testing's kdeplasma-addons 4:6.7.4-1 with currency updates triggered
by a currency conversion query. The edition keeps the converter enabled.

The patch comes from the KDE v6.7.4 source clone, branch
`partner/kde-desktop-defaults`, commits `09021da` and `b7585f0`.
It changes the owning converter runner and adds its network regression test.
The upstream URL, currency parsing, conversion library and translations stay
with KDE. Current queries receive results after the rates arrive; an obsolete
query receives no late results.

Run `build.sh` inside a freshly updated Debian testing build container, with
`OUT` set to a pending package directory and `BUILD_ROOT` to disposable scratch.
Debian's rules and existing patches are retained. The package version is
`4:6.7.4-1+stereo3d1`. Debian tests are excluded by its nocheck profile; the KDE
runner tests and kde-ci-local run separately before handback.

The build produces the source package and all Debian binary packages, including
`plasma-runners-addons` and its exactly versioned `kdeplasma-addons-data` dependency.
Apply the edition's existing `sparky-os/repo/provenance.sh` before staging the
binary packages to record Daniel and Debian's original maintainer.

The lane exports a clean Debian base filesystem and extracts it as the invoking
user. Its imported Docker image has files writable by that user. Fakeroot
supplies the package manager's expected identity while the actual kernel UID
stays 1000. APT updates testing before installing build dependencies. The
package build and tests run as that user; no host packages are installed.

## Weather cohort build

Run `build-weather.sh WORK INPUT PREVIOUS ARCHIVE PUBLISHED` from a clean recipe commit.
Set `IMAGE` to the amd64 builder with the frozen build dependencies installed.
`WORK` is a new directory.
`INPUT` holds the pinned source descriptor and its files, the stereo-layer clone, or the generated `icons/` tree, according to the source being built.
For stereo-layer, `LAYER_REVISION` names the full source commit that is exported.
`PREVIOUS` holds the published predecessor binaries and `PUBLISHED` is the read-only edition tree.
`ARCHIVE` contains the signed snapshot configuration and package bytes for the link gate.
Set `PUBLISHED_SIBLINGS` to a list of baseline package files as seen below /round.
Set `SIBLINGS_DIR` to the local sibling packages grouped in directories named after their sources.
For the weather applet build, the isolated currency test needs iproute2 in the builder or its Debian archives in `IP_FIXTURE_DIR`.
The build records the committed recipe and leaves the descriptor, source files, binary packages, changes, buildinfo and build record in `WORK`.

## The place from this computer's location (queue row 769, +stereo3d5)

On the published `4:6.7.4-1+stereo3d3+lc1`, which already carries the icon patches, the cohort build adds, after them:

- `weather-invalid-forecast-c1f8b62c.patch`: upstream's commit c1f8b62c by Bohdan Onofriichuk (merge request 1124, in Plasma 6.8.0): a BBC answer that is not a forecast gives no forecast instead of an empty one.
- `weather-failed-forecast-timeout.patch`: a failed forecast keeps ForecastControl's Timeout status, so "Unable to retrieve weather information" is said instead of an empty view (ours; upstream master has the same lines).
- `weather-places-near-a-position.patch`: the BBC source takes a geo URI (RFC 5870) as a search for the places nearest to a position, the position rounded to two decimals.
- `weather-place-from-location.patch`: a widget with no place chosen asks GeoClue once, at city accuracy, then the BBC for the nearest place, keeps it, and finds it again only when the person asks ("Detect Again", "Try Again"); a place chosen by hand is never replaced; every call to GeoClue is asynchronous, so a GeoClue that stops answering never holds the shell; every ending is said in the widget; the settings page says what automatic detection sends.
- `sparky-os/translations/kdeplasma-addons-weather-location.po.patch` (made by `weather-location-translations.py SOURCE_TREE OUT`): the 20 new sentences in the nine translated languages; Night Light's two choices with KDE's own translations.

plasma-widgets-addons gains `Recommends: geoclue-2.0` (GeoClue's package also starts its agent in a Plasma session).

+stereo3d4 was staged and never published; +stereo3d5 replaces it with the same base.

The build runs with no network (the currency test refuses a default route), so the link gate reads an offline archive made first:
`IMAGE=BUILDER bash sparky-os/repo/build-weather-offline-archive.sh ARCHIVE PREVIOUS PUBLISHED` (signed indexes and the predecessor's dependencies fetched in a networked container, then the gate run offline on the predecessor round after round, each missing package fetched by the signed index's SHA-256, until it passes).
`build-weather-cohort.sh` refuses an archive whose `sources.json` names an online source when the build has no network.

## Space weather over the place (queue row 857, +stereo3d7)

On the published `4:6.7.4-1+stereo3d5+lc1`, the cohort build adds `weather-aurora-from-space-weather.patch` after row 769's patches.
The widget makes one `SpaceWeather` item of `org.sparky.spaceweather` (package sparky-stereo-spaceweather) from the station's coordinates and the current condition's icon name.
While the item's `replaced` is true, the compact icon takes `iconFor(name)` after the panel's symbolic step, and the expanded view's top icon takes `iconName`.
The aurora replaces any dark clear condition. The Sun's state replaces only `weather-clear` in the Sparky Stereo Real Weather look.
In the panel, `iconFor` keeps the symbolic name with the one-colour panel icon, whose symbolic pair has no states.
The tooltip gains the item's lines.
plasma-widgets-addons depends on sparky-stereo-spaceweather.
+stereo3d6 (the aurora alone) was staged and never published; +stereo3d7 replaces it with the same base.
