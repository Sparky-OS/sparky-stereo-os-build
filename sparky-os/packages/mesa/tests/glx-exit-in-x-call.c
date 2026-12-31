/* glx-exit-in-x-call.c: a GL program with one picture whose signal handler calls exit() while the program is inside an X call.
 *
 * Nothing here is stereo. The signal comes in writev() below the program's own XSync(), where libX11 holds the display's
 * lock. exit() runs on the same thread; libglvnd's libGLX calls XESetCloseDisplay() as it is unloaded, which takes that lock.
 * It is the control of CASE=signal-drawing in glx-observer-exit.c, which meets the same wait by chance.
 *
 *   glx-exit-in-x-call   exit 0: the program ended within 2 s; 1: it hangs in XESetCloseDisplay(), and who called that is
 *                        said; 2: anything else. HANGSTACK=1 prints its stacks, taken with gdb
 *
 *   cc -O1 -Wall -Wextra -Werror -rdynamic -o glx-exit-in-x-call glx-exit-in-x-call.c -l:libGL.so.1 -lX11 -ldl
 */
#define _GNU_SOURCE
#include <GL/gl.h>
#include <GL/glx.h>
#include <X11/Xlib.h>
#include <dlfcn.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/uio.h>
#include <sys/wait.h>
#include <unistd.h>

static struct shared { volatile int reached, in; char caller[256]; } *shared;
static int armed;
#define REAL(f) static __typeof__(&f) real; if (!real) real = (__typeof__(&f)) dlsym(RTLD_NEXT, #f)

ssize_t writev(int fd, const struct iovec *v, int n)
{
    REAL(writev);
    if (armed) { armed = 0; shared->reached = 1; raise(SIGUSR1); }
    return real(fd, v, n);
}

void *XESetCloseDisplay(Display *d, int extension, void *f);
void *XESetCloseDisplay(Display *d, int extension, void *f)
{
    REAL(XESetCloseDisplay);
    Dl_info i;
    snprintf(shared->caller, sizeof shared->caller, "%s", dladdr(__builtin_return_address(0), &i) && i.dli_fname ? i.dli_fname : "?");
    shared->in++;
    void *old = real(d, extension, f);
    shared->in--;
    return old;
}

static void handler(int s) { (void) s; exit(0); }

static int program(void)
{
    Display *d = XOpenDisplay(NULL);
    int a[] = { GLX_RGBA, GLX_DOUBLEBUFFER, None };
    XVisualInfo *vi = d ? glXChooseVisual(d, DefaultScreen(d), a) : NULL;
    if (!vi) return 4;
    XSetWindowAttributes w; memset(&w, 0, sizeof w);
    w.colormap = XCreateColormap(d, RootWindow(d, vi->screen), vi->visual, AllocNone);
    Window win = XCreateWindow(d, RootWindow(d, vi->screen), 50, 50, 400, 320, 0, vi->depth, InputOutput, vi->visual, CWColormap | CWBorderPixel, &w);
    XMapWindow(d, win); XSync(d, False); usleep(200000);
    GLXContext c = glXCreateContext(d, vi, NULL, True);
    if (!c || !glXMakeCurrent(d, win, c)) return 5;
    glClearColor(0, 0, 1, 1); glClear(GL_COLOR_BUFFER_BIT); glXSwapBuffers(d, win); XSync(d, False);
    printf("one picture | %s\n", (const char *) glGetString(GL_RENDERER)); fflush(stdout);
    signal(SIGUSR1, handler);
    armed = 1; XSync(d, False);
    return 6;
}

int main(void)
{
    int status = 0, gone = 0, ms = 0;
    shared = mmap(NULL, sizeof *shared, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    pid_t pid = fork();
    if (!pid) { prctl(PR_SET_PTRACER, PR_SET_PTRACER_ANY); exit(program()); }
    for (int t = 0; t < 20000 && ms < 2000 && !gone; t++) {
        usleep(1000); ms += shared->reached;
        gone = waitpid(pid, &status, WNOHANG) == pid;
    }
    if (!gone) {
        char gdb[128]; snprintf(gdb, sizeof gdb, "gdb -q -batch -p %d -ex 'thread apply all bt' 2>&1", (int) pid);
        if (getenv("HANGSTACK") && system(gdb)) printf("no stack: gdb failed\n");
        kill(pid, SIGKILL); waitpid(pid, NULL, 0);
        if (shared->in) { printf("HANGS in XESetCloseDisplay(), called by %s\n", shared->caller); return 1; }
        printf("HANGS elsewhere\n"); return 2;
    }
    if (WIFEXITED(status) && !WEXITSTATUS(status) && shared->reached) { printf("ended with 0\n"); return 0; }
    printf("ended by itself, not as expected: wait status 0x%x, the moment %s\n", (unsigned) status, shared->reached ? "came" : "did not come");
    return 2;
}
