/* Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT */
/* The sentences a player says where the outcome was not the library's answer (0.2.9), in the edition's ten languages:
 * each named form carries the GPU's name and no conversion left; the fewer-bits sentence has an unnamed form, the
 * sentences of a GPU that could not be asked and of another GPU write nothing without a name; every language but
 * English has its own words; not-started is media_gpu_route_not_started_text's; no buffer and an unknown kind write
 * nothing; a computer without GPUs has no other GPU to name. */
#include "gpu-private.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void)
{
    static const char *const languages[] = { "en", "pl", "pt_BR", "fr", "de", "es", "ja", "ko", "zh_CN", "zh_TW" };
    static const char gpu[] = "NVIDIA GeForce RTX 3060";
    static const enum media_gpu_said kinds[] = { MEDIA_GPU_SAID_NOT_ASKED, MEDIA_GPU_SAID_OTHER_GPU, MEDIA_GPU_SAID_FEWER_BITS };
    char english[3][512], english_bare[512];
    int failed = 0;
    for (size_t i = 0; i < sizeof(languages) / sizeof(languages[0]); i++) {
        setenv("LANGUAGE", languages[i], 1);
        for (size_t k = 0; k < sizeof(kinds) / sizeof(kinds[0]); k++) {
            char text[512], bare[512];
            int length = media_gpu_route_said_text(kinds[k], gpu, text, sizeof(text));
            int bare_length = media_gpu_route_said_text(kinds[k], NULL, bare, sizeof(bare));
            int named_ok = length > 0 && length == (int)strlen(text) && strstr(text, gpu) && !strchr(text, '%');
            int bare_ok = kinds[k] == MEDIA_GPU_SAID_FEWER_BITS ? bare_length > 0 && !strchr(bare, '%') && !strstr(bare, gpu)
                                                                 : bare_length == 0 && bare[0] == '\0';
            int own = i == 0 || strcmp(text, english[k]);
            if (i == 0)
                snprintf(english[k], sizeof(english[k]), "%s", text);
            if (i == 0 && kinds[k] == MEDIA_GPU_SAID_FEWER_BITS)
                snprintf(english_bare, sizeof(english_bare), "%s", bare);
            if (i > 0 && kinds[k] == MEDIA_GPU_SAID_FEWER_BITS)
                own = own && strcmp(bare, english_bare);
            int ok = named_ok && bare_ok && own;
            printf("%s %d: %s | %s %s\n", languages[i], (int)kinds[k], text, bare, ok ? "ok" : "FAIL");
            failed |= !ok;
        }
        char said[512], direct[512];
        media_gpu_route_said_text(MEDIA_GPU_SAID_NOT_STARTED, gpu, said, sizeof(said));
        media_gpu_route_not_started_text(gpu, direct, sizeof(direct));
        int same = !strcmp(said, direct);
        printf("%s not-started: %s\n", languages[i], same ? "ok" : "FAIL");
        failed |= !same;
    }
    char text[64];
    int none = media_gpu_route_said_text(MEDIA_GPU_SAID_FEWER_BITS, gpu, NULL, 10) == 0
            && media_gpu_route_said_text(MEDIA_GPU_SAID_FEWER_BITS, gpu, text, 0) == 0
            && media_gpu_route_said_text((enum media_gpu_said)99, gpu, text, sizeof(text)) == 0 && text[0] == '\0';
    printf("no buffer, unknown kind: %s\n", none ? "ok" : "FAIL");
    failed |= !none;
    /* the test runs where sysfs lists no GPU this program opens (a build container): nothing to name */
    char name[256] = "x";
    struct media_gpu_card *cards = NULL;
    int count = media_gpu_cards(&cards);
    free(cards);
    int other = media_gpu_route_other_gpu_name(0, name, sizeof(name));
    int other_ok = count > 0 || (other == 0 && name[0] == '\0');
    printf("other GPU's name with %d GPUs: %d '%s' %s\n", count, other, name, other_ok ? "ok" : "FAIL");
    failed |= !other_ok;
    return failed;
}
