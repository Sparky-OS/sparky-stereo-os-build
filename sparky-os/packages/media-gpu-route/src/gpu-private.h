/* Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT */
#ifndef MEDIA_GPU_PRIVATE_H
#define MEDIA_GPU_PRIVATE_H
#include "media-gpu-route.h"
int media_gpu_routes(struct media_gpu_route **out);
/* What the Graphics page answered for players' GPU */
enum media_gpu_page {
    MEDIA_GPU_PAGE_NOT_ASKED, /* a GPU chosen at launch, the page not installed, or one GPU: the graphics stack's order */
    MEDIA_GPU_PAGE_NAMED, /* routes[0] is the GPU it names */
    MEDIA_GPU_PAGE_FAILED, /* its command failed or answered nothing: *status is its exit status */
    MEDIA_GPU_PAGE_NOT_FOUND, /* it names a GPU that is not among the routes: node holds it */
};
/* Asks the Graphics page which GPU players use and moves that GPU to the front, keeping the others in order. */
enum media_gpu_page media_gpu_route_prefer_graphics_page(struct media_gpu_route *routes, int count, char node[128], int *status);
/* media_gpu_route_players over a given list of GPUs, which it reorders as media_gpu_route_prefer_graphics_page does;
 * with no launch choice and no page installed nothing is chosen (0) */
int media_gpu_route_players_in(struct media_gpu_route *routes, int count, struct media_gpu_route *gpu, char *text, size_t size);
/* A GPU as the kernel lists it (0.2.5): its route, and its PCI address when it has one */
struct media_gpu_card {
    struct media_gpu_route route;
    int pci;
    unsigned domain, bus, dev, func;
};
/* Every GPU with a render node this program can open, read from the kernel's sysfs through libdrm: no GPU is opened */
int media_gpu_cards(struct media_gpu_card **out);
/* The GPU a launch choice names among CARDS: DRI_PRIME (pci-DOMAIN_BUS_DEV_FN or VENDOR:DEVICE, Mesa's forms),
 * __NV_PRIME_RENDER_OFFLOAD=1 with one NVIDIA GPU, MESA_VK_DEVICE_SELECT=VENDOR:DEVICE. Its index; -1 when no launch
 * choice is set; -2 when one is set but names no single GPU here (DRI_PRIME=1, VK_LOADER_DRIVERS_SELECT alone): the
 * graphics stack's own order decides then. */
int media_gpu_launch_card(const struct media_gpu_card *cards, int count);
/* The person's language among the ten (LANGUAGE, LC_ALL, LC_MESSAGES, LANG; the whole name, then the bare
 * language, then English; Chinese keeps its territory). */
const char *media_gpu_route_language(void);
enum media_gpu_text { MEDIA_GPU_TEXT_PAGE_FAILED, MEDIA_GPU_TEXT_NOT_FOUND, MEDIA_GPU_TEXT_CANNOT_DECODE, MEDIA_GPU_TEXT_OTHER_GPU, MEDIA_GPU_TEXT_UNKNOWN,
                      MEDIA_GPU_TEXT_COPY_BACK_OFF, MEDIA_GPU_TEXT_NO_GPU, MEDIA_GPU_TEXT_NOT_STARTED,
                      MEDIA_GPU_TEXT_NOT_STARTED_UNNAMED, MEDIA_GPU_TEXT_FEWER_BITS, MEDIA_GPU_TEXT_FEWER_BITS_UNNAMED,
                      MEDIA_GPU_TEXT_DEPTH_MAP, MEDIA_GPU_TEXT_NO_DECODER, MEDIA_GPU_TEXT_NOT_ANSWERED,
                      MEDIA_GPU_TEXT_COUNT };
/* The message in the person's language, a printf format with one argument (%d or %s as each says; NO_GPU's is the
 * codec's name, media_gpu_codec_name; NOT_STARTED's and NOT_ANSWERED's the GPU's name), or none (COPY_BACK_OFF,
 * NOT_STARTED_UNNAMED, FEWER_BITS_UNNAMED, DEPTH_MAP, NO_DECODER). Every sentence starts with a capital letter in the
 * languages whose script has one (0.2.10). */
const char *media_gpu_route_text(enum media_gpu_text text);
/* A codec's name as people know it (H.264, AV1, MPEG-4 Part 2), for the sentences */
const char *media_gpu_codec_name(enum media_gpu_codec codec);
/* A capability answer beside 1 (decodes it), 0 (cannot) and -1 (the driver did not answer, or the video's profile is
 * not read yet): no hardware profile of the GPU's interface matches the video (VA-API's profile list, NVDEC's codecs
 * and the profile tools it decodes), so no driver is asked and the GPU cannot decode it (0.2.11). */
#define MEDIA_GPU_NO_PROFILE (-3)
int media_gpu_vaapi_supports(const struct media_gpu_video *, const struct media_gpu_route *);
int media_gpu_cuda_supports(const struct media_gpu_video *, const struct media_gpu_route *, char device[128]);
int media_gpu_read_bool(const char *path, const char *group, const char *key, int *value);

#endif
