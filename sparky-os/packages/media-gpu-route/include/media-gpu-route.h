/* Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT */
#ifndef MEDIA_GPU_ROUTE_H
#define MEDIA_GPU_ROUTE_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
struct media_gpu_route {
    uint32_t vendor_id;
    uint32_t device_id;
    uint64_t drm_device;
    char render_node[128];
    char name[256];
};
/* Resolve the loader's display preference, including explicit driver overrides.
 * No logical GPU device is created and no user configuration is written.
 * Return 1 on success, 0 when no suitable hardware device is discoverable. */
int media_gpu_route_default(struct media_gpu_route *route);
enum media_gpu_codec {
    MEDIA_GPU_CODEC_UNKNOWN, MEDIA_GPU_CODEC_H264, MEDIA_GPU_CODEC_HEVC,
    MEDIA_GPU_CODEC_VP8, MEDIA_GPU_CODEC_VP9, MEDIA_GPU_CODEC_AV1,
    MEDIA_GPU_CODEC_MPEG1, MEDIA_GPU_CODEC_MPEG2, MEDIA_GPU_CODEC_MPEG4,
    MEDIA_GPU_CODEC_VC1, MEDIA_GPU_CODEC_MJPEG
};
enum media_gpu_backend { MEDIA_GPU_SOFTWARE, MEDIA_GPU_VAAPI, MEDIA_GPU_CUDA };
struct media_gpu_video {
    enum media_gpu_codec codec;
    int profile;
    int bits;
    int components;
    int log2_chroma_w;
    int log2_chroma_h;
    int rgb;
    int width;
    int height;
};
struct media_gpu_decoder {
    struct media_gpu_route gpu;
    enum media_gpu_backend backend;
    char device[128];
};
/* How the caller's decoded pictures reach the screen. */
enum media_gpu_frames {
    /* Every decoded picture is copied from the GPU back into system memory. */
    MEDIA_GPU_FRAMES_COPY,
    /* The renderer imports the decoder's surfaces directly, without a copy. */
    MEDIA_GPU_FRAMES_IMPORT,
};
/* Whether a hardware path that copies its pictures back may be taken. It is,
 * by default, on every computer (0.2.4); it is not when MEDIA_GPU_ROUTE_COPY_BACK
 * is false, else when CopyBack is false in group [Decoding] of
 * sparky-stereo-graphicsrc: the person's file in $XDG_CONFIG_HOME over the
 * machine's measured record in $XDG_CONFIG_DIRS (/etc/xdg), which turns it off
 * only where copying back measured worse than software decoding on that machine
 * (an AMD A10-9600P drops more frames that way). Return 1 when allowed, 0
 * otherwise. Nothing is written. */
int media_gpu_route_copy_back(void);
/* Prefer the display GPU when it can decode the supplied profile without
 * losing components, chroma or bits, otherwise try the next hardware GPU.
 * A caller whose pictures are copied back gets software (0) when
 * media_gpu_route_copy_back() does not allow it; a caller that imports them gets the
 * capability answer. Return 1 for a driver-supported choice, 0 for software,
 * -1 if capability information is unavailable. Unknown never means supported. */
int media_gpu_route_decoder_frames(const struct media_gpu_video *video, enum media_gpu_frames frames,
                                   struct media_gpu_decoder *decoder);
/* The choice for a caller that copies its pictures back:
 * media_gpu_route_decoder_frames(video, MEDIA_GPU_FRAMES_COPY, decoder). */
int media_gpu_route_decoder(const struct media_gpu_video *video, struct media_gpu_decoder *decoder);
/* 0.2.2. A caller that copies its pictures back decodes on the GPU the Graphics page names for players
 * (sparky-stereo-gpu-env); a video that GPU cannot decode in hardware goes to another GPU that can, unless the
 * person turned that off (media_gpu_route_other_gpu, on by default), and either way it is said: nothing changes
 * GPU without telling (Daniel, 2026-11-01). As media_gpu_route_decoder_frames, and TEXT
 * (at most SIZE bytes, in the person's language; empty when there is nothing to say) says why the choice
 * is not that GPU's hardware decoder. Return -2 when the GPU chosen for players could not be resolved:
 * the Graphics page's command failed (it says why itself), answered nothing, or named a GPU this
 * program cannot open; nothing is decoded on another GPU in its place. The 0.2 entry points answer 0
 * (software) then, and write TEXT to stderr, so their callers use no other GPU either. Since 0.2.5 a GPU chosen
 * at launch is the players' GPU in the same way, and the players' GPU is asked first and alone: another GPU is
 * opened only when it cannot decode the video and Decode on another GPU is allowed. Since 0.2.7 a caller that imports
 * the decoded surfaces (MEDIA_GPU_FRAMES_IMPORT) is answered the same way: the players' GPU first; another GPU only when
 * Decode on another GPU and copying back are both allowed (its surfaces reach the players' GPU as a copy), and said. */
