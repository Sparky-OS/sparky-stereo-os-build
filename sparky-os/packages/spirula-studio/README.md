# Spirula Studio

Create a 3D model from photos or video, then inspect it in stereo.
This recipe builds the edition's fork of Harry Chen's Spirula Studio.
The application is GPL-3.0; the optional processing profiles retain their publishers' own terms.

`spirula-studio` installs the Vulkan application, menu entry and shared profile declarations.
`spirula-studio-cuda` adds the same program with CUDA training, selected by its menu action or `--compute-backend=cuda` as the first argument.
Graphics supplies one stable GPU identity for training, structure from motion and inference.
Native patented video is disabled; video decoding and extraction use the edition's external FFmpeg.

Each `spirula-studio-model-*` package selects one processing profile independently.
It contains no weights: installation shows the pinned publisher, byte count, metered notice and verbatim terms before downloading anything.
A required licence answer starts at No.
The program opens the missing profile's AppCenter installation page rather than fetching on first use.
Removal keeps downloaded models; purge removes installer-owned data, preserving files owned by the person and data shared with another profile.
When `sparky-stereo-apt` or Python is gone before the purge, no model file is deleted: the script says where the files stay and how to remove them later (install the package again, then purge it).

Build inside an updated Debian testing container with the edition's signed repository and the house HTTPS apt helper.
Mount the CUDA 13.5 toolkit read-only at `/opt/cuda`, or install NVIDIA's `cuda-nvcc-13-5` and `cuda-cudart-dev-13-5` and point `/opt/cuda` to that toolkit.
The NVIDIA hardware setup already configures the edition's CUDA repository and driver lock; the CUDA runtime remains NVIDIA's separately installed package.
No driver, toolkit, processing model or GPU is needed by the Vulkan runtime package itself.
The pinned Slang compiler is a build tool downloaded into disposable `slang/`, excluded from both source and runtime payloads.
GLFW, Dear ImGui and the CJK fonts are declared source components with their original notices.

Set `SPIRULA_SOURCE` to the clean, committed fork checkout, `OUT` to an owned output directory, and run `build-container.sh` with the prepared image, public archive configuration and disposable gate path set as its required variables describe.
Pass read-only Docker mounts for that configuration, its public keyrings, the signed local repository, CUDA SDK and any explicit sibling archives; all paths in the configuration must be visible inside the container.
The wrapper initializes the host build facts through `build-provenance.sh`; `build.sh` refuses missing provenance or a missing archive-backed gate.
A complete build is capped at four compiler jobs.
Pinned source components and fonts are fetched from their publishers when no verified local cache is present.
It composes a `3.0 (quilt)` source from upstream b8e15cb8 and the edition patch, retains the native Lean Code source-consumer plan, and uses ordinary debhelper with the qualified payload and link/start gates.
The generated `.dsc`, `.buildinfo` and `.changes` retain the build identity and checksums.
Run the source checks before the build projection, backend parity on both GPUs, and the installed-package stereo rig against the accepted compositor and Mesa cohort.

The application belongs on Graphics/Editors and Stereo players, editors and tools in AppCenter.
The accepted role mapping is designer and creator, as Suggests; this recipe changes neither role list.

For a packaging-only successor, set SPIRULA_REPACK_FROM to the qualified predecessor directory named by debian/repack-predecessor.json.
The recipe verifies its source and build record, carries its source-consumer preserve plan and copies the declared original components without downloading them.
Both composition paths normalize the source tree with SOURCE_DATE_EPOCH immediately before dpkg-source -b.
The reuse path checks all predecessor archive hashes and unchanged native inputs, then restores authored payloads through HR and repeats the normal payload and link/start gates.
The build record retains the new recipe identity and the compiled predecessor identity; reuse never invokes a native compiler.
The original font component retains its pinned mode 0664 regardless of cache modes or umask; extracted build inputs use mode 0644.
The reuse guard still requires every extracted native input byte and mode to match exactly; no mode exception is needed or allowed.

The +stereo3d6 cache correction builds fork commit 27fbbcff over accepted d5c4ac86.
Every depth-limits notification invalidates the rendered pair, including when the normalized values stay equal after a screen change.
The camera fit, settings, messages and dependencies are unchanged.

Set `SPIRULA_DUCK` to the path of `debian/duck.tar.xz` extracted from the edition source package.
The composer checks its SHA-256 before including it.
The source set, trained PLY and saved opening view are CC0 data by Daniel Campos Ramos.
Rebuilding uses the same export without training or contacting a scene host.
Set `SPIRULA_ORIG` to a directory containing the three original component archives to reuse the verified fonts, GLFW and ImGui.

