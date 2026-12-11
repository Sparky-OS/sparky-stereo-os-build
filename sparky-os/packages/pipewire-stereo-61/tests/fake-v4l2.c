// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright 2026 Daniel Campos Ramos
// A camera in user space for the held-mode test: preloaded, it answers open("/dev/videoN") with a descriptor of /dev/null and
// the V4L2 ioctls PipeWire's V4L2 source asks while it lists formats, with the kernel's own structures (linux/videodev2.h).
// Two formats in a UVC driver's order, YUYV then MJPG, each with two sizes, smallest first; the mode the device holds is
// MJPG 1920x1080 at 15 (FAKE_V4L2_HELD=yuyv makes it YUYV 1280x720 at 10). No module, no device node, no streaming.
// Build: cc -shared -fPIC -o fake-v4l2.so fake-v4l2.c -ldl
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/videodev2.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>

static int fake_fd = -1;

struct size { __u32 w, h; int rates[2]; };
static const struct { __u32 fourcc; const char *name; __u32 flags; struct size sizes[2]; } formats[] = {
    { V4L2_PIX_FMT_YUYV, "YUYV 4:2:2", 0, { { 640, 480, { 30, 15 } }, { 1280, 720, { 10, 5 } } } },
    { V4L2_PIX_FMT_MJPEG, "Motion-JPEG", V4L2_FMT_FLAG_COMPRESSED, { { 640, 480, { 30, 15 } }, { 1920, 1080, { 30, 15 } } } },
};

static void held(__u32 *fourcc, __u32 *w, __u32 *h, int *rate)
{
    const char *which = getenv("FAKE_V4L2_HELD");
    if (which && !strcmp(which, "yuyv")) {
        *fourcc = V4L2_PIX_FMT_YUYV; *w = 1280; *h = 720; *rate = 10;
    } else {
        *fourcc = V4L2_PIX_FMT_MJPEG; *w = 1920; *h = 1080; *rate = 15;
    }
}

int open(const char *path, int flags, ...)
{
    static int (*real_open)(const char *, int, ...);
    if (!real_open)
        real_open = dlsym(RTLD_NEXT, "open");
    va_list ap;
    va_start(ap, flags);
    int mode = (flags & O_CREAT) ? va_arg(ap, int) : 0;
    va_end(ap);
    if (!strncmp(path, "/dev/video", 10)) {
        fake_fd = real_open("/dev/null", O_RDWR | O_CLOEXEC);
        return fake_fd;
    }
    return real_open(path, flags, mode);
}
int open64(const char *path, int flags, ...) __attribute__((alias("open")));

int ioctl(int fd, unsigned long req, ...)
{
    static int (*real_ioctl)(int, unsigned long, ...);
    if (!real_ioctl)
        real_ioctl = dlsym(RTLD_NEXT, "ioctl");
    va_list ap;
    va_start(ap, req);
    void *arg = va_arg(ap, void *);
    va_end(ap);
    if (fd != fake_fd || fd < 0)
        return real_ioctl(fd, req, arg);
    // 1.6.12's xioctl takes the request as int, so VIDIOC_QUERYCAP (0x80685600) arrives sign-extended (master's bd4594f6
    // passes it as unsigned long): compare the low 32 bits
    if ((req >> 32) == 0xffffffffUL)
        req &= 0xffffffffUL;
    __u32 hf, hw, hh;
    int hr;
    held(&hf, &hw, &hh, &hr);
    switch (req) {
    case VIDIOC_QUERYCAP: {
        struct v4l2_capability *c = arg;
        memset(c, 0, sizeof *c);
        strcpy((char *)c->driver, "uvcvideo");
        strcpy((char *)c->card, "Held mode test camera");
        strcpy((char *)c->bus_info, "usb-test-1");
        c->capabilities = V4L2_CAP_VIDEO_CAPTURE | V4L2_CAP_STREAMING | V4L2_CAP_DEVICE_CAPS;
        c->device_caps = V4L2_CAP_VIDEO_CAPTURE | V4L2_CAP_STREAMING;
        return 0;
    }
    case VIDIOC_ENUM_FMT: {
        struct v4l2_fmtdesc *f = arg;
        if (f->type != V4L2_BUF_TYPE_VIDEO_CAPTURE || f->index >= 2) { errno = EINVAL; return -1; }
        f->pixelformat = formats[f->index].fourcc;
        f->flags = formats[f->index].flags;
        snprintf((char *)f->description, sizeof f->description, "%s", formats[f->index].name);
        return 0;
    }
    case VIDIOC_ENUM_FRAMESIZES: {
        struct v4l2_frmsizeenum *s = arg;
        for (int i = 0; i < 2; i++)
            if (formats[i].fourcc == s->pixel_format && s->index < 2) {
                s->type = V4L2_FRMSIZE_TYPE_DISCRETE;
                s->discrete.width = formats[i].sizes[s->index].w;
                s->discrete.height = formats[i].sizes[s->index].h;
                return 0;
            }
        errno = EINVAL;
        return -1;
    }
    case VIDIOC_ENUM_FRAMEINTERVALS: {
        struct v4l2_frmivalenum *v = arg;
        for (int i = 0; i < 2; i++)
            for (int s = 0; s < 2; s++)
                if (formats[i].fourcc == v->pixel_format && formats[i].sizes[s].w == v->width &&
                    formats[i].sizes[s].h == v->height && v->index < 2) {
                    v->type = V4L2_FRMIVAL_TYPE_DISCRETE;
                    v->discrete.numerator = 1;
                    v->discrete.denominator = formats[i].sizes[s].rates[v->index];
                    return 0;
                }
        errno = EINVAL;
        return -1;
    }
    case VIDIOC_G_FMT: {
        struct v4l2_format *f = arg;
        f->fmt.pix.pixelformat = hf; f->fmt.pix.width = hw; f->fmt.pix.height = hh;
        f->fmt.pix.field = V4L2_FIELD_NONE;
        f->fmt.pix.bytesperline = hf == V4L2_PIX_FMT_YUYV ? hw * 2 : 0;
        f->fmt.pix.sizeimage = hw * hh * 2;
        return 0;
    }
    case VIDIOC_TRY_FMT: {
        struct v4l2_format *f = arg; // a driver adjusts a request to what it has; the test camera keeps it
        f->fmt.pix.field = V4L2_FIELD_NONE;
        return 0;
    }
    case VIDIOC_G_PARM: {
        struct v4l2_streamparm *p = arg;
        memset(&p->parm, 0, sizeof p->parm);
        p->parm.capture.capability = V4L2_CAP_TIMEPERFRAME;
        p->parm.capture.timeperframe.numerator = 1;
        p->parm.capture.timeperframe.denominator = hr;
        return 0;
    }
    default:
        errno = ENOTTY; // controls, selection, inputs: none on this camera
        return -1;
    }
}
