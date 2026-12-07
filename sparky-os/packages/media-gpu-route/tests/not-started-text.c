/* Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT */
/* The sentence for a hardware decoder that did not start (0.2.8), in the edition's ten languages: the named form has
 * exactly one argument, the GPU's name, which the written text carries; the unnamed form has none; every language but
 * English has its own words; a short buffer is cut and ended, and no buffer writes nothing. */
#include "gpu-private.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int conversions(const char *text)
{
    int count = 0;
    for (const char *p = text; (p = strchr(p, '%')) != NULL; p++)
        count++;
    return count;
}

int main(void)
{
    static const char *const languages[] = { "en", "pl", "pt_BR", "fr", "de", "es", "ja", "ko", "zh_CN", "zh_TW" };
    static const char gpu[] = "NVIDIA GeForce RTX 3060";
    int failed = 0;
    setenv("LANGUAGE", "en", 1);
    const char *english = media_gpu_route_text(MEDIA_GPU_TEXT_NOT_STARTED);
    const char *english_unnamed = media_gpu_route_text(MEDIA_GPU_TEXT_NOT_STARTED_UNNAMED);
    for (size_t i = 0; i < sizeof(languages) / sizeof(languages[0]); i++) {
        setenv("LANGUAGE", languages[i], 1);
        const char *named = media_gpu_route_text(MEDIA_GPU_TEXT_NOT_STARTED);
        const char *unnamed = media_gpu_route_text(MEDIA_GPU_TEXT_NOT_STARTED_UNNAMED);
        char text[512], bare[512];
        int length = media_gpu_route_not_started_text(gpu, text, sizeof(text));
        int bare_length = media_gpu_route_not_started_text("", bare, sizeof(bare));
        int ok = named[0] && strstr(named, "%s") && conversions(named) == 1 && unnamed[0] && conversions(unnamed) == 0
              && (i == 0 || (strcmp(named, english) && strcmp(unnamed, english_unnamed)))
              && length == (int)strlen(text) && strstr(text, gpu) && !strchr(text, '%')
              && bare_length > 0 && !strcmp(bare, unnamed);
        printf("%s: %s | %s %s\n", languages[i], text, bare, ok ? "ok" : "FAIL");
        failed |= !ok;
    }
    setenv("LANGUAGE", "en", 1);
    char small[8];
    memset(small, 'x', sizeof(small));
    media_gpu_route_not_started_text(gpu, small, sizeof(small));
    int cut = small[sizeof(small) - 1] == '\0' && strlen(small) == sizeof(small) - 1;
    printf("short buffer: '%s' %s\n", small, cut ? "ok" : "FAIL");
    failed |= !cut;
    int none = media_gpu_route_not_started_text(gpu, NULL, 10) == 0 && media_gpu_route_not_started_text(gpu, small, 0) == 0;
    printf("no buffer: %s\n", none ? "ok" : "FAIL");
    failed |= !none;
    return failed;
}
