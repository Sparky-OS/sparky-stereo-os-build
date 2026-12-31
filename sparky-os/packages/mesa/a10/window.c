/* One window drawn with OpenGL, for the hardware rows: large enough that the driver tiles its buffers, and filled with
 * tests/pattern.h, so a layout read wrongly on the way to the screen shows.
 * Usage: window egl|glx mono|pair [SECONDS]. egl is a Wayland window (a pair through EGL_EXT_multiview_window), glx an X11
 * one (a pair through a stereo visual). W and H in the environment, 1280x720 by default; SECONDS is 30 by default.
 * Prints the renderer, draws until the time is up and exits 0; exits 1 with a sentence when a step fails.
 * Build: build-kit-in.sh. Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GL/gl.h>
#include <GL/glx.h>
#include <wayland-client.h>
#include <wayland-egl.h>
#include "pattern.h"
#include "xdg-shell-client-protocol.h"

static struct wl_compositor *compositor;
static struct xdg_wm_base *shell;
static int configured, pair, w, h, seconds;
static uint8_t *picture[2];

static void need(int ok, const char *what)
{
    if (ok)
        return;
    printf("window: %s failed (EGL 0x%x)\n", what, eglGetError());
    exit(1);
}

static void ping(void *data, struct xdg_wm_base *base, uint32_t serial)
{
    (void)data;
    xdg_wm_base_pong(base, serial);
}
static const struct xdg_wm_base_listener shell_listener = {.ping = ping};

static void global(void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version)
{
    (void)data;
    (void)version;
    if (!strcmp(interface, "wl_compositor"))
        compositor = wl_registry_bind(registry, name, &wl_compositor_interface, 1);
    if (!strcmp(interface, "xdg_wm_base")) {
        shell = wl_registry_bind(registry, name, &xdg_wm_base_interface, 1);
        xdg_wm_base_add_listener(shell, &shell_listener, NULL);
    }
}
static void gone(void *data, struct wl_registry *registry, uint32_t name)
{
    (void)data;
    (void)registry;
    (void)name;
}
static const struct wl_registry_listener registry_listener = {.global = global, .global_remove = gone};

static void configure(void *data, struct xdg_surface *surface, uint32_t serial)
{
    (void)data;
    xdg_surface_ack_configure(surface, serial);
    configured = 1;
}
static const struct xdg_surface_listener surface_listener = {.configure = configure};

/* draws both eyes (or the one picture) and says whether the time is up */
static int draw(void)
{
    static struct timespec start;
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    if (!start.tv_sec) {
        start = now;
        printf("renderer: %s\n", glGetString(GL_RENDERER));
        fflush(stdout);
        glDisable(GL_DITHER);
        glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
        for (int eye = 0; eye < 2; eye++) {
            picture[eye] = malloc((size_t)w * h * 3);
            need(picture[eye] != NULL, "memory");
            for (int y = 0; y < h; y++)
                for (int x = 0; x < w; x++)
                    pattern(x, y, eye, picture[eye] + ((size_t)(h - 1 - y) * w + x) * 3);
        }
    }
    glViewport(0, 0, w, h);
    for (int eye = 0; eye <= pair; eye++) {
        glDrawBuffer(!pair ? GL_BACK : eye ? GL_BACK_RIGHT : GL_BACK_LEFT);
        glRasterPos2f(-1, -1);
        glDrawPixels(w, h, GL_RGB, GL_UNSIGNED_BYTE, picture[eye]);
    }
    need(glGetError() == GL_NO_ERROR, "the drawing");
    return now.tv_sec - start.tv_sec < seconds;
}

