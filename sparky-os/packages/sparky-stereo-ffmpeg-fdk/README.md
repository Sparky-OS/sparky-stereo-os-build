# sparky-stereo-ffmpeg-fdk (retired)

An empty package. The helper of this name compiled the edition's FFmpeg on the person's computer with Fraunhofer's AAC
encoder; since `ffmpeg-dmo` 10:9.1-dmo1+stereo3d19 the packages in the repository have it (`packages/ffmpeg-dmo`,
`media/ffmpeg/stereo3d19`). The upgrade takes away what the helper placed:

| What | Where | When it is removed |
| --- | --- | --- |
| the pin of the local build | `/etc/apt/preferences.d/sparky-stereo-ffmpeg-fdk` | when it has the helper's exact five lines |
| the apt hook | `/etc/apt/apt.conf.d/99sparky-stereo-ffmpeg-fdk` | conffile; an edited copy stays as `.dpkg-bak` |
| the state | `/var/lib/sparky-stereo-ffmpeg-fdk` | `installed`, `consent`, `last-failure`, `last-cleanup-error` and `cleanup-packages`, each when it is a plain file in the form the helper wrote (or empty); `last-build.log`, free text, when it is a plain file; a `pin.XXXXXX` when it is empty or holds the helper's five lines; in `stage`, when it is a real folder, the packages of `ffmpeg-dmo` with a version that ends in `+fdk` and figures only; then the folder if empty |
| the log and the lock | `/var/log/sparky-stereo-ffmpeg-fdk.log`, `/run/sparky-stereo-ffmpeg-fdk.lock` | the log when it is a plain file (free text); the lock when it is a plain, empty file |
| build folders of a stopped build | `/var/tmp/sparky-stereo-ffmpeg-fdk.XXXXXX` | when they hold the helper's `home`, `tmp` and `other`: these and `shim`, `lc` and `entry` whole, as the build's own scratch; beside them `build.log`, `relabel.XXXXXXXX`, the source of `ffmpeg-dmo`, and packages, `.buildinfo`, `.changes` and `.sparky-build.json` named after that source or its packages with a version that ends in `+fdk` and figures only; a folder that goes whole is named in a line |
| kept failures | the records of `sparky-stereo-problems` | after naming the build tools of an unfinished cleanup; a record that cannot be read (no python3, a damaged file) stays, and the upgrade says how to read it and, for a damaged one, how to remove it by hand |

Everything else in those places is the person's: left, and named by its own path in the upgrade's output. A computer with a local build
(`+fdkN`) moves to the repository's FFmpeg at the full-upgrade after this package's own upgrade: apt reads the pins once, when
it plans, so the plan that brings this package still holds the local build.

`tests/retire.sh OLD_DEB NEW_DEB` proves it in a throwaway container started with `--cap-add LINUX_IMMUTABLE`.
