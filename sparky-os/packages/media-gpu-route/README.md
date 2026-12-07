# Shared media GPU routing

Inside Sparky Stereo, this library lets decoder engines follow the display device selected by the graphics stack.
It uses the Vulkan loader order, including Mesa device selection and the compositor's linux-dmabuf feedback.
Explicit driver overrides retain their effect.
GL and Vulkan rendering remain the output engine's responsibility.
This library does not write configuration, choose a monitor mode or change a user's file.

`media_gpu_route_default` reports the first accessible hardware render node without creating a logical GPU device.
`media_gpu_route_decoder` tries GPUs in that order and checks the source codec, profile, depth, chroma and dimensions against VA-API or NVDEC capabilities.
NVDEC queries use a temporary CUDA context on the selected PCI device and restore the previous current context.
Unsupported sources stay in software.
Unavailable capability information is reported as unknown so the calling engine can try its own guarded open; for the GPU chosen for players it is said instead (below).
The optional FFmpeg header adapts `AVCodecParameters` fields to the neutral interface without adding a libavcodec ABI dependency to the library.

Select the decoder before opening it.
Do not change a threaded codec's device from its format callback.
A renderer may still need to download a hardware surface when its import path cannot use that surface directly.
The library does not promise zero copy or that one GPU wins on every machine.

## Copying back is on by default

The order is: hardware decoding whose pictures the renderer uses where they are first, then hardware decoding that copies every picture back to system memory, then software decoding.
Since 0.2.4 copying back is allowed by default on every computer (Daniel, 2026-12-06, when players decoded in software wherever no measured record allowed it: "that's too conservative, huh? ... if a10 can do it, so do any latter hardware"); the person turns it off on the Graphics page, and a machine's record turns it off only where it measured worse than software on that machine.
Copying back is slower than software decoding on some machines: on an AMD A10-9600P (Carrizo) with its 3D television, Life of Pi 3D dropped 427.7 frames a minute through mpv's vaapi-copy, against 13.7 in software (ORDER 234), so that machine's record says `CopyBack=false`.
On Carrizo each copied picture is a blit to a staging copy on the GPU that also composites the desktop, then a read by the CPU.

`media_gpu_route_decoder_frames` takes the caller's frame path.
`MEDIA_GPU_FRAMES_IMPORT` is for a renderer that imports the decoder's surfaces, and gets the capability answer.
`MEDIA_GPU_FRAMES_COPY` is for a caller that copies every picture back (MLT, VLC's copy path), and gets software when copying back is turned off.
`media_gpu_route_decoder` and `media_gpu_route_av` keep their 0.1 signatures and are the copy-back caller's choice.
`media_gpu_route_av_frames` is the FFmpeg adapter with the frame path.

`media_gpu_route_copy_back` says whether copying back is allowed without the person choosing it in the program:
- `MEDIA_GPU_ROUTE_COPY_BACK` (true or false), for one start;
- `CopyBack` in group `[Decoding]` of `sparky-stereo-graphicsrc`: the person's file in `$XDG_CONFIG_HOME` (`~/.config`) over the machine's measured record in `$XDG_CONFIG_DIRS` (`/etc/xdg`), the first system directory being the most important, as KConfig reads them;
- otherwise allowed (0.2.3 and earlier: not allowed).
A program's own choice of a copying decoder (mpv's `auto-copy` or `vaapi-copy`, VLC's and Kdenlive's explicit decoders) stays the person's choice and is never overridden.

## The Graphics page

