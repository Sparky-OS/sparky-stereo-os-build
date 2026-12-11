// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright 2026 Daniel Campos Ramos
// Patch 0006's check: the V4L2 source's formats asked for one at a time (as spa_node_port_enum_params_sync asks, which the
// video adapter uses on its follower) are the formats asked for all at once. A raw format is offered twice, with a modifier
// and without one; asked one at a time, the source stopped after the first and the second was never offered, so through the
// adapter a camera's raw modes were DMA-BUF formats only. The plugin is loaded as held-mode-first.c loads it, on
// fake-v4l2.so's camera; the program prints "ALL N RAW_WITH RAW_WITHOUT" and "ONE N RAW_WITH RAW_WITHOUT" and exits 1 when
// the two differ.
// Build: cc -o one-at-a-time one-at-a-time.c $(pkg-config --cflags libspa-0.2) -ldl
// Usage: LD_PRELOAD=fake-v4l2.so one-at-a-time /path/to/libspa-v4l2.so
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <spa/node/node.h>
#include <spa/node/utils.h>
#include <spa/param/format-utils.h>
#include <spa/param/video/format-utils.h>
#include <spa/pod/iter.h>
#include <spa/support/log-impl.h>
#include <spa/support/loop.h>
#include <spa/support/plugin.h>
#include <spa/utils/names.h>
#include <spa/utils/result.h>
#include <spa/utils/string.h>

SPA_LOG_IMPL(default_log);

static const struct spa_loop_methods impl_loop = { SPA_VERSION_LOOP_METHODS, };

struct count { unsigned all, raw_with, raw_without; };

static void add(struct count *c, const struct spa_pod *param)
{
    uint32_t media_type, media_subtype;
    c->all++;
    if (spa_format_parse(param, &media_type, &media_subtype) < 0 || media_subtype != SPA_MEDIA_SUBTYPE_raw)
        return;
    if (spa_pod_find_prop(param, NULL, SPA_FORMAT_VIDEO_modifier))
        c->raw_with++;
    else
        c->raw_without++;
}

static void on_result(void *data, int seq, int res, uint32_t type, const void *result)
{
    const struct spa_result_node_params *r = result;
    if (type == SPA_RESULT_TYPE_NODE_PARAMS && r->id == SPA_PARAM_EnumFormat)
        add(data, r->param);
}

int main(int argc, char *argv[])
{
    struct spa_log *log = &default_log.log;
    struct spa_loop loop;
    struct spa_support support[3];
    const struct spa_handle_factory *factory = NULL;
    spa_handle_factory_enum_func_t enum_func;
    struct spa_handle *handle;
    struct spa_node *node;
    struct spa_hook listener;
    static const struct spa_node_events events = { SPA_VERSION_NODE_EVENTS, .result = on_result, };
    struct count all = { 0 }, one = { 0 };
    uint32_t index = 0, state;
    void *lib, *iface;
    int res;

    if (argc < 2) {
        fprintf(stderr, "usage: %s libspa-v4l2.so\n", argv[0]);
        return 2;
    }
    loop.iface = SPA_INTERFACE_INIT(SPA_TYPE_INTERFACE_Loop, SPA_VERSION_LOOP, &impl_loop, NULL);
    support[0] = SPA_SUPPORT_INIT(SPA_TYPE_INTERFACE_Log, log);
    support[1] = SPA_SUPPORT_INIT(SPA_TYPE_INTERFACE_Loop, &loop);
    support[2] = SPA_SUPPORT_INIT(SPA_TYPE_INTERFACE_DataLoop, &loop);
    if ((lib = dlopen(argv[1], RTLD_NOW)) == NULL || (enum_func = dlsym(lib, SPA_HANDLE_FACTORY_ENUM_FUNC_NAME)) == NULL) {
        fprintf(stderr, "cannot load %s: %s\n", argv[1], dlerror());
        return 2;
    }
    while ((res = enum_func(&factory, &index)) > 0 && !spa_streq(factory->name, SPA_NAME_API_V4L2_SOURCE))
        factory = NULL;
    if (factory == NULL) {
        fprintf(stderr, "no %s factory in %s\n", SPA_NAME_API_V4L2_SOURCE, argv[1]);
        return 2;
    }
    handle = calloc(1, spa_handle_factory_get_size(factory, NULL));
    if ((res = spa_handle_factory_init(factory, handle, NULL, support, 3)) < 0 ||
        (res = spa_handle_get_interface(handle, SPA_TYPE_INTERFACE_Node, &iface)) < 0) {
        fprintf(stderr, "cannot make the source: %s\n", spa_strerror(res));
        return 2;
    }
    node = iface;

    // all at once, as pw-cli enum-params asks
    spa_zero(listener);
    spa_node_add_listener(node, &listener, &events, &all);
    res = spa_node_port_enum_params(node, 0, SPA_DIRECTION_OUTPUT, 0, SPA_PARAM_EnumFormat, 0, UINT32_MAX, NULL);
    spa_hook_remove(&listener);

    // one at a time, as the video adapter asks its follower
    for (state = 0;;) {
        uint8_t buffer[4096];
        struct spa_pod_builder b = SPA_POD_BUILDER_INIT(buffer, sizeof(buffer));
        struct spa_pod *param = NULL;
        if (spa_node_port_enum_params_sync(node, SPA_DIRECTION_OUTPUT, 0, SPA_PARAM_EnumFormat, &state, NULL, &param, &b) != 1)
            break;
        add(&one, param);
        if (one.all > 1000)
            break;
    }
    spa_handle_clear(handle);
    printf("ALL %u %u %u\n", all.all, all.raw_with, all.raw_without);
    printf("ONE %u %u %u\n", one.all, one.raw_with, one.raw_without);
    if (all.all == 0)
        return 2;
    return memcmp(&all, &one, sizeof(all)) == 0 ? 0 : 1;
}
