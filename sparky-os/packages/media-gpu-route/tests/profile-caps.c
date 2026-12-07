/* Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT */
#include "gpu-private.h"
#include <stdio.h>
#include <va/va.h>

static int failures;

static void expect(const char *name, int got, int wanted)
{
    if (got == wanted) {
        printf("ok   %s: %d\n", name, got);
    } else {
        printf("FAIL %s: %d, expected %d\n", name, got, wanted);
        failures++;
    }
}

static struct media_gpu_video video(enum media_gpu_codec codec, int profile, int bits, int chroma_w, int chroma_h)
{
    struct media_gpu_video v = { .codec = codec, .profile = profile, .bits = bits, .components = 3,
        .log2_chroma_w = chroma_w, .log2_chroma_h = chroma_h, .width = 640, .height = 192 };
    return v;
}

/* An empty render node cannot be opened: a video whose profile VA-API lists is answered 0 (no device) without a
 * driver; one VA-API has no profile for is answered MEDIA_GPU_NO_PROFILE (0.2.11; -1 before, which players said as a
 * driver that did not answer); a video whose profile is not read yet stays -1. NVDEC's refusals before any driver are
 * MEDIA_GPU_NO_PROFILE too, and a 4:2:2 video is 0 there (no 4:2:2 output surface in the installed headers). */
int main(void)
{
    struct media_gpu_route gpu = {0};
    char selector[128];
    struct media_gpu_video v;

    v = video(MEDIA_GPU_CODEC_VC1, 2, 8, 1, 1);
    expect("VC-1 Complex, VA-API: no profile", media_gpu_vaapi_supports(&v, &gpu), MEDIA_GPU_NO_PROFILE);
    expect("VC-1 Complex, NVDEC: no profile", media_gpu_cuda_supports(&v, &gpu, selector), MEDIA_GPU_NO_PROFILE);
    v.profile = 3;
    expect("VC-1 Advanced, VA-API: asked (no device)", media_gpu_vaapi_supports(&v, &gpu), 0);

    v = video(MEDIA_GPU_CODEC_MPEG4, 2, 8, 1, 1);
    expect("MPEG-4 Part 2 Core, VA-API: no profile", media_gpu_vaapi_supports(&v, &gpu), MEDIA_GPU_NO_PROFILE);
    v.profile = 15;
    expect("MPEG-4 Part 2 Advanced Simple, VA-API: asked (no device)", media_gpu_vaapi_supports(&v, &gpu), 0);
    v.profile = -99;
    expect("MPEG-4 Part 2, profile not read, VA-API: unknown", media_gpu_vaapi_supports(&v, &gpu), -1);

    v = video(MEDIA_GPU_CODEC_MPEG1, -99, 8, 1, 1);
    expect("MPEG-1, VA-API: no profile", media_gpu_vaapi_supports(&v, &gpu), MEDIA_GPU_NO_PROFILE);

    v = video(MEDIA_GPU_CODEC_H264, 122, 8, 1, 0);
#if VA_CHECK_VERSION(1, 23, 0)
    expect("H.264 High 4:2:2, VA-API: asked (no device)", media_gpu_vaapi_supports(&v, &gpu), 0);
#else
    expect("H.264 High 4:2:2, VA-API before 1.23: no profile", media_gpu_vaapi_supports(&v, &gpu), MEDIA_GPU_NO_PROFILE);
#endif
    expect("H.264 High 4:2:2, NVDEC: cannot (4:2:2)", media_gpu_cuda_supports(&v, &gpu, selector), 0);
    v = video(MEDIA_GPU_CODEC_H264, 244, 8, 0, 0);
    expect("H.264 High 4:4:4 Predictive, VA-API: no profile", media_gpu_vaapi_supports(&v, &gpu), MEDIA_GPU_NO_PROFILE);
    v = video(MEDIA_GPU_CODEC_H264, 44, 8, 0, 0);
    expect("H.264 CAVLC 4:4:4 Intra, NVDEC: no profile", media_gpu_cuda_supports(&v, &gpu, selector), MEDIA_GPU_NO_PROFILE);
    v = video(MEDIA_GPU_CODEC_H264, 128, 8, 1, 1);
    expect("H.264 Stereo High, VA-API: asked (no device)", media_gpu_vaapi_supports(&v, &gpu), 0);
    v.profile = 118;
    expect("H.264 Multiview High, VA-API: asked (no device)", media_gpu_vaapi_supports(&v, &gpu), 0);
    v.profile = -99;
    expect("H.264, profile not read, VA-API: unknown", media_gpu_vaapi_supports(&v, &gpu), -1);

    v = video(MEDIA_GPU_CODEC_AV1, 2, 12, 1, 0);
#if VA_CHECK_VERSION(1, 23, 0)
    expect("AV1 Professional, VA-API: asked (no device)", media_gpu_vaapi_supports(&v, &gpu), 0);
#else
    expect("AV1 Professional, VA-API before 1.23: no profile", media_gpu_vaapi_supports(&v, &gpu), MEDIA_GPU_NO_PROFILE);
#endif

    v = video(MEDIA_GPU_CODEC_HEVC, 9, 8, 1, 1);
    expect("HEVC screen content, VA-API: asked (no device)", media_gpu_vaapi_supports(&v, &gpu), 0);
    expect("HEVC screen content, NVDEC: no profile", media_gpu_cuda_supports(&v, &gpu, selector), MEDIA_GPU_NO_PROFILE);
    v.bits = 12;
    expect("HEVC screen content 12-bit, VA-API: no profile", media_gpu_vaapi_supports(&v, &gpu), MEDIA_GPU_NO_PROFILE);
    v = video(MEDIA_GPU_CODEC_HEVC, 1, 8, 2, 0);
    expect("HEVC with a chroma layout VA-API has no format for, VA-API: no profile", media_gpu_vaapi_supports(&v, &gpu), MEDIA_GPU_NO_PROFILE);

    printf("profile-caps: %d failed\n", failures);
    return failures != 0;
}
