/* Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT */
/* Through the original entry point only, so the same test runs against 0.1.0:
 * a caller that copies its pictures back gets the hardware choice by default since 0.2.4 (Daniel, 2026-12-06: "if a10
 * can do it, so do any latter hardware"), never software because nobody chose; turned off, it gets software. */
#include "media-gpu-route.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void)
{
    setenv("XDG_CONFIG_DIRS", "/nonexistent", 1);
    setenv("XDG_CONFIG_HOME", "/nonexistent", 1);
    unsetenv("MEDIA_GPU_ROUTE_COPY_BACK");
    struct media_gpu_video video = { .codec = MEDIA_GPU_CODEC_H264, .profile = 100, .bits = 8,
        .components = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .width = 1920, .height = 1080 };
    struct media_gpu_decoder decoder;
    int failed = 0;
    int allowed = media_gpu_route_copy_back();
    printf("copy-back with nothing chosen: %s %s\n", allowed ? "allowed" : "not allowed", allowed ? "ok" : "FAIL");
    failed |= !allowed;
    setenv("MEDIA_GPU_ROUTE_COPY_BACK", "false", 1);
    int result = media_gpu_route_decoder(&video, &decoder);
    printf("H.264 High 1080p, copy-back caller, turned off: result=%d (%s) %s\n", result,
           result > 0 ? decoder.device : result ? "unknown" : "software", result == 0 ? "ok" : "FAIL");
    failed |= result != 0;
    return failed;
}