int media_gpu_route_decoder_said(const struct media_gpu_video *video, enum media_gpu_frames frames,
                                 struct media_gpu_decoder *decoder, char *text, size_t size);
/* 0.2.6. As media_gpu_route_decoder_said, and *NO_GPU (when not NULL) is 1 when no GPU of this computer decodes the
 * video in hardware, 0 otherwise. TEXT then says so and names the codec ("No GPU of this computer can decode this AV1
 * video in hardware, so it is decoded in software."); since 0.2.6 media_gpu_route_decoder_said gives that text too.
 * It is a fact of the computer, not a choice the person can change, so a player tells it once in a session and logs
 * it for every video; the other reasons go with each video. A copying caller whose copying back is turned off gets
 * software with no text and *NO_GPU 0, as before: no GPU was asked. */
int media_gpu_route_decoder_told(const struct media_gpu_video *video, enum media_gpu_frames frames,
                                 struct media_gpu_decoder *decoder, char *text, size_t size, int *no_gpu);
/* Whether a caller that copies its pictures back may decode on another GPU when the GPU the Graphics
 * page names for players cannot decode the video: MEDIA_GPU_ROUTE_OTHER_GPU, else OtherGpu in group
 * [Decoding] of sparky-stereo-graphicsrc (the person's file over the machine's), else not. Return 1
 * when allowed, 0 otherwise. Nothing is written. 0.2.2. */
int media_gpu_route_other_gpu(void);
/* What a caller says when it decodes in software because a conversion needs the decoded pictures in memory and
 * copying them back is turned off (media_gpu_route_copy_back), in the person's language, with how to allow it.
 * A static string. 0.2.2. */
const char *media_gpu_route_copy_back_off_text(void);
/* 0.2.4. The GPU players use: one chosen at launch (DRI_PRIME, a Vulkan device selection, an NVIDIA offload), else
 * the one the Graphics page names for players. For a caller that imports decoded surfaces into a renderer the
 * session started on that GPU (VLC's own VA-API module), so that it opens its decoder there and not on the
 * compositor's GPU. Return 1 with GPU filled, 0 when no GPU is chosen (no launch choice and no page: the caller keeps
 * the window system's own device) or none is found, -2 when the page failed, answered nothing or named a GPU this
 * program cannot open; TEXT (at most SIZE bytes, in the person's language; empty otherwise) says why. Nothing is
 * written. Since 0.2.5 no other GPU is opened to answer: the GPUs are read from the kernel's sysfs and GPU->name is
 * the page's; only a launch choice that names no single GPU (DRI_PRIME=1) takes the graphics stack's order, which
 * opens every GPU. */
int media_gpu_route_players(struct media_gpu_route *gpu, char *text, size_t size);
/* 0.2.7. How many GPUs of this vendor (a PCI vendor id: 0x10de NVIDIA, 0x1002 AMD, 0x8086 Intel; 0 for every vendor)
 * this program can open, read from the kernel's sysfs: no GPU is opened, so a program that asks which kinds of
 * hardware decoder it may offer wakes no sleeping GPU. */
int media_gpu_route_gpus(uint32_t vendor_id);
/* 0.2.8. What a player says when the hardware decoder it was given for a video (the decoder this library named, or the
 * person's own choice) does not start, so the video is decoded in software (Daniel, 2026-11-01: "either it works or not
 * and the user must know"): written into TEXT (at most SIZE bytes, in the person's language), naming GPU_NAME (the
 * GPU's name, struct media_gpu_route's name) or, when GPU_NAME is NULL or empty, no GPU. A failure, not a fact of the
 * computer: a player says it every time it happens. Return the length written; 0 when TEXT is NULL or SIZE 0. */
