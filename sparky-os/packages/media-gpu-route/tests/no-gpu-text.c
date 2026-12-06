/* Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT */
/* The sentence for a video no GPU of the computer decodes (0.2.6), in the edition's ten languages: each has exactly one
 * argument, the codec's name, and no other conversion; every language but English has its own words; every codec the
 * library knows has a name. */
#include "gpu-private.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void)
{
    static const char *const languages[] = { "en", "pl", "pt_BR", "fr", "de", "es", "ja", "ko", "zh_CN", "zh_TW" };
    int failed = 0;
    setenv("LANGUAGE", "en", 1);
    const char *english = media_gpu_route_text(MEDIA_GPU_TEXT_NO_GPU);
    for (size_t i = 0; i < sizeof(languages) / sizeof(languages[0]); i++) {
        setenv("LANGUAGE", languages[i], 1);
        const char *text = media_gpu_route_text(MEDIA_GPU_TEXT_NO_GPU);
        const char *arg = strstr(text, "%s");
        int conversions = 0;
        for (const char *p = text; (p = strchr(p, '%')) != NULL; p++)
            conversions++;
        int ok = text[0] && arg && conversions == 1 && (i == 0 || strcmp(text, english));
        printf("%s: %s %s\n", languages[i], text, ok ? "ok" : "FAIL");
        failed |= !ok;
    }
    for (int codec = MEDIA_GPU_CODEC_H264; codec <= MEDIA_GPU_CODEC_MJPEG; codec++) {
        const char *name = media_gpu_codec_name((enum media_gpu_codec)codec);
        printf("codec %d: %s %s\n", codec, name, name[0] ? "ok" : "FAIL");
        failed |= !name[0];
    }
    return failed;
}