Where players draw is the person's choice on the Graphics page (`sparky-stereo-graphics`); Automatic there is the GPU measured best on the machine for playback, whatever the power profile.
When `sparky-stereo-gpu-env` is installed and copying back is not turned off, a copy-back caller decodes on the render node it names for players (`--category players --print render-node`), asked again at each choice.
Nothing changes GPU without telling (Daniel, 2026-11-01: "either it works or not and the user must know"):
- A source that GPU cannot decode in hardware is decoded on another GPU that can, and that is said: the page's "Decode on another GPU", on by default. Turned off (`OtherGpu=false` in group `[Decoding]` of `sparky-stereo-graphicsrc`, the person's file over the machine's, or `MEDIA_GPU_ROUTE_OTHER_GPU=false` for one start), such a source is decoded in software, and that is said.
- A page that fails (it says why itself, on the same stderr), answers nothing, or names a GPU this program cannot open, and a GPU whose VA-API or NVDEC driver does not answer, are said, and nothing decodes on another GPU in their place.
- `media_gpu_route_decoder_said` gives the reason in the person's language (the edition's ten, chosen from `LANGUAGE`, `LC_ALL`, `LC_MESSAGES` and `LANG` as gettext does) and returns -2 when the GPU chosen for players cannot be resolved. The 0.2 entry points that MLT and VLC call answer software (0) then, since they take another GPU on -1, and write the reason to stderr.
- A video no GPU of the computer decodes in hardware (its codec, profile, depth or size; no GPU answered "unknown") is said, naming the codec: "No GPU of this computer can decode this AV1 video in hardware, so it is decoded in software." (0.2.6). `media_gpu_route_decoder_told` gives the same answer and text as `media_gpu_route_decoder_said` and tells this case apart (`*no_gpu` 1): it is a fact of the computer, not a choice the person can change, so a player says it once in a session and logs it for every video (the rule of VLC Stereo's notices, Daniel, 2026-11-07: "once per session"; applying it to this sentence is the main session's reading of 2026-12-06); `media-gpu-route-query --decoder` prints `no-gpu` after its software result. A copying caller with copying back turned off asks no GPU and gets no such text.
`media_gpu_route_players` (0.2.4) names the GPU players use (a GPU chosen at launch, else the page's choice, else the graphics stack's first; a page that fails or names a GPU this program cannot open is said, -2): a caller that imports decoded surfaces into a renderer the session started there opens its decoder on that GPU, never on the compositor's (VLC's own VA-API module, whose window system display is the compositor's GPU); `media-gpu-route-query --players` prints it.
A caller that imports decoded surfaces asks the players' GPU first since 0.2.7, as a copying caller does since 0.2.5: its renderer draws on the GPU the session started it on, which is the players' GPU, and the decoder must be on that GPU for the import to work. Another GPU is asked only when the players' GPU cannot decode the source and both Decode on another GPU and copying back are allowed, since that GPU's surfaces reach the renderer as a copy; it is said. Before 0.2.7 such a caller listed the GPUs through Vulkan, which opens every GPU of the machine (Qt Multimedia's players, row 642). With no page and no launch choice, and with `media_gpu_route_default`, the graphics stack's order stays.
`media_gpu_route_gpus` (0.2.7) counts the GPUs of a vendor (0 for all) from sysfs, opening none: Qt Multimedia's FFmpeg plugin asks it at start which kinds of hardware decoder it may offer, instead of creating a device of each kind on its default GPU; `media-gpu-route-query --gpus VENDOR` prints it.
`media_gpu_route_not_started_text` (0.2.8) gives the sentence a player shows when the hardware decoder it was given for a video does not start and the video is decoded in software: "The hardware decoder chosen for this video, on NVIDIA GeForce RTX 3060, did not start, so it is decoded in software." (without a GPU's name when the player has none). It is a failure, not a fact of the computer, so a player says it every time it happens (Daniel, 2026-11-01: "either it works or not and the user must know"); `media-gpu-route-query --not-started [GPU-NAME]` prints it.

`media_gpu_route_said_text` (0.2.9) gives the sentences a player shows where the outcome was not the library's own answer, so that the player keeps no copy of them: the hardware decoder it was given did not start; the players' GPU could not be asked what it decodes, so the video is decoded in software; the player decoded the video on another GPU of its own accord (`media_gpu_route_other_gpu_name` names that GPU as the Graphics page does, read from sysfs); and the hardware decoder would give the video fewer bits per colour than it has, so it is decoded in software to keep its depth ("The hardware decoder on NVIDIA GeForce RTX 3060 would give this video fewer bits per colour than it has, so it is decoded in software to keep its depth."). Each is a failure or a choice, said with each video. Qt Multimedia's FFmpeg plugin shows them, and the library's own answers, on the picture as the sink's subtitle text.

Since 0.2.10 every sentence starts with a capital letter. `MEDIA_GPU_SAID_DEPTH_MAP` says that no hardware decoder of this computer gives the video's depth map (an H.265 depth layer), so it is decoded in software to keep it; it names no GPU and is a fact of the computer.
A -1 answer (a GPU's VA-API or NVDEC driver did not answer what it decodes, or no GPU is listed) names that GPU in the decoder's `gpu`, the players' GPU first, and `media_gpu_route_unanswered_text` gives what a player says when its own hardware attempts then end in software: the players' GPU could not be asked; another GPU's driver did not answer and no other hardware decoder took the video; or, with no GPU named, "No hardware decoder of this computer took this video, so it is decoded in software.", a fact of the computer (its `once` is 1).
Since 0.2.11 a video no hardware profile of a GPU's interface matches (on VA-API, the profiles FFmpeg's VA-API decoder maps in libavcodec/vaapi_decode.c: an MPEG-4 Part 2 Core profile header, MPEG-1, H.264 High 4:2:2 and High 4:4:4, AV1's Professional profile have none, VC-1's Complex profile is asked as Advanced; on NVDEC, a codec or profile tool it does not decode) is answered as a GPU that cannot decode it, with no driver asked, so where no GPU decodes it the fact of the computer is said once, never a driver that did not answer; a video whose profile is not read yet stays unknown; and Decode on another GPU asks the other GPUs from the kernel's list, opening each only when the players' GPU cannot decode the video (the graphics stack's list hid them where the launch environment selects one Vulkan driver).
A GPU chosen at launch (`DRI_PRIME`, `MESA_VK_DEVICE_SELECT`, `VK_LOADER_DRIVERS_SELECT`, an NVIDIA offload) wins over the page, and the page is then not asked; a computer without the page has nothing to ask.
`media_gpu_route_copy_back_off_text` is what a player says when a conversion needs the decoded pictures in memory and copying back is off (mpv's 3D conversion).
`tests/graphics-page.sh` checks this on two real GPUs (with `AV1=1`, a pair where one decodes AV1 and one does not), `tests/page-order.sh` and `tests/unresolved.sh` without any.

`media_gpu_route_vulkan_import` says whether a Vulkan renderer on a GPU can import decoded surfaces: dma-buf memory (`VK_EXT_external_memory_dma_buf`) laid out by DRM format modifiers (`VK_EXT_image_drm_format_modifier`), which libplacebo requires.
Mesa's RADV offers the modifier extension from GFX9 on (`radv_physical_device.c`, `gfx_level >= GFX9`), so GFX6 to GFX8 GPUs such as Carrizo, Stoney, Polaris and Hainan are copy-only for Vulkan renderers.
OpenGL renderers import dma-bufs through `EGL_EXT_image_dma_buf_import`, which needs no modifier.

`media-gpu-route-query --capabilities` lists every GPU with its Vulkan import and the copy-back choice; `--decoder CODEC PROFILE BITS WIDTHxHEIGHT copy|import` prints the choice for a source.
`tests/capabilities.sh` checks both with Mesa's amdgpu drm-shim (Renoir: import present; Stoney and Polaris12: copy-only; no GPU: none) and, with `RENDER=1`, on a real render node.

Build with CMake and the installed Vulkan, DRM, VA-API and nv-codec-headers development packages.
NVIDIA libraries are loaded only for a discovered NVIDIA device.
The edition's matched NVIDIA driver transaction supplies the CUDA and NVDEC runtimes.
Tests in the adjacent `hardware-decode/tests/routing` directory use private container compositors and recorded analytic fixtures.
The existing release packaging and Lean Code pipeline follows the plain source build.
Elsewhere, these integrations can be proposed to the respective projects after their contribution review.
