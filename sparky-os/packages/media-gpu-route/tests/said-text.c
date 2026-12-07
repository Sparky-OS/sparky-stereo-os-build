/* Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT */
/* The sentences a player says where the outcome was not the library's answer (0.2.9), in the edition's ten languages:
 * each named form carries the GPU's name and no conversion left; the fewer-bits sentence has an unnamed form, the
 * sentences of a GPU that could not be asked and of another GPU write nothing without a name; every language but
 * English has its own words; not-started is media_gpu_route_not_started_text's; no buffer and an unknown kind write
 * nothing; a computer without GPUs has no other GPU to name.
 * 0.2.10: every sentence of the library starts with a capital letter where the language's script has one, and never with
 * a name in those languages; the depth-map sentence names no GPU and has its own words in every language; the text for a
 * -1 answer: no GPU named gives the no-decoder sentence, once in a session, another GPU named gives the not-answered
 * sentence with its name, said with each video. */
#include "gpu-private.h"
#include <locale.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
#include <wctype.h>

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
    /* 0.2.10: capitals, the depth map, a -1 answer */
    setlocale(LC_CTYPE, "C.UTF-8");
    char depth_en[512] = "", no_decoder_en[512] = "", not_answered_en[512] = "";
    for (size_t i = 0; i < sizeof(languages) / sizeof(languages[0]); i++) {
        setenv("LANGUAGE", languages[i], 1);
        const int cased = i < 6; /* en, pl, pt_BR, fr, de, es */
        for (int t = 0; t < MEDIA_GPU_TEXT_COUNT; t++) {
            const char *raw = media_gpu_route_text((enum media_gpu_text)t);
            wchar_t first = 0;
            mbstate_t state;
            memset(&state, 0, sizeof(state));
            size_t used = mbrtowc(&first, raw, strlen(raw), &state);
            int capital = used != (size_t)-1 && used != (size_t)-2 && !iswlower((wint_t)first) && !(cased && raw[0] == '%');
            if (!capital) {
                printf("%s text %d starts without a capital letter: %s FAIL\n", languages[i], t, raw);
                failed = 1;
            }
        }
        char depth[512], depth_named[512];
        int depth_length = media_gpu_route_said_text(MEDIA_GPU_SAID_DEPTH_MAP, NULL, depth, sizeof(depth));
        media_gpu_route_said_text(MEDIA_GPU_SAID_DEPTH_MAP, gpu, depth_named, sizeof(depth_named));
        int depth_ok = depth_length > 0 && !strchr(depth, '%') && !strcmp(depth, depth_named) && !strstr(depth, gpu)
                    && (i == 0 || strcmp(depth, depth_en));
        if (i == 0)
            snprintf(depth_en, sizeof(depth_en), "%s", depth);
        printf("%s depth map: %s %s\n", languages[i], depth, depth_ok ? "ok" : "FAIL");
        failed |= !depth_ok;
        struct media_gpu_decoder answer;
        memset(&answer, 0, sizeof(answer));
        char none_text[512], named_text[512];
        int once = -1;
        int none_length = media_gpu_route_unanswered_text(&answer, none_text, sizeof(none_text), &once);
        int none_ok = none_length > 0 && once == 1 && !strchr(none_text, '%') && (i == 0 || strcmp(none_text, no_decoder_en));
        snprintf(answer.gpu.name, sizeof(answer.gpu.name), "%s", gpu);
        answer.gpu.drm_device = (uint64_t)-1; /* no GPU of this computer */
        int named_length = media_gpu_route_unanswered_text(&answer, named_text, sizeof(named_text), &once);
        int named_ok = named_length > 0 && once == 0 && strstr(named_text, gpu) && !strchr(named_text, '%')
                    && (i == 0 || strcmp(named_text, not_answered_en));
        if (i == 0) {
            snprintf(no_decoder_en, sizeof(no_decoder_en), "%s", none_text);
            snprintf(not_answered_en, sizeof(not_answered_en), "%s", named_text);
        }
        printf("%s unanswered: %s | %s %s\n", languages[i], none_text, named_text, none_ok && named_ok ? "ok" : "FAIL");
        failed |= !(none_ok && named_ok);
    }
    int unanswered_none = media_gpu_route_unanswered_text(NULL, depth_en, sizeof(depth_en), NULL) == 0;
    printf("unanswered without an answer: %s\n", unanswered_none ? "ok" : "FAIL");
    failed |= !unanswered_none;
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
