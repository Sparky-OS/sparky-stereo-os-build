# Hardware rows for a machine nobody here can reach

The Mesa of this recipe gives AMD cards older than GFX9 the tiled layouts upstream now names for them (merge request 41557). What the
rig proves runs on newer cards, on llvmpipe or on simulated cards; these files read the same things on a real older one, over SSH.

| File | What it does |
|---|---|
| `build-kit-in.sh OUT` | Builds the programs in a container that holds the edition's development packages, `libsystemd-dev` and `ffmpeg`, with this recipe at `/recipe` and `--network none`. `OUT` is then a folder to copy to the machine: nothing is compiled there. |
| `rows.sh [--kwin NODE] [NODE...]` | One row per question, for every card of the machine. Needs an ordinary account that may open `/dev/dri/renderD*`. No desktop session, no mode set, no setting of the account read or written. |
| `journal.sh [ACCOUNT]` | What the last real login wrote: KWin's and the kernel's lines, counted by pattern. |
| `LOOK.md` | Three things for a person in front of the screen. |
| `judge-list.sh`, `judge-covered.sh` | Judge the list of a card against what is expected of it, route by route, and the list as Chromium gets it against the plain one; `rows.sh` calls them. |
| `film.h`, `film.c` | The picture of the film: it names its places as the window's does, in slopes that survive H.264's 4:2:0 and the stretch of a half-width eye. |
| `test-shot.py`, `test-lists.sh`, `test-journal.sh`, `test-rows.sh` | The judges on broken input: a capture of a window and one of the film with tiles exchanged, a wrong pitch, eyes exchanged, half an eye black, flat; a list against each expectation; a made journal per kind of fault; and `rows.sh` itself with stand-ins for the card and the programs (in a container only), each way a run can end. They need no card and do not read the machine's own journal. |

## How to run

Five steps, in this order. `EXPECT` says what layouts a card has to name with the installed build: on cards older than GFX9 (Hainan is GFX6, Carrizo GFX8) that is `linear` with Mesa 26.1 and `tiled` with this one.
The kit goes under `/var/tmp`, because a restart empties `/tmp`.

    scp -r KIT machine:/var/tmp/mesa-rows-kit
    # 1. before: the installed build
    ssh machine 'cd /var/tmp/mesa-rows-kit && sha256sum -c --quiet SHA256SUMS && EXPECT=linear OUT=/var/tmp/rows-before ./rows.sh'
    # 2. upgrade to the build under test; 3. restart; 4. log in once at the machine and do what LOOK.md asks
    # 5. after: the same rows, then what the login wrote
    ssh machine 'cd /var/tmp/mesa-rows-kit && EXPECT=tiled OUT=/var/tmp/rows-after ./rows.sh; ./journal.sh'

A machine with cards of two kinds names each: `EXPECT='renderD128=tiled renderD129=linear'`. A card without an expectation gets `info` in its "modifier lists" row: the list is reported, and the card was not judged.

| Exit status of `rows.sh` | Meaning |
|---|---|
| 0 | Every card had its expectation and no row failed. A browser row may say `not run: none installed`; the last line counts it. |
| 1 | At least one row failed; the last line says how many. |
| 3 | At least one card was not judged, because `EXPECT` does not name it. The last line says how many, and how many rows failed beside that. |
| 100 | The run did not start: a wrong argument, an `EXPECT` for a card this machine or this run does not have, or an `OUT` that holds the rows of an earlier run. |

`journal.sh` prints its lines without the machine's name.
Run the rows before the upgrade too. A row that fails on both builds is the machine's or the row's, and does not speak about this Mesa.
A row that passed before and fails after does.

## What each row's pass means

