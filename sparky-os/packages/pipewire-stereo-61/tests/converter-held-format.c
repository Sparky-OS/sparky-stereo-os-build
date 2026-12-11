// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright 2026 Daniel Campos Ramos
// Patch 0008's check: what the FFmpeg video converter offers a client on its outside port, given a camera's formats as the
// video adapter gives them (PeerEnumFormat), the camera's held mode first. The plugin is loaded as spa-inspect loads it, the
// converter set up as the adapter sets it up for a source (convert.direction input, PortConfig convert), and two cameras
// are given: one holding MJPG 2592x1944 at 15, one holding YUYV 1280x720 at 10 (each with its other modes after it, raw ones
// with and without a modifier, as the V4L2 source offers them). For each the program prints the first two formats offered
// ("MJPG 2592x1944 15 ..." or "YUYV ... mod" when a modifier is offered) and how many formats of any size it offers after
// the camera's (a GStreamer client prefers 1x1 first, which such a format matches), then sets the first on both ports, as a link of a
// client that takes the held format does, and prints whether the outside port answers a Buffers param and whether it asks
// to be the one to allocate them (the shared buffers a link could never get from it).
// Build: cc -o converter-held-format converter-held-format.c $(pkg-config --cflags libspa-0.2) -ldl
// Usage: converter-held-format /path/to/libspa-videoconvert.so
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <spa/node/node.h>
#include <spa/node/utils.h>
#include <spa/param/format-utils.h>
#include <spa/param/peer-utils.h>
#include <spa/param/param.h>
#include <spa/param/video/format-utils.h>
#include <spa/pod/builder.h>
#include <spa/pod/filter.h>
#include <spa/pod/iter.h>
#include <spa/support/log-impl.h>
#include <spa/support/loop.h>
#include <spa/support/plugin.h>
#include <spa/utils/dict.h>
#include <spa/utils/names.h>
#include <spa/utils/result.h>
#include <spa/utils/string.h>

SPA_LOG_IMPL(default_log);

static const struct spa_loop_methods impl_loop = { SPA_VERSION_LOOP_METHODS, };

static uint32_t port_flags;

static void on_port_info(void *data, enum spa_direction direction, uint32_t port, const struct spa_port_info *info)
{
    if (info && direction == SPA_DIRECTION_OUTPUT)
        port_flags = info->flags;
}

static struct spa_pod *mode(struct spa_pod_builder *b, uint32_t subtype, uint32_t format, int modifier, uint32_t w,
                            uint32_t h, uint32_t rate)
{
    struct spa_pod_frame f;
    spa_pod_builder_push_object(b, &f, SPA_TYPE_OBJECT_Format, SPA_PARAM_EnumFormat);
    spa_pod_builder_add(b, SPA_FORMAT_mediaType, SPA_POD_Id(SPA_MEDIA_TYPE_video),
                        SPA_FORMAT_mediaSubtype, SPA_POD_Id(subtype), 0);
    if (subtype == SPA_MEDIA_SUBTYPE_raw)
        spa_pod_builder_add(b, SPA_FORMAT_VIDEO_format, SPA_POD_Id(format), 0);
    if (modifier) {
        spa_pod_builder_prop(b, SPA_FORMAT_VIDEO_modifier, SPA_POD_PROP_FLAG_MANDATORY);
        spa_pod_builder_long(b, 0);
    }
    spa_pod_builder_add(b, SPA_FORMAT_VIDEO_size, SPA_POD_Rectangle(&SPA_RECTANGLE(w, h)),
                        SPA_FORMAT_VIDEO_framerate, SPA_POD_Fraction(&SPA_FRACTION(rate, 1)), 0);
    return spa_pod_builder_pop(b, &f);
}

static void describe(const struct spa_pod *param, char *out, size_t size)
{
    uint32_t media_type = 0, media_subtype = 0, format = 0, n, choice;
    const struct spa_pod_prop *p;
    const struct spa_rectangle *r = NULL;
    const struct spa_fraction *fr = NULL;
    const char *name = "?";
    spa_format_parse(param, &media_type, &media_subtype);
    if (media_subtype == SPA_MEDIA_SUBTYPE_mjpg)
        name = "MJPG";
    else if (media_subtype == SPA_MEDIA_SUBTYPE_raw) {
        if ((p = spa_pod_find_prop(param, NULL, SPA_FORMAT_VIDEO_format)))
            spa_pod_get_id(spa_pod_get_values(&p->value, &n, &choice), &format);
        name = format == SPA_VIDEO_FORMAT_YUY2 ? "YUYV" : format == SPA_VIDEO_FORMAT_I420 ? "I420" : "raw";
    }
    if ((p = spa_pod_find_prop(param, NULL, SPA_FORMAT_VIDEO_size)))
        r = SPA_POD_BODY_CONST(spa_pod_get_values(&p->value, &n, &choice));
    if ((p = spa_pod_find_prop(param, NULL, SPA_FORMAT_VIDEO_framerate)))
        fr = SPA_POD_BODY_CONST(spa_pod_get_values(&p->value, &n, &choice));
    snprintf(out, size, "%s %ux%u %u%s", name, r ? r->width : 0, r ? r->height : 0,
             fr && fr->denom ? fr->num / fr->denom : 0,
             spa_pod_find_prop(param, NULL, SPA_FORMAT_VIDEO_modifier) ? " mod" : "");
}

