// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright 2026 Daniel Campos Ramos
// Patch 0008's frame size check (row 682): the FFmpeg video converter set up as the video adapter sets it up for a camera
// (convert.direction input, PortConfig convert), with the same compressed format on both ports (MJPG 2592x1944 at 15, the
// case where the frame is copied as it is). It prints:
//   - the outside port's Buffers size with only the outside port's format set: the order the video adapter uses, which
//     sets the outside port's format and lets the link allocate its buffers before it negotiates its follower (a
//     camera's bound is two bytes a pixel: 10077696 bytes; one byte a pixel, 5038848, cannot hold a UVC camera's
//     largest Motion-JPEG frame);
//   - the same with both formats set, and after the inside port was given the follower's buffers of 12000000 bytes;
//   - what reaches the outside port for a frame that fits its buffers (400000 bytes into buffers of 1000000) and for one
//     that does not (2000000 bytes): the first must arrive whole; the second must not arrive cut;
//   - what the converter put on its node's properties after the frame it dropped (row 682, continuation 9:
//     sparky.video.frame-dropped, which the video adapter passes on to the camera's node for the Camera page to say).
// Build: cc -o converter-frame-size converter-frame-size.c $(pkg-config --cflags libspa-0.2) -ldl
// Usage: converter-frame-size /path/to/libspa-videoconvert.so
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <spa/buffer/buffer.h>
#include <spa/node/io.h>
#include <spa/node/node.h>
#include <spa/node/utils.h>
#include <spa/param/param.h>
#include <spa/param/buffers.h>
#include <spa/param/video/format-utils.h>
#include <spa/pod/builder.h>
#include <spa/pod/parser.h>
#include <spa/support/log-impl.h>
#include <spa/support/loop.h>
#include <spa/support/plugin.h>
#include <spa/utils/dict.h>
#include <spa/utils/names.h>
#include <spa/utils/result.h>
#include <spa/utils/string.h>

SPA_LOG_IMPL(default_log);

static struct spa_loop loop;
static char told[160];

// the node's info as the video adapter's listener receives it: the converter's own properties
static void node_info(void *data, const struct spa_node_info *info)
{
    const char *v;
    if ((info->change_mask & SPA_NODE_CHANGE_MASK_PROPS) && info->props != NULL &&
        (v = spa_dict_lookup(info->props, "sparky.video.frame-dropped")) != NULL)
        snprintf(told, sizeof(told), "%s", v);
}

static const struct spa_node_events node_events = { SPA_VERSION_NODE_EVENTS, .info = node_info };

// the converter sets its ports' io areas through its data loop (spa_loop_locked): run each call at once, on this thread
static int loop_invoke(void *object, spa_invoke_func_t func, uint32_t seq, const void *data, size_t size, bool block,
                       void *user_data)
{
    return func ? func(&loop, false, seq, data, size, user_data) : 0;
}

static int loop_locked(void *object, spa_invoke_func_t func, uint32_t seq, const void *data, size_t size, void *user_data)
{
    return func ? func(&loop, false, seq, data, size, user_data) : 0;
}

static const struct spa_loop_methods impl_loop = {
    SPA_VERSION_LOOP_METHODS, .invoke = loop_invoke, .locked = loop_locked,
};

#define W 2592
#define H 1944
#define FOLLOWER_SIZE 12000000u
#define OUT_SIZE 1000000u

struct buf {
    struct spa_buffer b;
    struct spa_data d;
    struct spa_chunk c;
    void *mem;
};

static void make_buffers(struct buf *bufs, struct spa_buffer **ptrs, int n, uint32_t size)
{
    for (int i = 0; i < n; i++) {
        memset(&bufs[i], 0, sizeof(bufs[i]));
        bufs[i].mem = aligned_alloc(4096, SPA_ROUND_UP_N(size, 4096));
        memset(bufs[i].mem, 0, size);
        bufs[i].d.type = SPA_DATA_MemPtr;
        bufs[i].d.flags = SPA_DATA_FLAG_READWRITE;
        bufs[i].d.data = bufs[i].mem;
        bufs[i].d.maxsize = size;
        bufs[i].d.chunk = &bufs[i].c;
        bufs[i].b.n_datas = 1;
        bufs[i].b.datas = &bufs[i].d;
        ptrs[i] = &bufs[i].b;
    }
}