int media_gpu_route_not_started_text(const char *gpu_name, char *text, size_t size);
/* 0.2.9. What a player says about how a video is decoded where the outcome was not this library's answer, so that the
 * player keeps no copy of a sentence: MEDIA_GPU_SAID_NOT_STARTED, the hardware decoder it was given did not start (as
 * media_gpu_route_not_started_text); MEDIA_GPU_SAID_NOT_ASKED, the players' GPU (GPU_NAME) could not be asked what it
 * decodes, so the video is decoded in software, on no other GPU; MEDIA_GPU_SAID_OTHER_GPU, the player decoded it on
 * another GPU (GPU_NAME, see media_gpu_route_other_gpu_name) of its own accord; MEDIA_GPU_SAID_FEWER_BITS, the hardware
 * decoder (on GPU_NAME, or unnamed) would give fewer bits per colour than the video has, so it is decoded in software.
 * Written into TEXT (at most SIZE bytes, in the person's language). A failure or a choice, said with each video.
 * Return the length written; 0 when TEXT is NULL, SIZE 0, WHAT unknown, or the sentence needs a GPU's name and
 * GPU_NAME is NULL or empty (NOT_ASKED, OTHER_GPU). */
/* 0.2.10: MEDIA_GPU_SAID_DEPTH_MAP, no hardware decoder of this computer gives the video's depth map (an H.265 depth
 * layer), so it is decoded in software to keep it; it names no GPU (GPU_NAME is not read). A fact of the computer: a
 * player may show it once in a session. Every sentence of this library starts with a capital letter (0.2.10). */
enum media_gpu_said { MEDIA_GPU_SAID_NOT_STARTED, MEDIA_GPU_SAID_NOT_ASKED, MEDIA_GPU_SAID_OTHER_GPU, MEDIA_GPU_SAID_FEWER_BITS,
                      MEDIA_GPU_SAID_DEPTH_MAP };
int media_gpu_route_said_text(enum media_gpu_said what, const char *gpu_name, char *text, size_t size);
/* 0.2.10. What a player says when this library answered -1 for a video (media_gpu_route_decoder_told and the calls
 * before it) and the player's own attempts then ended in software: since 0.2.10 the -1 answer fills ANSWER's gpu with
 * the GPU whose VA-API or NVDEC driver did not answer what it decodes (the players' GPU first), and leaves it empty when
 * no GPU is listed. Written into TEXT (at most SIZE bytes, in the person's language): the players' GPU could not be
 * asked (as MEDIA_GPU_SAID_NOT_ASKED); another GPU's driver did not answer and no other hardware decoder took the
 * video; or, with no GPU named, no hardware decoder of this computer took the video, a fact of the computer (*ONCE, when
 * not NULL, is 1 then: a player may show it once in a session; 0 otherwise). Say it only once the video is decoded in
 * software: on -1 a player still tries its own hardware decoders. Return the length written; 0 when ANSWER or TEXT is
 * NULL or SIZE 0. No GPU is opened. */
int media_gpu_route_unanswered_text(const struct media_gpu_decoder *answer, char *text, size_t size, int *once);
/* 0.2.9. The name (as the Graphics page names it) of the first GPU of this vendor (a PCI vendor id; 0 for any) that is
 * not the GPU players use, for a decoder a player opened on that vendor's default device of its own accord. Read from
 * the kernel's sysfs: no GPU is opened. Return 1 with NAME filled (at most SIZE bytes), 0 when there is none or it has
 * no name. */
int media_gpu_route_other_gpu_name(uint32_t vendor_id, char *name, size_t size);
/* Whether a Vulkan renderer on this GPU can import decoded surfaces without a
 * copy: dma-buf memory (VK_EXT_external_memory_dma_buf) laid out by DRM format
 * modifiers (VK_EXT_image_drm_format_modifier), which libplacebo requires.
 * Return 1 when the device offers both, 0 when it does not, -1 when the GPU
 * is not found. */
int media_gpu_route_vulkan_import(const struct media_gpu_route *gpu);
#ifdef __cplusplus
}
#endif
#endif
