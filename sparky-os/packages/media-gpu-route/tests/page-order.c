/* Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT */
#include "gpu-private.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
/* page-order NODE...: the order media_gpu_route_prefer_graphics_page gives these render nodes, and what the page
 * answered (named, not-asked, failed STATUS, not-found NODE). */
int main(int argc, char **argv)
{
    struct media_gpu_route routes[8];
    int count = argc - 1 < 8 ? argc - 1 : 8;
    memset(routes, 0, sizeof(routes));
    for (int i = 0; i < count; i++)
        snprintf(routes[i].render_node, sizeof(routes[i].render_node), "%s", argv[i + 1]);
    char node[128];
    int status;
    if (getenv("CARDS")) {
        /* CARDS=1 page-order-test DOMAIN_BUS_DEV_FN=VENDOR:DEVICE...: the index media_gpu_launch_card gives these GPUs
         * for the launch choice in the environment (0.2.5) */
        struct media_gpu_card cards[8];
        memset(cards, 0, sizeof(cards));
        for (int i = 0; i < count; i++) {
            cards[i].pci = sscanf(argv[i + 1], "%x_%x_%x_%x=%x:%x", &cards[i].domain, &cards[i].bus, &cards[i].dev,
                                  &cards[i].func, &cards[i].route.vendor_id, &cards[i].route.device_id) == 6;
            snprintf(cards[i].route.render_node, sizeof(cards[i].route.render_node), "/dev/dri/renderD%d", 128 + i);
        }
        printf("%d\n", media_gpu_launch_card(cards, count));
        return 0;
    }
    if (getenv("PLAYERS")) {
        /* media_gpu_route_players over the same list: the node it answers, or what it said */
        struct media_gpu_route gpu;
        char text[1024];
        int result = media_gpu_route_players_in(routes, count, &gpu, text, sizeof(text));
        printf("%d %s%s\n", result, gpu.render_node, text[0] ? " | said" : "");
        return 0;
    }
    enum media_gpu_page page = media_gpu_route_prefer_graphics_page(routes, count, node, &status);
    for (int i = 0; i < count; i++)
        printf("%s%s", i ? " " : "", routes[i].render_node);
    if (page == MEDIA_GPU_PAGE_NAMED)
        printf(" | named\n");
    else if (page == MEDIA_GPU_PAGE_NOT_ASKED)
        printf(" | not-asked\n");
    else if (page == MEDIA_GPU_PAGE_FAILED)
        printf(" | failed %d\n", status);
    else
        printf(" | not-found %s\n", node);
    return 0;
}