static int buffers_size(struct spa_node *node, uint32_t *size)
{
    uint8_t bb[1024];
    struct spa_pod_builder pb = SPA_POD_BUILDER_INIT(bb, sizeof(bb));
    struct spa_pod *param = NULL;
    uint32_t s = 0;
    int32_t sz = 0;
    const struct spa_pod_prop *p;
    if (spa_node_port_enum_params_sync(node, SPA_DIRECTION_OUTPUT, 0, SPA_PARAM_Buffers, &s, NULL, &param, &pb) != 1)
        return -1;
    if ((p = spa_pod_find_prop(param, NULL, SPA_PARAM_BUFFERS_size)) == NULL)
        return -1;
    {
        uint32_t n, choice;
        const struct spa_pod *v = spa_pod_get_values(&p->value, &n, &choice);
        if (spa_pod_get_int(v, &sz) < 0)
            return -1;
    }
    *size = (uint32_t)sz;
    return 0;
}

int main(int argc, char *argv[])
{
    struct spa_log *log = &default_log.log;
    struct spa_support support[3];
    const struct spa_handle_factory *factory = NULL;
    spa_handle_factory_enum_func_t enum_func;
    uint32_t index = 0, alone = 0, before = 0, after = 0;
    void *lib, *iface;
    int res;
    static const struct spa_dict_item items[] = { { "convert.direction", "input" } };
    const struct spa_dict info = SPA_DICT_INIT_ARRAY(items);
    struct spa_handle *handle;
    struct spa_node *node;
    uint8_t buffer[4096];
    struct spa_pod_builder b = SPA_POD_BUILDER_INIT(buffer, sizeof(buffer));
    struct spa_pod *param, *format;
    struct spa_video_info_mjpg mj = { .size = SPA_RECTANGLE(W, H), .framerate = SPA_FRACTION(15, 1) };
    static struct buf inb[2], outb[2];
    struct spa_buffer *inp[2], *outp[2];
    struct spa_io_buffers in_io = { SPA_STATUS_NEED_DATA, SPA_ID_INVALID };
    struct spa_io_buffers out_io = { SPA_STATUS_NEED_DATA, SPA_ID_INVALID };
    char fits[160], large[160];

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
    handle = calloc(1, spa_handle_factory_get_size(factory, &info));
    if ((res = spa_handle_factory_init(factory, handle, &info, support, 3)) < 0 ||
        (res = spa_handle_get_interface(handle, SPA_TYPE_INTERFACE_Node, &iface)) < 0) {
        fprintf(stderr, "cannot make the converter: %s\n", spa_strerror(res));
        return 2;
    }
    node = iface;
    {
        static struct spa_hook listener;
        spa_zero(listener);
        spa_node_add_listener(node, &listener, &node_events, NULL);
    }
    param = spa_pod_builder_add_object(&b, SPA_TYPE_OBJECT_ParamPortConfig, SPA_PARAM_PortConfig,
                                       SPA_PARAM_PORT_CONFIG_direction, SPA_POD_Id(SPA_DIRECTION_OUTPUT),
                                       SPA_PARAM_PORT_CONFIG_mode, SPA_POD_Id(SPA_PARAM_PORT_CONFIG_MODE_convert));
    if ((res = spa_node_set_param(node, SPA_PARAM_PortConfig, 0, param)) < 0) {
        fprintf(stderr, "PortConfig: %s\n", spa_strerror(res));
        return 2;
    }
    // the same Motion-JPEG on both ports: the client's link sets the outside port and asks its buffers first, the
    // adapter then sets the inside one
    spa_pod_builder_init(&b, buffer, sizeof(buffer));
    format = spa_format_video_mjpg_build(&b, SPA_PARAM_Format, &mj);
    if ((res = spa_node_port_set_param(node, SPA_DIRECTION_OUTPUT, 0, SPA_PARAM_Format, 0, format)) < 0) {
        fprintf(stderr, "Format: %s\n", spa_strerror(res));
        return 2;
    }
    if (buffers_size(node, &alone) < 0) {
        fprintf(stderr, "no Buffers param on the outside port\n");
        return 2;
    }
    if ((res = spa_node_port_set_param(node, SPA_DIRECTION_INPUT, 0, SPA_PARAM_Format, 0, format)) < 0) {
        fprintf(stderr, "Format: %s\n", spa_strerror(res));
        return 2;
    }
    if (buffers_size(node, &before) < 0) {
        fprintf(stderr, "no Buffers param on the outside port\n");
        return 2;
    }
    // the follower's buffers on the inside port, as the adapter gives them
    make_buffers(inb, inp, 2, FOLLOWER_SIZE);
    if ((res = spa_node_port_use_buffers(node, SPA_DIRECTION_INPUT, 0, 0, inp, 2)) < 0) {
        fprintf(stderr, "inside buffers: %s\n", spa_strerror(res));
        return 2;
    }
    if (buffers_size(node, &after) < 0) {
        fprintf(stderr, "no Buffers param on the outside port after the inside buffers\n");
        return 2;
    }
    printf("buffers: %u bytes with only the outside port's format (the adapter's order), %u with both, %u after the "
           "follower's buffers (two bytes a pixel %u, the follower's %u)\n", alone, before, after, W * H * 2, FOLLOWER_SIZE);

    // a link that allocated smaller buffers than that (the case the drop is for)
    make_buffers(outb, outp, 2, OUT_SIZE);
    if ((res = spa_node_port_use_buffers(node, SPA_DIRECTION_OUTPUT, 0, 0, outp, 2)) < 0 ||
        (res = spa_node_port_set_io(node, SPA_DIRECTION_INPUT, 0, SPA_IO_Buffers, &in_io, sizeof(in_io))) < 0 ||
        (res = spa_node_port_set_io(node, SPA_DIRECTION_OUTPUT, 0, SPA_IO_Buffers, &out_io, sizeof(out_io))) < 0) {
        fprintf(stderr, "outside buffers or io: %s\n", spa_strerror(res));
        return 2;
    }
    // a frame that fits
    inb[0].c.offset = 0;
    inb[0].c.size = 400000;
    memset(inb[0].mem, 0x5a, 400000);
    in_io.status = SPA_STATUS_HAVE_DATA;
    in_io.buffer_id = 0;
    res = spa_node_process(node);
    if (out_io.status == SPA_STATUS_HAVE_DATA && out_io.buffer_id < 2)
        snprintf(fits, sizeof(fits), "arrived, %u bytes", outb[out_io.buffer_id].c.size);
    else
        snprintf(fits, sizeof(fits), "did not arrive (process %d)", res);
    // the client takes it; then a frame larger than its buffers
    out_io.status = SPA_STATUS_NEED_DATA;
    inb[1].c.offset = 0;
    inb[1].c.size = 2000000;
    memset(inb[1].mem, 0xa5, 2000000);
    in_io.status = SPA_STATUS_HAVE_DATA;
    in_io.buffer_id = 1;
    res = spa_node_process(node);
    if (out_io.status == SPA_STATUS_HAVE_DATA && out_io.buffer_id < 2 && outb[out_io.buffer_id].c.size < 2000000)
        snprintf(large, sizeof(large), "arrived cut to %u bytes", outb[out_io.buffer_id].c.size);
    else if (out_io.status == SPA_STATUS_HAVE_DATA && out_io.buffer_id < 2)
        snprintf(large, sizeof(large), "arrived as %u bytes, more than the buffer holds", outb[out_io.buffer_id].c.size);
    else
        snprintf(large, sizeof(large), "not passed on (process %d, input %s)", res,
                 in_io.status == SPA_STATUS_NEED_DATA ? "taken" : "left");
    printf("frames: 400000 bytes into %u: %s; 2000000 bytes into %u: %s\n", OUT_SIZE, fits, OUT_SIZE, large);
    if (told[0])
        printf("node: sparky.video.frame-dropped = %s\n", told);
    else
        printf("node: no sparky.video.frame-dropped\n");
    spa_handle_clear(handle);
    return 0;
}
