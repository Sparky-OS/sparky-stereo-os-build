/* SPDX-License-Identifier: MIT */
/* Queue row 837 (patch 0048): an EGL window surface on Wayland that fails after Mesa wrapped wp_presentation on the
 * surface's event queue must release that wrapper with the queue.
 *
 * The program takes Mesa's calls of wl_proxy_create_wrapper() and wl_proxy_wrapper_destroy() itself (it is linked
 * with -rdynamic, so its definitions come first) and counts the wp_presentation wrappers; while it asks for the
 * failing surface it refuses the zwp_linux_dmabuf_v1 wrapper, the first step after the presentation wrapper in
 * dri2_wl_create_window_surface(). libwayland's own messages are read through wl_log_set_handler_client().
 * A second surface on the same window, made without the forced failure and destroyed, shows the ordinary path.
 *
 * Exit 0: the forced creation failed after a presentation wrapper was made, every wrapper made was destroyed, and
 *         libwayland reported no proxy left on a destroyed queue; the second surface was made and released.
 * Exit 1: a presentation wrapper was left (the leak), libwayland reported proxies still attached, or a step failed.
 * Exit 2: no Wayland compositor or no EGL display.
 * Exit 77: the failure cannot be placed after the wrapper here: the compositor has no wp_presentation, or the driver
 *         takes a path without dma-buf feedback (the software path binds no zwp_linux_dmabuf_v1).
 *
 * Build: cc -O2 -Wall -Wextra -Werror -rdynamic egl-wayland-failed-surface.c \
 *          $(pkg-config --cflags --libs wayland-client wayland-egl egl) -ldl -o egl-wayland-failed-surface
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wayland-client.h>
#include <wayland-egl.h>

static int refuse_dmabuf, dmabuf_asked, presentation_made, presentation_destroyed, attached_reports;
static int has_presentation;
static struct wl_compositor *compositor;

void *wl_proxy_create_wrapper(void *proxy)
{
    static void *(*real)(void *);
    const char *class = wl_proxy_get_class(proxy);
    void *wrapper;

    if (!real)
        real = (void *(*)(void *))dlsym(RTLD_NEXT, "wl_proxy_create_wrapper");
    if (!strcmp(class, "zwp_linux_dmabuf_v1")) {
        dmabuf_asked++;
        if (refuse_dmabuf)
            return NULL;
    }
    wrapper = real(proxy);
    if (wrapper && !strcmp(class, "wp_presentation"))
        presentation_made++;
    return wrapper;
}

void wl_proxy_wrapper_destroy(void *wrapper)
{
    static void (*real)(void *);

    if (!real)
        real = (void (*)(void *))dlsym(RTLD_NEXT, "wl_proxy_wrapper_destroy");
    if (!strcmp(wl_proxy_get_class(wrapper), "wp_presentation"))
        presentation_destroyed++;
    real(wrapper);
}

static void log_handler(const char *format, va_list args)
{
    char line[1024];

    vsnprintf(line, sizeof line, format, args);
    fprintf(stderr, "libwayland: %s", line);
    if (strstr(line, "still attached"))
        attached_reports++;
}

static void global(void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version)
{
    (void)data;
    (void)version;
    if (!strcmp(interface, "wl_compositor"))
        compositor = wl_registry_bind(registry, name, &wl_compositor_interface, 1);
    else if (!strcmp(interface, "wp_presentation"))
        has_presentation = 1;
}

static void global_remove(void *data, struct wl_registry *registry, uint32_t name)
{
    (void)data;
    (void)registry;
    (void)name;
}

static const struct wl_registry_listener registry_listener = { global, global_remove };

int main(void)
{
    struct wl_display *connection = wl_display_connect(NULL);
    struct wl_registry *registry;
    EGLDisplay display;
    EGLConfig config;
    EGLint count = 0, error;
    static const EGLint want[] = {
        EGL_SURFACE_TYPE, EGL_WINDOW_BIT, EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8,
        EGL_RENDERABLE_TYPE, EGL_OPENGL_ES2_BIT, EGL_NONE,
    };
    struct wl_surface *surface;
    struct wl_egl_window *native;
    EGLSurface failed, made;

    if (!connection) {
        fprintf(stderr, "ERROR no Wayland compositor (WAYLAND_DISPLAY)\n");
        return 2;
    }
    registry = wl_display_get_registry(connection);
    wl_registry_add_listener(registry, &registry_listener, NULL);
    wl_display_roundtrip(connection);
    if (!compositor) {
        fprintf(stderr, "ERROR the compositor offers no wl_compositor\n");
        return 2;
    }
    if (!has_presentation) {
        printf("SKIP the compositor offers no wp_presentation, so Mesa makes no presentation wrapper\n");
        return 77;
    }
    wl_log_set_handler_client(log_handler);
    display = eglGetPlatformDisplay(EGL_PLATFORM_WAYLAND_KHR, connection, NULL);
    if (display == EGL_NO_DISPLAY || !eglInitialize(display, NULL, NULL)) {
        fprintf(stderr, "ERROR no EGL display (EGL %#x)\n", eglGetError());
        return 2;
    }
    printf("EGL_VENDOR %s\n", eglQueryString(display, EGL_VENDOR));
    if (!eglChooseConfig(display, want, &config, 1, &count) || count < 1) {
        fprintf(stderr, "FAIL no window config (EGL %#x)\n", eglGetError());
        return 1;
    }
    surface = wl_compositor_create_surface(compositor);
    native = wl_egl_window_create(surface, 64, 64);

    dmabuf_asked = 0;
    refuse_dmabuf = 1;
    failed = eglCreateWindowSurface(display, config, (EGLNativeWindowType)native, NULL);
    error = eglGetError();
    refuse_dmabuf = 0;
    printf("forced: surface %s, EGL %#x, dma-buf wrapper asked %d, presentation wrappers made %d destroyed %d, "
           "libwayland attached reports %d\n", failed == EGL_NO_SURFACE ? "none" : "made", error, dmabuf_asked,
           presentation_made, presentation_destroyed, attached_reports);
    if (failed != EGL_NO_SURFACE) {
        eglDestroySurface(display, failed);
        if (!dmabuf_asked) {
            printf("SKIP this driver binds no zwp_linux_dmabuf_v1 (the software path), so the creation has no step "
                   "after the presentation wrapper that the test can refuse\n");
            return 77;
        }
        fprintf(stderr, "FAIL the surface was made although its dma-buf feedback wrapper was refused\n");
        return 1;
    }
    if (!presentation_made) {
        printf("SKIP the creation failed before Mesa made the presentation wrapper\n");
        return 77;
    }
    if (presentation_destroyed != presentation_made || attached_reports) {
        printf("FAIL the failed creation left %d presentation wrapper(s) on the queue it destroyed\n",
               presentation_made - presentation_destroyed);
        return 1;
    }

    made = eglCreateWindowSurface(display, config, (EGLNativeWindowType)native, NULL);
    if (made == EGL_NO_SURFACE) {
        fprintf(stderr, "FAIL the window takes no surface after the failed one (EGL %#x)\n", eglGetError());
        return 1;
    }
    eglDestroySurface(display, made);
    wl_display_roundtrip(connection);
    printf("ordinary: presentation wrappers made %d destroyed %d, libwayland attached reports %d\n",
           presentation_made, presentation_destroyed, attached_reports);
    if (presentation_destroyed != presentation_made || attached_reports) {
        printf("FAIL the ordinary surface left a presentation wrapper\n");
        return 1;
    }
    wl_egl_window_destroy(native);
    wl_surface_destroy(surface);
    eglTerminate(display);
    wl_display_disconnect(connection);
    printf("PASS the failed creation and the ordinary surface each released their presentation wrapper\n");
    return 0;
}
