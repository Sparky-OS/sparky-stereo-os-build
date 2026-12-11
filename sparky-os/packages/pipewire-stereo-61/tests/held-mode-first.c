// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright 2026 Daniel Campos Ramos
// What a PipeWire client that expresses no format of its own is offered first by the V4L2 source: the plugin is loaded as
// spa-inspect loads it (spa/tools/spa-inspect.c: a log, a stub loop), the source node is made on /dev/video0 (fake-v4l2.so
// answers it), and the first entry of its port's EnumFormat, asked with no filter, is printed as
// "FORMAT WIDTHxHEIGHT DEFAULT_RATE": the format a link takes from the camera when the client lists none.
// Build: cc -o held-mode-first held-mode-first.c $(pkg-config --cflags libspa-0.2) -ldl
// Usage: LD_PRELOAD=fake-v4l2.so held-mode-first /path/to/libspa-v4l2.so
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

static int printed;

static void on_result(void *data, int seq, int res, uint32_t type, const void *result)
{
    const struct spa_result_node_params *r = result;
    uint32_t media_type, media_subtype, n, choice;
    const struct spa_pod_prop *p;
    const struct spa_rectangle *size;
    const struct spa_fraction *rate;
    const char *name = "?";
    if (printed || type != SPA_RESULT_TYPE_NODE_PARAMS || r->id != SPA_PARAM_EnumFormat)
        return;
    printed = 1;
    if (spa_format_parse(r->param, &media_type, &media_subtype) < 0)
        return;
    if (media_subtype == SPA_MEDIA_SUBTYPE_mjpg)
        name = "MJPG";
    else if (media_subtype == SPA_MEDIA_SUBTYPE_raw) {
        uint32_t format = 0;
        if ((p = spa_pod_find_prop(r->param, NULL, SPA_FORMAT_VIDEO_format)))
            spa_pod_get_id(spa_pod_get_values(&p->value, &n, &choice), &format);
        name = format == SPA_VIDEO_FORMAT_YUY2 ? "YUYV" : "raw";
    }
    p = spa_pod_find_prop(r->param, NULL, SPA_FORMAT_VIDEO_size);
    size = p ? SPA_POD_BODY_CONST(spa_pod_get_values(&p->value, &n, &choice)) : NULL;
    p = spa_pod_find_prop(r->param, NULL, SPA_FORMAT_VIDEO_framerate);
    // the first value of a choice is its default: the one a link fixates when the client names none (spa_pod_fixate)
    rate = p ? SPA_POD_BODY_CONST(spa_pod_get_values(&p->value, &n, &choice)) : NULL;
    printf("%s %ux%u %u\n", name, size ? size->width : 0, size ? size->height : 0,
           rate && rate->denom ? rate->num / rate->denom : 0);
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
    uint32_t index = 0;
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
    spa_zero(listener);
    spa_node_add_listener(node, &listener, &events, NULL);
    res = spa_node_port_enum_params(node, 0, SPA_DIRECTION_OUTPUT, 0, SPA_PARAM_EnumFormat, 0, 1, NULL);
    spa_hook_remove(&listener);
    spa_handle_clear(handle);
    if (res < 0 || !printed) {
        fprintf(stderr, "no format enumerated: %s\n", spa_strerror(res));
        return 1;
    }
    return 0;
}