static void egl(void)
{
    struct wl_display *connection = wl_display_connect(NULL);
    need(connection != NULL, "the Wayland connection");
    wl_registry_add_listener(wl_display_get_registry(connection), &registry_listener, NULL);
    need(wl_display_roundtrip(connection) >= 0 && compositor && shell, "the compositor's globals");
    EGLDisplay display = eglGetPlatformDisplay(EGL_PLATFORM_WAYLAND_KHR, connection, NULL);
    need(display != EGL_NO_DISPLAY && eglInitialize(display, NULL, NULL), "eglInitialize");
    need(eglBindAPI(EGL_OPENGL_API), "eglBindAPI");
    const EGLint want[] = {EGL_SURFACE_TYPE, EGL_WINDOW_BIT, EGL_RENDERABLE_TYPE, EGL_OPENGL_BIT, EGL_RED_SIZE, 8,
                           EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_NONE};
    EGLConfig configs[256], config = NULL;
    EGLint count = 0;
    need(eglChooseConfig(display, want, configs, 256, &count) && count, "eglChooseConfig");
    /* the deepest come first, floating-point ones among them, whose colours are not the numbers written */
    for (EGLint i = 0, red = 0; i < count && !config; i++)
        if (eglGetConfigAttrib(display, configs[i], EGL_RED_SIZE, &red) && red == 8)
            config = configs[i];
    need(config != NULL, "a configuration of eight bits per colour");
    EGLContext context = eglCreateContext(display, config, EGL_NO_CONTEXT, NULL);
    need(context != EGL_NO_CONTEXT, "eglCreateContext");

    struct wl_surface *surface = wl_compositor_create_surface(compositor);
    struct xdg_surface *role = xdg_wm_base_get_xdg_surface(shell, surface);
    xdg_surface_add_listener(role, &surface_listener, NULL);
    xdg_toplevel_set_title(xdg_surface_get_toplevel(role), "hardware row");
    wl_surface_commit(surface);
    while (!configured)
        need(wl_display_dispatch(connection) >= 0, "the first configure");
    const EGLAttrib views[] = {EGL_MULTIVIEW_VIEW_COUNT_EXT, 2, EGL_NONE};
    EGLSurface window = eglCreatePlatformWindowSurface(display, config, wl_egl_window_create(surface, w, h), pair ? views : NULL);
    need(window != EGL_NO_SURFACE, pair ? "a window surface with two views" : "a window surface");
    need(eglMakeCurrent(display, window, window, context), "eglMakeCurrent");
    EGLint got = 0;
    if (pair)
        need(eglQuerySurface(display, window, EGL_MULTIVIEW_VIEW_COUNT_EXT, &got) && got == 2, "two views on the surface");
    /* a compositor asks its windows whether they still answer, and greys the picture of one that does not */
    while (draw())
        need(eglSwapBuffers(display, window) && wl_display_roundtrip(connection) >= 0, "eglSwapBuffers");
}

static void glx(void)
{
    Display *display = XOpenDisplay(NULL);
    need(display != NULL, "the X11 connection");
    int want[] = {GLX_RGBA, GLX_DOUBLEBUFFER, GLX_RED_SIZE, 8, GLX_GREEN_SIZE, 8, GLX_BLUE_SIZE, 8, pair ? GLX_STEREO : None, None};
    XVisualInfo *visual = glXChooseVisual(display, DefaultScreen(display), want);
    need(visual != NULL, pair ? "a stereo visual" : "a visual");
    XSetWindowAttributes a = {.colormap = XCreateColormap(display, DefaultRootWindow(display), visual->visual, AllocNone),
                              .event_mask = StructureNotifyMask};
    Window window = XCreateWindow(display, DefaultRootWindow(display), 0, 0, w, h, 0, visual->depth, InputOutput,
                                  visual->visual, CWColormap | CWEventMask, &a);
    XStoreName(display, window, "hardware row");
    XMapWindow(display, window);
    for (XEvent event = {0}; event.type != MapNotify;)
        XNextEvent(display, &event);
    GLXContext context = glXCreateContext(display, visual, NULL, True);
    need(context && glXMakeCurrent(display, window, context), "glXMakeCurrent");
    GLboolean stereo = pair;
    if (pair)
        glGetBooleanv(GL_STEREO, &stereo);
    need(stereo == pair, "two back buffers");
    while (draw())
        glXSwapBuffers(display, window);
}

int main(int argc, char **argv)
{
    int x11 = argc > 1 && !strcmp(argv[1], "glx");
    pair = argc > 2 && !strcmp(argv[2], "pair");
    if (argc < 3 || (!x11 && strcmp(argv[1], "egl")) || (!pair && strcmp(argv[2], "mono"))) {
        fprintf(stderr, "usage: window egl|glx mono|pair [SECONDS]\n");
        return 64;
    }
    seconds = argc > 3 ? atoi(argv[3]) : 30;
    w = getenv("W") ? atoi(getenv("W")) : 1280;
    h = getenv("H") ? atoi(getenv("H")) : 720;
    x11 ? glx() : egl();
    return 0;
}