static int camera(const struct spa_handle_factory *factory, struct spa_support *support, int held_mjpg)
{
    static const struct spa_dict_item items[] = { { "convert.direction", "input" } };
    const struct spa_dict info = SPA_DICT_INIT_ARRAY(items);
    static const struct spa_node_events events = { SPA_VERSION_NODE_EVENTS, .port_info = on_port_info, };
    struct spa_handle *handle = calloc(1, spa_handle_factory_get_size(factory, &info));
    struct spa_node *node;
    struct spa_hook listener;
    uint8_t buffer[8192], fbuf[4096];
    struct spa_pod_builder b = SPA_POD_BUILDER_INIT(buffer, sizeof(buffer));
    struct spa_pod_frame f;
    struct spa_pod *param, *first = NULL, *peer;
    char text[2][64] = { "none", "none" };
    uint32_t state = 0, i;
    void *iface;
    int res, buffers;

    if ((res = spa_handle_factory_init(factory, handle, &info, support, 3)) < 0 ||
        (res = spa_handle_get_interface(handle, SPA_TYPE_INTERFACE_Node, &iface)) < 0) {
        fprintf(stderr, "cannot make the converter: %s\n", spa_strerror(res));
        return 2;
    }
    node = iface;
    spa_zero(listener);
    spa_node_add_listener(node, &listener, &events, NULL);
    param = spa_pod_builder_add_object(&b, SPA_TYPE_OBJECT_ParamPortConfig, SPA_PARAM_PortConfig,
                                       SPA_PARAM_PORT_CONFIG_direction, SPA_POD_Id(SPA_DIRECTION_OUTPUT),
                                       SPA_PARAM_PORT_CONFIG_mode, SPA_POD_Id(SPA_PARAM_PORT_CONFIG_MODE_convert));
    if ((res = spa_node_set_param(node, SPA_PARAM_PortConfig, 0, param)) < 0) {
        fprintf(stderr, "PortConfig: %s\n", spa_strerror(res));
        return 2;
    }

    // the camera's formats, its held mode first, as the V4L2 source offers them
    spa_pod_builder_init(&b, buffer, sizeof(buffer));
    spa_peer_param_build_start(&b, &f, SPA_PARAM_PeerEnumFormat);
    if (held_mjpg) {
        spa_peer_param_build_add_param(&b, 1, mode(&SPA_POD_BUILDER_INIT(fbuf, sizeof(fbuf)),
                                                     SPA_MEDIA_SUBTYPE_mjpg, 0, 0, 2592, 1944, 15));
    } else {
        spa_peer_param_build_add_param(&b, 1, mode(&SPA_POD_BUILDER_INIT(fbuf, sizeof(fbuf)),
                                                     SPA_MEDIA_SUBTYPE_raw, SPA_VIDEO_FORMAT_YUY2, 1, 1280, 720, 10));
        spa_peer_param_build_add_param(&b, 1, mode(&SPA_POD_BUILDER_INIT(fbuf, sizeof(fbuf)),
                                                     SPA_MEDIA_SUBTYPE_raw, SPA_VIDEO_FORMAT_YUY2, 0, 1280, 720, 10));
    }
    spa_peer_param_build_add_param(&b, 1, mode(&SPA_POD_BUILDER_INIT(fbuf, sizeof(fbuf)),
                                                 SPA_MEDIA_SUBTYPE_raw, SPA_VIDEO_FORMAT_YUY2, 1, 640, 480, 30));
    spa_peer_param_build_add_param(&b, 1, mode(&SPA_POD_BUILDER_INIT(fbuf, sizeof(fbuf)),
                                                 SPA_MEDIA_SUBTYPE_raw, SPA_VIDEO_FORMAT_YUY2, 0, 640, 480, 30));
    spa_peer_param_build_add_param(&b, 1, mode(&SPA_POD_BUILDER_INIT(fbuf, sizeof(fbuf)),
                                                 SPA_MEDIA_SUBTYPE_mjpg, 0, 0, 640, 480, 30));
    peer = spa_peer_param_build_end(&b, &f);
    if ((res = spa_node_port_set_param(node, SPA_DIRECTION_INPUT, 0, SPA_PARAM_PeerEnumFormat, 0, peer)) < 0) {
        fprintf(stderr, "PeerEnumFormat: %s\n", spa_strerror(res));
        return 2;
    }

    // what a client is offered first on the outside port, as a link asks
    for (i = 0; i < 2; i++) {
        uint8_t ebuf[4096];
        struct spa_pod_builder eb = SPA_POD_BUILDER_INIT(ebuf, sizeof(ebuf));
        param = NULL;
        if (spa_node_port_enum_params_sync(node, SPA_DIRECTION_OUTPUT, 0, SPA_PARAM_EnumFormat, &state, NULL, &param, &eb) != 1)
            break;
        describe(param, text[i], sizeof(text[i]));
        if (i == 0) {
            first = malloc(SPA_POD_SIZE(param));
            memcpy(first, param, SPA_POD_SIZE(param));
        }
    }
    // the rest: a raw format of any size (no size property) would match the 1x1 a GStreamer client prefers first
    {
        unsigned sizeless = 0, n = 2;
        for (;;) {
            uint8_t ebuf[4096];
            struct spa_pod_builder eb = SPA_POD_BUILDER_INIT(ebuf, sizeof(ebuf));
            param = NULL;
            if (spa_node_port_enum_params_sync(node, SPA_DIRECTION_OUTPUT, 0, SPA_PARAM_EnumFormat, &state, NULL, &param, &eb) != 1 ||
                ++n > 200)
                break;
            if (!spa_pod_find_prop(param, NULL, SPA_FORMAT_VIDEO_size))
                sizeless++;
        }
        printf("%s: offers %s, then %s; %u formats of any size;", held_mjpg ? "held MJPG" : "held YUYV", text[0], text[1], sizeless);
    }

    // a client that takes the first: the same format on both sides, as a link and the adapter set it
    buffers = -1;
    if (first) {
        uint8_t fx[4096];
        struct spa_pod_builder xb = SPA_POD_BUILDER_INIT(fx, sizeof(fx));
        struct spa_pod *fixed = NULL;
        spa_pod_filter(&xb, &fixed, first, NULL);
        spa_pod_fixate(fixed);
        ((struct spa_pod_object *)fixed)->body.id = SPA_PARAM_Format;
        // the same format without a modifier on the camera's side, as the camera's plain variant
        if ((res = spa_node_port_set_param(node, SPA_DIRECTION_OUTPUT, 0, SPA_PARAM_Format, 0, fixed)) < 0 ||
            (res = spa_node_port_set_param(node, SPA_DIRECTION_INPUT, 0, SPA_PARAM_Format, 0, fixed)) < 0) {
            printf(" setting it on both ports: %s\n", spa_strerror(res));
        } else {
            uint8_t bb[1024];
            struct spa_pod_builder pb = SPA_POD_BUILDER_INIT(bb, sizeof(bb));
            uint32_t s = 0;
            param = NULL;
            buffers = spa_node_port_enum_params_sync(node, SPA_DIRECTION_OUTPUT, 0, SPA_PARAM_Buffers, &s, NULL, &param, &pb) == 1;
            printf(" set on both ports: Buffers param %s, asks to allocate %s\n", buffers ? "answered" : "none",
                   (port_flags & SPA_PORT_FLAG_CAN_ALLOC_BUFFERS) ? "yes" : "no");
        }
    } else {
        printf(" nothing to set\n");
    }
    spa_hook_remove(&listener);
    spa_handle_clear(handle);
    free(first);
    return 0;
}

int main(int argc, char *argv[])
{
    struct spa_log *log = &default_log.log;
    struct spa_loop loop;
    struct spa_support support[3];
    const struct spa_handle_factory *factory = NULL;
    spa_handle_factory_enum_func_t enum_func;
    uint32_t index = 0;
    void *lib;
    int res;

    if (argc < 2) {
        fprintf(stderr, "usage: %s libspa-videoconvert.so\n", argv[0]);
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
    while ((res = enum_func(&factory, &index)) > 0 && !spa_streq(factory->name, SPA_NAME_VIDEO_CONVERT ".ffmpeg"))
        factory = NULL;
    if (factory == NULL) {
        fprintf(stderr, "no %s.ffmpeg factory in %s\n", SPA_NAME_VIDEO_CONVERT, argv[1]);
        return 2;
    }
    if ((res = camera(factory, support, 1)) != 0 || (res = camera(factory, support, 0)) != 0)
        return res;
    return 0;
}