Choose Open an example on Home or in the File menu to view the duck or prepare a new writable copy of its training data in the home folder.
Stereo APTus downloads the optional La Sarraz scene by [mini99](https://huggingface.co/datasets/mini99/Gaussian-Splat) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)) unchanged on request.
The chooser reads the credit, licence, size, location and checksum from the installed Stereo APTus download record.

The +stereo3d9 build carries the scanning guide, "How to capture a scene for Spirula Studio", in ten languages (en, pl, pt-BR, fr, de, es, ja, ko, zh-CN, zh-TW); +stereo3d10 says every way it can fail to open; +stereo3d11 adds its ten drawings and seven pictures and checks every bolded name against the program; +stereo3d12 shows the stereo picture as one clean view that links to the marked pair and says in every language what this build does; +stereo3d13 writes out in the English page each step that was only implied and brings the nine translations in step; +stereo3d14 corrects lines of the nine translations; +stereo3d15 says "copied to the clipboard" only for a copy that holds. +stereo3d16 changes only the removal scripts.
From +stereo3d13 the settings file marks "Enable 3D" as the person's choice (`stereo_enabled_chosen=1`, written at every save): the versions before +stereo3d12 wrote their own "off" at every save, the one at exit among them, so an "off" without the mark becomes on at the first start, once.
`debian/guide/` holds the ten Markdown files unchanged, the figures (`graphics/`, `pictures/`), their captions and alternative texts in ten languages (`captions.json`, `pictures.json`), the bolded phrases that are no control (`bold-phrases.json`), the controls each figure's texts name (`figure-controls.json`), `SOURCES.md` (where each comes from) and `SHA256SUMS`.
`debian/guide.py render` makes one page per language with `python3-markdown-it` and copies the figures once, for all ten (no script, font or address to load; light and dark by the desktop's setting).
It cuts the stereo picture's left view (`07-result-in-3d-left-view.png`) from the marked pair, shows that in the page and links it to the pair, which is installed unchanged; it stops on a pair without PNG's `sTER` chunk, of another layout than 1 (left view first, PNG Extensions 1.4.0, section 3.6) or whose width does not hold two views.
`debian/guide.py check` stops the build when:
- a page is missing or empty, loads anything but the guide's own figures, declares another language or lacks the Content-Security-Policy;
- a page names an address other than the four credit links of `debian/guide/allowed-links.txt` (each required by its address, with the names of Andrey Lebrov and Olli Huttunen in their list item);
- a page differs from its Markdown source in headings, list items, links, bold, code or figures, or has bold that does not close;
- a page lacks a figure, its caption or its alternative text, has a text its data file does not hold, or has the figures in another order than the English page; or a figure's file is not beside the pages;
- a page's title is not the label of the program's entry (`src/i18n/catalog/Guide.h` of the fork);
- a bolded name is not one a session in that page's language shows, looked up in every header of the program's catalog (a Polish session shows the edition's Polish forms, and the English interface for the rest);
- a control named in a caption or an alternative text (`figure-controls.json` holds the ones each figure names) is not written as a session in that page's language shows it.

`debian/patches/glfw-keep-newest-serial.patch` changes GLFW, which the program carries: a compositor may send, after the event that gives the window the focus, a modifier event with an older serial; GLFW kept the older one and the compositor refused the next copy.
`debian/profile_templates.py` writes each model's licence question: a licence that debconf cannot hand to KDE's front end in one write of 8192 bytes becomes the notes `licence`, `licence-2` and so on, which `sparky-stereo-apt` (from 20261229.2) asks together with the question.
`python3 -I tests/test-profile-templates.py` checks that no line of a licence is lost and that every part fits.
`debian/removal.py` writes the removal script of the program and of each model package.
Its sentence comes from `messages.json` of `sparky-stereo-apt`, which `compose-source.py` copies into the source as `debian/install-helper-messages.json`; the script chooses the language as that package does.
`python3 -I tests/test-removal.py` runs both scripts without that package, as root in a disposable container, in every language.

The pages are installed under `/usr/share/spirula-studio/guide/` for both backends, because the program opens them at run time.
`python3 -I tests/test-guide.py PATH/TO/Guide.h` proves each rule of the check red.
The build runs the fork's `guide_link_test` (`debian/rules`, `override_dh_auto_test`).
The program's entry (Home and the Help menu), its five failure sentences and the watched opener are in fork commits fab553954, 28df20373 and the one after it.
`/usr/share/doc/spirula-studio/guide` links to the pages, as Debian Policy 12.3 asks for documentation a program reads from elsewhere.