| Row | Pass |
|---|---|
| KWin | A headless Stereo KWin draws on the card whose screens are connected. When it fails, every row that needs a screen fails with its reason. |
| modifier lists | The card names what `EXPECT` says, read route by route. `tiled`: Vulkan's list and EGL's each name a tiled layout; an absent one fails. The kernel's planes have to name one too where the card has planes; they are read through the card node, which opens for group `video` or for the account logged in at the machine, and without it the row says "the planes were not read". `linear`: Vulkan names linear alone, and EGL names no tiled layout or says that the card shares pictures without modifiers, which is what Mesa 26.1 gives on cards older than GFX9; the planes are the kernel's and are only reported. The full lists are in `NODE-modifiers.txt`. |
| modifier lists as Chromium gets them | The same tool started under the name `chromium`, which Mesa's drirc defaults cover: no layout with bit 31 set, and every other layout as in the plain list. |
| OpenGL window, Vulkan window | A picture in which every pixel names its place reached the screen with at least 99.5 % of its pixels in place: the layout the program wrote is the layout KWin read. "Crossing" rows draw on one card and are shown by the other. |
| GLX pair, EGL pair, Vulkan pair | The same for each eye with its own picture. |
| mpv vulkan, mpv opengl | A marked 3D film shows its own picture in each eye with at least 99.5 % of its pixels in place, and mpv says `Using hardware decoding (vaapi)`: the decoder's pictures are shared with the card that draws, not copied through memory (that would be `vaapi-copy`) and not decoded by the processor. |
| game inside gamescope | An OpenGL game in a nested gamescope reaches the screen whole. |
| Chromium browser | Where a browser of that family is installed: started on this card for 20 s, it keeps one graphics process that holds the card, and its log loses none. It is asked to close, since a browser has no end of its own. |
| ..., its end | Every window and film ends by itself after its capture. 0 passes; a signal fails with its name; a program that is still there after 60 s fails. For gamescope the game's own status counts too. |

## What to do with a failing row

| Rows that fail after the upgrade and passed before | First | Then |
|---|---|---|
| Vulkan window, Vulkan pair, mpv vulkan, gamescope (Vulkan composites it) | `radv_disable_drm_format_modifier_gfx6_8=true ./rows.sh` takes the layouts from radv alone (the lists row then fails, as it should). | Rows pass with it: the layouts are the cause, and the fallback build is the answer. Rows still fail: the cause is elsewhere, and the fallback will not help. |
| OpenGL window, GLX pair, EGL pair, mpv opengl | No switch reaches radeonsi. Compare the two `NODE-modifiers.txt`: tiled layouts named after and none before means the picture travels in a new layout. | The fallback build. |
| Only the "crossing" rows | The bank and pipe layout of one card is not the other's; look at the `.ppm` for shifted squares. | The fallback build. |
| modifier lists, with no layout at all from Vulkan | The driver did not take the card: `vulkaninfo --summary` and the kernel driver in `machine.txt` (`radeon` has no Vulkan). | Not the fallback. |
| mpv rows only, "software" in the reason | The decoder: `vainfo --display drm --device NODE`. | The fallback when the reason names an import, else not. |
| A row's end, its picture right | `coredumpctl info` on the machine: the stack names the library the program died in. Run the row three times on each build before it is called the new build's. | Not the fallback, unless the stack is in the import or the export of a picture. |
| modifier lists as Chromium gets them, or the browser row | The browser's executable name against Mesa's drirc defaults (`/usr/share/drirc.d/00-radv-defaults.conf`, `00-radeonsi-defaults.conf`): a program that is not named there gets the whole list. `radv_hide_modifiers_bit31=true` and `radeonsi_hide_modifiers_bit31=true` in its environment hide the layouts from it. | The fallback build when the browser fails with both set. |
| KWin | `kwin.log`. | Neither, before the log is read. |
| A fault line of `journal.sh`, or one of `LOOK.md` | The time of the line against what was on the screen. | The fallback build when it is an import, an atomic test or a layout of a screen picture. |

The fallback is a second source beside the stage, version `26.3.3-1+stereo3d6~gfx6linear1`: on GFX6 to GFX8 it is closed to the new
layouts everywhere the published build is, on newer cards it is the build under test. `base-26.3.3/gfx6-linear` holds its patches.

## What these rows cannot show

- A browser of the Chromium family, where none is installed. On some of these cards the new layouts have bit 31 set (Hainan by the kernel's bank table, not Carrizo; read, not run), and a Chromium older than 160.0.8182.0 loses its graphics process on such a number. Mesa hides these layouts from the programs its drirc defaults name; a program built on Chromium under another name still gets them. `which-layouts-a-card-names.md` of the skill native-linux has the names.
- Why a program crashed at its end: the row names the signal, and the stack is in the machine's `coredumpctl`.
- A fault that comes and goes: each row runs once. A row that differs between two runs says nothing about the build; count it on both builds in turn.
- The last step, from KWin's picture to the panel: a headless KWin scans nothing out. `journal.sh` reads what a login logged about it and `LOOK.md` asks a person.
- Anything about older cards when run on a newer one: a pass on GFX9 or later proves the rows, not the layouts.
- NVIDIA's own driver: the rows are for Mesa's cards, and the OpenGL route the edition's session sets on an NVIDIA desktop is not set here.
- A crossing on a machine of one card.
