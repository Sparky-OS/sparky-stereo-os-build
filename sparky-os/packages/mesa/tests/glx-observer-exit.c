/* glx-observer-exit.c: every way a program with a stereo window ends, against the thread that follows the window (0027).
 *
 * GLX keeps a thread, the observer, on an X connection of its own from the first stereo swap. libglvnd unloads libGLX_mesa
 * while the process ends and when a program closes libGL, also with the X display still open. A thread that comes back from
 * its 100 ms poll() after that runs unmapped code; an end that waits for a thread, a lock or a reply that never comes hangs.
 * Each case runs in a process of its own. It passes when that process ends with exit 0 within 2 s of the moment its end was
 * asked for, when GLX said that it left the observer behind in CASE=stuck and in no other case, and when the thread's
 * signal mask is what it was before after each path of GLX that blocks signals: the first stereo picture, a close, the end.
 * In the cases of a signal its handler must have run.
 *
 *   glx-observer-exit            every case, one after the other; exit 0 when all pass, 1 when one fails, 3 when none
 *                                fails and one was not judged (OUTSIDE or NOT REACHED)
 *   CASE=name glx-observer-exit  one case
 *   HANGSTACK=1                  the stacks of a case that hangs, taken with gdb before it is killed
 *   SIGNALUS=n                   with the two signal-exiting cases: nothing is forced or slowed, another process sends the
 *                                signal n microseconds after the end was asked for
 * A window that is not followed must be shown flat: its declaration is gone, and its picture is the left view alone, in the
 * frame of that moment and in the next ones. GLX says so once, with its reason, and neither waits for the compositor nor
 * gives the advice for a failed pair (NOT_TAKEN and GENERAL below).
 * What shows that the cases can fail, on a build that is right:
 *   NOSHUT=1                     takes shutdown() away from GLX: grab, grab-closed and grab-other must fail
 *   KEEPMASK=1                   GLX blocks signals and, from its first wait for the observer on, does not restore the mask:
 *                                every case must fail that is not OUTSIDE, but for signal-creating, which has no observer
 *   QUIET=text                   GLX's messages with that text are not printed. With "the display is closed" fork-closing and
 *                                fork-closing-whole must fail, with "did not start" fork-new-window, fork-next-windows and
 *                                exiting-new-window must
 *   HANGGLX=1                    libGLX_mesa itself never comes back in the forked child, before its first picture:
 *                                fork-new-window must FAIL and not say OUTSIDE
 *   CHILDSIGNAL=n                the child of fork-closing-whole ends by signal n where the driver takes the screen: it must
 *                                FAIL, by the name of that signal
 *
 * The program goes on after libGL is closed (400 ms more):
 *   close                libGL closed with the display open
 *   two-windows          the same with two stereo windows
 *   two-displays         the same with a stereo window on each of two displays
 *   reload               the display left open, libGL closed, loaded again and used on a second display, closed again
 *   fork                 a forked child, which has no observer, calls exit(); then the parent as in close
 *   closed               CONTROL: XCloseDisplay() before libGL is closed, the ordinary end; no build has failed it
 * The program ends:
 *   return               returns from main() with the display and the context as they are
 *   window-destroyed     the same after its window was destroyed
 *   one-display-closed   the same with two displays, one of them closed
 *   other-thread         exit() from another thread while main() waits
 *   signal-idle          a signal handler calls exit() while main() waits
 *   signal-drawing       the same while main() draws
 *   grab                 returns while this process holds the X server grabbed and the observer waits for a reply
 *   grab-closed          XCloseDisplay() under that grab, then the end
 *   grab-other           CONTROL: as grab, and another process holds the grab; no build has failed it, NOSHUT=1 does
 *   grab-other-closed    as grab-closed, and another process holds the grab: XCloseDisplay() asks the server for a reply of
 *                        its own before it comes to GLX, and gets none while the grab lasts. That is told as OUTSIDE
 *                        These four need an X server whose grab holds the other connections: Xvfb's does, that of Xwayland
 *                        under KWin does not, and there the case says NOT REACHED
 * The signal comes at the worst moment, which the program makes certain by standing in for a function GLX calls:
 *   signal-creating      CONTROL: while GLX opens the observer's connection; no build has failed it
 *   signal-declaring     while main() waits for a reply inside the declaration of its window, the observer's lock held
 *   signal-closing       there too, and the handler calls XCloseDisplay() before exit()
 *   signal-on-observer   main() has the signal blocked, so it goes to the observer if that takes signals, its lock held
 *   signal-exiting       main() returned and GLX's exit handler waits for the observer, the lock of the list of observers
 *                        held; the handler calls XCloseDisplay() and exit()
 *   signal-exiting-exit  the same, the handler calls exit() only. glibc's join holds a lock of its own for a moment, the one
 *                        of its thread stacks, and Mesa's util_queue joins its threads after GLX: the second exit() waits
 *                        there. Seen with SIGNALUS; here a lock of the test's own stands for glibc's, taken by both joins
 *   fork-closing         a child is forked while another thread closes a display and holds that lock; the child closes its
 *                        own display, where GLX must give up after its bound and say that the list was in use, and calls
 *                        exit(), where GLX's exit handler must do the same with its own sentence. This goes as far as
 *                        GLX's part: the child calls exit() where GLX hands the screen to the driver, and is gone where
 *                        util_queue waits, because the driver's screen and util_queue wait for threads of theirs that a
 *                        child does not have, and NVIDIA's driver in a child disturbs the parent
 *   fork-closing-whole   the same with nothing cut short, up to the child's XCloseDisplay(): after GLX's second the driver
 *                        waits there for ever, on llvmpipe for a thread of the parent's. That is told as OUTSIDE when the
 *                        innermost library that waits is the driver's, the C library's and this program's functions aside
 *   fork-new-window      a child is forked at that moment and draws the first stereo picture of a display of its own: it is
 *                        drawn within the bound, flat, and GLX says once why. A driver that crashes or waits in the child
 *                        before it has a context there is told as OUTSIDE, by the same rule. llvmpipe gives the child a
 *                        context, so there it is a failure
 *   fork-next-windows    the same, and the child goes on: a second stereo window on that display and a third on another one.
 *                        Neither waits for the list again, each display has its one message
 *   cancelled-closing    a thread is cancelled while it closes a display and holds that lock; then the first stereo picture
 *                        of another display: it is drawn within the bound. GLX gives the lock back; a build that only gives
 *                        up says so
 *   exiting-new-window   the first stereo pictures of a display in an exit handler of the program's that runs after GLX's:
 *                        they are drawn flat, and GLX says once that the program is ending
 *   exiting-shown-display  the same on the display whose window had an observer until then
 *   exiting-own-window   the same with a stereo window that no other window holds. There is nothing to follow: it stays
 *                        declared, and nothing is said
 * The observer fails while the program lives (then the end, as in return):
 *   no-entry             no memory for the entry of a new window: it is flat, said once
 *   no-watch             no memory for the watch on a new window: said once, and the window keeps its two pictures. It then
 *                        moves into another window, unseen by the observer: it is flat, said once
 *   list-refused         the window that holds the new one has a property of another type where the list belongs, so it is
 *                        not listed: flat, said once
 *   connection-lost      the observer's connection ends: said once, by the observer. The window keeps its two pictures; two
 *                        new windows are flat, said once for both. The first one leaves the screen, comes back and is
 *                        still in 3D; then it moves into another window: flat too
 * The observer never comes back:
 *   stuck                the end leaves it behind and says so
 *
 * The program's own definitions of a few library functions stand in for the libraries' (-rdynamic):
 *   dlclose()            libglvnd's calls take 250 ms longer, as with a driver that takes its time to close, so that an
 *                        observer that was left running is certain to come back into unmapped code
 *   pthread_join(), pthread_tryjoin_np()  tell which library waits for a thread; in the forked child, which has none, GLX
 *                        may not wait at all. Mesa's own util_queue does wait there, for ever: that is told and not judged
 *   driDestroyScreen()   GLX's part of a display's close is done: where the child of fork-closing calls exit()
 *   XESetCloseDisplay()  libglvnd calls it at the end of a process, and libX11 takes the display's lock in it. A signal
 *                        handler that interrupted an X call of main() waits there for ever; glx-exit-in-x-call.c shows it
 *                        with one picture. In CASE=signal-drawing that comes by chance: it is told as OUTSIDE
 *   shutdown(), pthread_sigmask(), vfprintf(), fprintf()  NOSHUT, KEEPMASK and QUIET above
 *   XGetXCBConnection()  HANGGLX above
 *   calloc()             no-entry and no-watch
 *   write()              the cancellation of cancelled-closing arrives in the one of GLX's join
 *   xcb_wait_for_reply(), xcb_wait_for_reply64()  tell that libX11 waits for a reply
 *   xcb_get_input_focus_reply(), xcb_connect(), xcb_poll_for_event(), xcb_query_tree_reply()  the moments above
 *
 *   cc -O1 -Wall -Wextra -Werror -rdynamic -o glx-observer-exit glx-observer-exit.c -lX11 -ldl -lpthread
 */
#define _GNU_SOURCE
#include <GL/gl.h>
#include <GL/glx.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/Xatom.h>
#include <dlfcn.h>
#include <execinfo.h>
#include <pthread.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static const char *const cases[] = {
    "close", "two-windows", "two-displays", "reload", "fork", "closed",
    "return", "window-destroyed", "one-display-closed", "other-thread", "signal-idle", "signal-drawing", "grab",
    "grab-closed", "grab-other", "grab-other-closed", "signal-creating", "signal-declaring", "signal-closing",
    "signal-on-observer", "signal-exiting", "signal-exiting-exit", "fork-closing", "fork-closing-whole", "fork-new-window",
    "fork-next-windows", "cancelled-closing", "exiting-new-window", "exiting-shown-display", "exiting-own-window",
    "no-entry", "no-watch", "list-refused", "connection-lost", "stuck",
};

/* what the case's process tells the one that judges it */
static struct shared {
    volatile double asked;                 /* when the end was asked for */
    volatile int reached;                  /* the moment the case is about was there */
    volatile int display_lock;             /* libglvnd is in XESetCloseDisplay(), which takes the display's lock */
    char waits[128];                       /* the library a pthread_join() is waiting in */
    char child_waits[128];                 /* the same in the forked child */
    volatile int child_glx, child_status;  /* GLX waited for a thread in the child; the child's end */
    volatile int forked;                   /* the child has ended: the thread may go on */
    volatile double child_closed;          /* what GLX's part of XCloseDisplay() took in the child */
    volatile long child_from, child_to;    /* where the child's messages stand in stderr */
    volatile int child_queue;              /* util_queue wanted to wait for a thread of the parent's in the child */
    volatile double child_ended;
    volatile double child_asked;           /* when the child asked for the close of its display */
    volatile int x_waits, glx_closes;      /* libX11 waits for a reply; GLX's own part of a close or an end was reached */
    volatile double drew;                  /* what the first stereo picture took that the case is about */
    volatile int handled;                  /* the signal's handler ran */
    volatile int mask_end, child_mask;     /* the mask was looked at after the end's part of GLX; after the child's close */
    char mask_lost[64];                    /* where signals stayed blocked */
    volatile int child_driver;             /* GLX's part of the child's close is done, the driver has the screen */
    volatile int child_draws;              /* the child has a context and draws: GLX's declaration comes in this swap */
    char child_stack[256];                 /* the libraries on the child's stack when it crashed, or when it was asked */
    volatile int stack_asked, child_killed;/* the child was asked for its stack because it waits; it was ended for that */
    volatile int software;                 /* the program draws on llvmpipe */
    volatile double took[4];               /* what the picture of each window took that is looked at */
    struct look { volatile int looked, declared, left_only; } looks[4], kept;   /* those windows; the one shown before */
} *shared;
static char shared_fd[12];
static const char *name;
static pthread_t main_thread;
static int in_child, armed;                /* armed: the next call that fits is the moment */
static Display *shown;
static struct timespec long_time = { 3600, 0 };
static sigset_t mask_before;               /* the mask every thread of the program has outside GLX */

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static int is(const char *c) { return !strcmp(name, c); }
static void asked(void) { if (!shared->asked) shared->asked = now(); }

static void check_mask(const char *after)
{
    sigset_t m;
    pthread_sigmask(SIG_BLOCK, NULL, &m);
    for (int s = 1; s < NSIG; s++)
        if (sigismember(&m, s) != sigismember(&mask_before, s) && !shared->mask_lost[0])
            snprintf(shared->mask_lost, sizeof shared->mask_lost, "%s (signal %d)", after, s);
}
/* The forked child: where a driver crashes in it, and where it waits when the parent asks. SIGSEGV is for both: GLX's and
 * Mesa's threads and paths leave it open. */
static void crashed(int signal)
{
    void *at[32]; int n = backtrace(at, 32);
    for (int i = 2; i < n; i++) {   /* after this function and the signal's frame */
        Dl_info l = { 0 }; const char *s = dladdr(at[i], &l) && l.dli_fname ? strrchr(l.dli_fname, '/') : NULL;
        size_t have = strlen(shared->child_stack);
        s = s ? s + 1 : l.dli_fname ? l.dli_fname : "?";
        if (!strstr(shared->child_stack, s)) snprintf(shared->child_stack + have, sizeof shared->child_stack - have, "%s%s", have ? " < " : "", s);
    }
    if (shared->stack_asked) { shared->stack_asked = 2; return; }
    _exit(128 + signal);
}
static void child_tells(void) { void *warm[2]; backtrace(warm, 2); signal(SIGSEGV, crashed); }

/* the innermost library of that stack: the C library waits for others, and this program's functions stand for others' */
static const char *innermost(void)
{
    static char list[256], *save;
    snprintf(list, sizeof list, "%s", shared->child_stack);
    for (char *s = strtok_r(list, " <", &save); s; s = strtok_r(NULL, " <", &save))
        if (strncmp(s, "libc.so", 7) && strncmp(s, "ld-linux", 8) && strncmp(s, "linux-", 6) && strncmp(s, "glx-observer-exit", 17)) return s;
    return "";
}
static int driver(const char *library)
{
    static const char *const names[] = { "libgallium", "libvulkan_", "libnvidia", "libGLX_nvidia", "libdrm", "libLLVM" };
    for (unsigned i = 0; i < sizeof names / sizeof *names; i++) if (!strncmp(library, names[i], strlen(names[i]))) return 1;
    return 0;
}
/* the program's first exit handler: it runs after GLX's */
static void at_end(void) { check_mask("the end"); if (!in_child) shared->mask_end = 1; }

static const char *library(void *address)
{
    Dl_info i;
    if (!dladdr(address, &i) || !i.dli_fname) return "?";
    const char *s = strrchr(i.dli_fname, '/');
    return s ? s + 1 : i.dli_fname;
}
static int from_glx(void *address) { return !!strstr(library(address), "GLX_mesa"); }
#define CALLER __builtin_return_address(0)
#define REAL(f) static __typeof__(&f) real; if (!real) real = (__typeof__(&f)) dlsym(RTLD_NEXT, #f)

int dlclose(void *handle)
{
    REAL(dlclose);
    int glvnd = !strncmp(library(CALLER), "libGLX.so", 9), rc = real(handle);
    if (glvnd && !getenv("SIGNALUS")) usleep(250000);
    return rc;
}

static void moment(int signal) { armed = 0; shared->reached = 1; asked(); if (signal) raise(signal); }

/* GLX waits for its observer: what the cases do there */
static void glx_joins(void)
{
    shared->glx_closes = 1;
    if (in_child) { shared->child_glx = 1; return; }
    if (!armed) return;
    if (!strncmp(name, "fork-", 5) && !pthread_equal(pthread_self(), main_thread)) {
        armed = 0; shared->reached = 1;
        while (!shared->forked) usleep(1000);
    } else if (!strncmp(name, "signal-exiting", 14) && !getenv("SIGNALUS")) moment(SIGUSR1);
}

static pthread_mutex_t stack_lock = PTHREAD_MUTEX_INITIALIZER;   /* CASE=signal-exiting-exit: for the lock inside glibc's joins */
static void lock_stacks(int on)
{
    if (!is("signal-exiting-exit") || getenv("SIGNALUS") || !pthread_equal(pthread_self(), main_thread)) return;
    if (on) pthread_mutex_lock(&stack_lock); else pthread_mutex_unlock(&stack_lock);
}

int pthread_join(pthread_t thread, void **result)
{
    REAL(pthread_join);
    char *waits = in_child ? shared->child_waits : shared->waits;
    if (from_glx(CALLER)) glx_joins();
    snprintf(waits, sizeof shared->waits, "%s", library(CALLER));
    if (in_child && is("fork-closing") && strstr(waits, "libgallium")) {
        waits[0] = 0;
        shared->child_queue = 1; _exit(0);
    }
    lock_stacks(1);
    int rc = real(thread, result);
    lock_stacks(0);
    waits[0] = 0;
    return rc;
}

void driDestroyScreen(void *screen)
{
    static void (*real)(void *);
    Dl_info i;
    void *glx;
    if (in_child && is("fork-closing") && !shared->child_closed) {
        shared->child_closed = now() - shared->child_asked; check_mask("the child's close"); shared->child_mask = 1; exit(0);
    }
    if (in_child) shared->child_driver = 1;
    if (in_child && getenv("CHILDSIGNAL")) raise(atoi(getenv("CHILDSIGNAL")));
    if (!real && dladdr(CALLER, &i) && (glx = dlopen(i.dli_fname, RTLD_LAZY | RTLD_NOLOAD))) real = (void (*)(void *)) dlsym(glx, "driDestroyScreen");
    if (!real) { fprintf(stderr, "no driDestroyScreen()\n"); _exit(3); }
    real(screen);
}

int pthread_tryjoin_np(pthread_t thread, void **result)
{
    REAL(pthread_tryjoin_np);
    lock_stacks(1);
    if (from_glx(CALLER)) glx_joins();
    int rc = real(thread, result);
    lock_stacks(0);
    return rc;
}

void *XESetCloseDisplay(Display *d, int extension, void *f);
void *XESetCloseDisplay(Display *d, int extension, void *f)
{
    REAL(XESetCloseDisplay);
    shared->display_lock++;
    void *old = real(d, extension, f);
    shared->display_lock--;
    return old;
}

int shutdown(int fd, int how)
{
    REAL(shutdown);
    return getenv("NOSHUT") && from_glx(CALLER) ? 0 : real(fd, how);
}

int pthread_sigmask(int how, const sigset_t *set, sigset_t *old)
{
    REAL(pthread_sigmask);
    return getenv("KEEPMASK") && shared->glx_closes && how == SIG_SETMASK && from_glx(CALLER) ? 0 : real(how, set, old);
}

static int quiet(const char *format) { const char *q = getenv("QUIET"); return q && strstr(format, q); }
int vfprintf(FILE *f, const char *format, va_list a) { REAL(vfprintf); return quiet(format) ? 0 : real(f, format, a); }
int __vfprintf_chk(FILE *f, int flag, const char *format, va_list a);
int __vfprintf_chk(FILE *f, int flag, const char *format, va_list a) { REAL(__vfprintf_chk); return quiet(format) ? 0 : real(f, flag, format, a); }

int fprintf(FILE *f, const char *format, ...);
int __fprintf_chk(FILE *f, int flag, const char *format, ...);
#define PRINT(...) { \
    char line[4096]; va_list a; __VA_ARGS__; vsnprintf(line, sizeof line, format, a); va_end(a); \
    return quiet(line) ? 0 : fputs(line, f) < 0 ? -1 : (int) strlen(line); \
}
int fprintf(FILE *f, const char *format, ...) PRINT(va_start(a, format))
int __fprintf_chk(FILE *f, int flag, const char *format, ...) PRINT((void) flag; va_start(a, format))

/* no-entry, no-watch: GLX's declaration asks for the input focus, then for memory for the entry and for the watch */
void *__libc_calloc(size_t n, size_t size);
static __thread int memory;                /* the next calloc() of GLX's that is counted down to fails */
void *calloc(size_t n, size_t size)
{
    if (memory && from_glx(CALLER) && !--memory) { shared->reached = 1; return NULL; }
    return __libc_calloc(n, size);
}

ssize_t write(int fd, const void *bytes, size_t n)
{
    REAL(write);
    if (armed && is("cancelled-closing") && from_glx(CALLER) && !pthread_equal(pthread_self(), main_thread)) {
        armed = 0; shared->reached = 1; pthread_cancel(pthread_self());
    }
    return real(fd, bytes, n);
}

struct xcb_connection_t;
struct cookie { unsigned int sequence; };
static struct xcb_connection_t *observer;  /* the last connection GLX has opened */
struct xcb_connection_t *XGetXCBConnection(Display *d);
struct xcb_connection_t *XGetXCBConnection(Display *d)
{
    static struct xcb_connection_t *(*real)(Display *);
    if (!real) real = (struct xcb_connection_t *(*)(Display *)) dlsym(dlopen("libX11-xcb.so.1", RTLD_LAZY), "XGetXCBConnection");
    if (in_child && getenv("HANGGLX") && from_glx(CALLER)) for (;;) nanosleep(&long_time, NULL);
    return real(d);
}
struct xcb_connection_t *xcb_connect(const char *display, int *screen);
void *xcb_get_input_focus_reply(struct xcb_connection_t *c, struct cookie k, void **e);
void *xcb_query_tree_reply(struct xcb_connection_t *c, struct cookie k, void **e);
void *xcb_poll_for_event(struct xcb_connection_t *c);

void *xcb_wait_for_reply(struct xcb_connection_t *c, unsigned int request, void **e);
void *xcb_wait_for_reply64(struct xcb_connection_t *c, uint64_t request, void **e);
#define WAIT_FOR_REPLY(f, type) \
void *f(struct xcb_connection_t *c, type request, void **e) \
{ \
    REAL(f); \
    int xlib = !strncmp(library(CALLER), "libX11.so", 9) && pthread_equal(pthread_self(), main_thread) && !in_child; \
    shared->x_waits += xlib; \
    void *reply = real(c, request, e); \
    shared->x_waits -= xlib; \
    return reply; \
}
WAIT_FOR_REPLY(xcb_wait_for_reply, unsigned int)
WAIT_FOR_REPLY(xcb_wait_for_reply64, uint64_t)

struct xcb_connection_t *xcb_connect(const char *display, int *screen)
{
    REAL(xcb_connect);
    int glx = from_glx(CALLER);
    if (armed && is("signal-creating") && glx) moment(SIGUSR1);
    struct xcb_connection_t *c = real(display, screen);
    if (glx) observer = c;
    return c;
}

void *xcb_get_input_focus_reply(struct xcb_connection_t *c, struct cookie k, void **e)
{
    REAL(xcb_get_input_focus_reply);
    if (armed && (is("signal-declaring") || is("signal-closing")) && from_glx(CALLER)) moment(SIGUSR1);
    if (armed && (is("no-entry") || is("no-watch")) && from_glx(CALLER)) { armed = 0; memory = is("no-entry") ? 1 : 2; }
    return real(c, k, e);
}

void *xcb_query_tree_reply(struct xcb_connection_t *c, struct cookie k, void **e)
{
    REAL(xcb_query_tree_reply);
    int waits = armed && !strncmp(name, "grab", 4) && !pthread_equal(pthread_self(), main_thread);
    if (waits) shared->reached = 1;
    void *reply = real(c, k, e);
    if (waits && reply) shared->reached = 0;   /* the grab did not hold it */
    return reply;
}

void *xcb_poll_for_event(struct xcb_connection_t *c)
{
    REAL(xcb_poll_for_event);
    if (armed && from_glx(CALLER) && !pthread_equal(pthread_self(), main_thread)) {
        if (is("stuck")) { moment(0); for (;;) nanosleep(&long_time, NULL); }
        if (is("signal-on-observer")) { moment(0); kill(getpid(), SIGUSR1); usleep(100000); }
    }
    return real(c);
}

#define FUNCTIONS(F) F(glXChooseVisual) F(glXCreateContext) F(glXMakeCurrent) F(glXSwapBuffers) F(glDrawBuffer) \
    F(glClearColor) F(glClear) F(glGetString) F(glFinish)
#define DECLARE(f) static __typeof__(&f) p_##f;
#define LOAD(f) if (!(p_##f = (__typeof__(&f)) dlsym(gl, #f))) { printf("no " #f "\n"); exit(2); }
FUNCTIONS(DECLARE)
static void *gl;

static void load(void)
{
    gl = dlopen("libGL.so.1", RTLD_NOW | RTLD_LOCAL);
    if (!gl) { printf("%s\n", dlerror()); exit(2); }
    FUNCTIONS(LOAD)
}

static void draw(Display *d, Window w)
{
    p_glDrawBuffer(GL_BACK_LEFT); p_glClearColor(1, 0, 0, 1); p_glClear(GL_COLOR_BUFFER_BIT);
    p_glDrawBuffer(GL_BACK_RIGHT); p_glClearColor(0, 0, 1, 1); p_glClear(GL_COLOR_BUFFER_BIT);
    p_glXSwapBuffers(d, w);
}

static void late_windows(void);
static int timed;                          /* the next first picture is the one the case is about */
static int own;                            /* the next stereo window is the top-level window itself */

/* whether the window is declared as stereo, and whether its picture is the left view (red) from side to side */
static void look(Display *d, Window w, struct look *l)
{
    Atom type; int format; unsigned long n, after; unsigned char *v = NULL;
    p_glFinish(); XSync(d, False);
    l->declared = XGetWindowProperty(d, w, XInternAtom(d, "_KDE_NET_WM_STEREO_CONTENT", False), 0, 1, False, AnyPropertyType, &type, &format, &n, &after, &v) == Success && type != None;
    if (v) XFree(v);
    XWindowAttributes a; XGetWindowAttributes(d, w, &a);
    XImage *i = XGetImage(d, w, 0, a.height / 2, a.width, 1, AllPlanes, ZPixmap);
    l->left_only = !!i;
    for (int x = 0; i && x < a.width; x++)
        if ((XGetPixel(i, x, 0) & i->red_mask) != i->red_mask || (XGetPixel(i, x, 0) & i->blue_mask)) l->left_only = 0;
    if (i) XDestroyImage(i);
    l->looked = 1;
}
/* window number n that must not be followed: how it is after its first picture, and after three more */
static Window window(Display *d, Window *top, int arm);
static Window late;
static void flat_window(Display *d, Window *top, int n, int arm)
{
    struct look first, *l = &shared->looks[n];
    double from = now();
    late = window(d, top, arm);
    shared->took[n] = shared->drew ? shared->drew : now() - from; shared->drew = shared->took[0];
    shared->asked = 0;   /* the time to end begins later */
    look(d, late, &first);
    for (int i = 0; i < 3; i++) draw(d, late);
    look(d, late, l);
    l->declared |= first.declared; l->left_only &= first.left_only;
}

/* a stereo child of a top-level window of its own, current and drawn once: it stays declared on every X server */
static Window window(Display *d, Window *top, int arm)
{
    int att[] = { GLX_RGBA, GLX_DOUBLEBUFFER, GLX_STEREO, None };
    XVisualInfo *vi = p_glXChooseVisual(d, DefaultScreen(d), att);
    if (!vi) { printf("NO-CONFIG\n"); exit(4); }
    XSetWindowAttributes a; memset(&a, 0, sizeof a);
    a.colormap = XCreateColormap(d, RootWindow(d, vi->screen), vi->visual, AllocNone);
    *top = XCreateWindow(d, RootWindow(d, vi->screen), 50, 50, 420, 340, 0, vi->depth, InputOutput, vi->visual, CWColormap | CWBorderPixel, &a);
    Window w = own ? *top : XCreateWindow(d, *top, 10, 10, 400, 320, 0, vi->depth, InputOutput, vi->visual, CWColormap | CWBorderPixel, &a);
    if (is("list-refused") && timed)
        XChangeProperty(d, *top, XInternAtom(d, "_KDE_NET_WM_STEREO_CONTENT_CHILDREN", False), XA_STRING, 8, PropModeReplace, (unsigned char *) "taken", 5);
    XMapWindow(d, w); XMapWindow(d, *top); XSync(d, False); usleep(500000);
    GLXContext ctx = p_glXCreateContext(d, vi, NULL, True);
    if (!ctx || !p_glXMakeCurrent(d, w, ctx)) { printf("NO-CONTEXT\n"); exit(5); }
    /* after GLX's own exit handler, before that of util_queue, which the context has registered */
    if (!strncmp(name, "exiting-", 8) && !shared->reached) atexit(late_windows);
    armed = arm;
    double from = now();
    if (in_child) shared->child_draws = 1;
    if (timed && !in_child) shared->asked = from;
    draw(d, w);
    if (timed) shared->drew = now() - from;
    timed = 0;
    check_mask("the first stereo picture");
    return w;
}

static Display *display(void)
{
    Display *d = XOpenDisplay(NULL);
    if (!d) { printf("NO-DISPLAY\n"); exit(2); }
    return d;
}

static void close_checked(Display *d) { XCloseDisplay(d); check_mask("the close of a display"); }
static void handler(int signal)
{
    asked(); shared->handled = 1; sigaddset(&mask_before, signal);
    if (is("signal-closing") || is("signal-exiting")) close_checked(shown);
    exit(0);
}
static void *close_display(void *d) { close_checked(d); return NULL; }

/* the exiting cases: two windows, for GLX says it once for a display */
static void late_windows(void)
{
    Window top, top2; Display *e = is("exiting-shown-display") ? shown : display();
    shared->reached = 1; timed = 1; own = is("exiting-own-window");
    flat_window(e, &top, 0, 0); if (!own) { timed = 1; flat_window(e, &top2, 1, 0); }
    shared->asked = now();
}

/* another client: takes the grab when it is told a window, moves that window and says so; it lives as long as this process */
static int other[2], done[2];
static void other_client(void)
{
    Window w; char b = 0;
    if (pipe(other) || pipe(done)) exit(2);
    if (fork()) { close(other[0]); close(done[1]); return; }
    close(other[1]); close(done[0]);
    Display *d = XOpenDisplay(NULL);
    if (!d || read(other[0], &w, sizeof w) != sizeof w) _exit(1);
    XGrabServer(d); XReparentWindow(d, w, DefaultRootWindow(d), 5, 5); XSync(d, False);
    if (write(done[1], &b, 1) != 1 || read(other[0], &b, 1)) _exit(1);
    _exit(0);
}
static void *other_thread(void *p) { usleep(200000); asked(); exit(0); return p; }

static int close_and_live(void)
{
    asked(); dlclose(gl); check_mask("the close of libGL");
    printf("libGL closed, libGLX_mesa %s\n", dlopen("libGLX_mesa.so.0", RTLD_NOW | RTLD_NOLOAD) ? "still loaded" : "unloaded");
    usleep(400000);
    printf("alive\n");
    return 0;
}

/* The programs that end: libGL is there from their start, as in a program linked with it. Measured without the fix: such a
 * program ends on the signal on NVIDIA through zink; one that loaded libGL itself did not, nor did either on llvmpipe, where
 * the code is still there at the end. */
static int linked(const char *c)
{
    return !strcmp(c, "return") || !strcmp(c, "window-destroyed") || !strcmp(c, "one-display-closed") ||
           !strcmp(c, "other-thread") || !strncmp(c, "signal-", 7) || !strncmp(c, "grab", 4) || !strcmp(c, "stuck") ||
           !strncmp(c, "fork-", 5) || !strcmp(c, "cancelled-closing") || !strncmp(c, "exiting-", 8) || !strncmp(c, "no-", 3) ||
           !strcmp(c, "list-refused") || !strcmp(c, "connection-lost");
}

static void stacks(pid_t pid)
{
    char gdb[128]; snprintf(gdb, sizeof gdb, "gdb -q -batch -p %d -ex 'thread apply all bt' 2>&1", (int) pid);
    if (getenv("HANGSTACK") && system(gdb)) printf("no stack: gdb failed\n");
}

/* an alarm would not do: GLX waits with the signals blocked */
static void wait_for_child(pid_t pid)
{
    for (double from = now(), most = is("fork-next-windows") ? 15 : 6; now() - from < most;) {
        if (waitpid(pid, (int *) &shared->child_status, WNOHANG) == pid) return;
        usleep(1000);
    }
    stacks(pid);
    shared->stack_asked = 1; syscall(SYS_tgkill, pid, pid, SIGSEGV);   /* its first thread, the one that waits */
    for (int i = 0; i < 1000 && shared->stack_asked == 1; i++) usleep(1000);
    shared->child_killed = 1; kill(pid, SIGKILL); waitpid(pid, (int *) &shared->child_status, 0);
}

static int run(void)
{
    int worst = is("signal-creating") || is("signal-declaring") || is("signal-closing");
    Window top, top2;
    main_thread = pthread_self();
    pthread_sigmask(SIG_BLOCK, NULL, &mask_before); atexit(at_end);
    signal(SIGUSR1, handler);
    if (!strncmp(name, "grab-other", 10)) other_client();
    load();
    Display *d = shown = display();
    Window w = window(d, &top, worst);
    const char *renderer = (const char *) p_glGetString(GL_RENDERER);
    printf("swapped | %s\n", renderer); shared->software = !strncmp(renderer, "llvmpipe", 8);
    usleep(250000);   /* the observer is in its wait */
    if (worst) return 6;
    if (is("return")) { asked(); return 0; }
    if (is("window-destroyed")) { p_glXMakeCurrent(d, None, NULL); XDestroyWindow(d, top); XSync(d, False); usleep(150000); asked(); return 0; }
    if (is("other-thread")) { pthread_t t; pthread_create(&t, NULL, other_thread, NULL); for (;;) nanosleep(&long_time, NULL); }
    if (is("signal-idle")) { asked(); raise(SIGUSR1); }
    if (is("signal-drawing")) {
        if (!fork()) { usleep(300000); kill(getppid(), SIGUSR1); _exit(0); }
        for (;;) draw(d, w);
    }
    if (is("signal-on-observer")) {
        sigset_t one; sigemptyset(&one); sigaddset(&one, SIGUSR1); pthread_sigmask(SIG_BLOCK, &one, NULL);
        armed = 1; usleep(600000);
        pthread_sigmask(SIG_UNBLOCK, &one, NULL);
        return 6;
    }
    if (is("stuck")) { armed = 1; usleep(300000); shared->asked = now(); return 0; }
    if (!strncmp(name, "signal-exiting", 14)) {
        const char *us = getenv("SIGNALUS");
        armed = 1; usleep(150000);
        if (us) {
            int p[2]; char b = 0;
            if (pipe(p)) return 2;
            if (!fork()) {
                if (read(p[0], &b, 1) != 1) _exit(1);
                for (double until = now() + atoi(us) / 1e6; now() < until;) {}
                kill(getppid(), SIGUSR1); _exit(0);
            }
            usleep(20000); shared->reached = 1;
            if (write(p[1], &b, 1) != 1) return 2;
        }
        asked(); return 0;
    }
    if (!strncmp(name, "grab-other", 10)) {
        char b; armed = 1;
        if (write(other[1], &w, sizeof w) != sizeof w || read(done[0], &b, 1) != 1) return 2;
        usleep(250000); asked();
        if (is("grab-other-closed")) { close_checked(d); printf("display closed\n"); }
        return 0;
    }
    if (!strncmp(name, "exiting-", 8)) return 0;   /* on with late_windows() */
    if (is("list-refused")) { shared->reached = 1; timed = 1; flat_window(d, &top2, 0, 0); timed = 0; shared->asked = now(); return 0; }
    if (is("no-entry")) { timed = 1; flat_window(d, &top2, 0, 1); shared->asked = now(); return 0; }
    if (is("no-watch")) {
        Window v = window(d, &top2, 1); for (int i = 0; i < 3; i++) draw(d, v);
        look(d, v, &shared->kept);
        usleep(150000); XReparentWindow(d, v, top, 5, 5); XRaiseWindow(d, v); XSync(d, False); usleep(300000);
        for (int i = 0; i < 6; i++) draw(d, v);
        look(d, v, &shared->looks[0]); shared->took[0] = 0.001; shared->asked = now(); return 0;
    }
    if (is("connection-lost")) {
        shared->reached = 1; int (*fd)(struct xcb_connection_t *) = (int (*)(struct xcb_connection_t *)) dlsym(RTLD_DEFAULT, "xcb_get_file_descriptor");
        shutdown(fd(observer), SHUT_RDWR); usleep(400000);
        for (int i = 0; i < 3; i++) draw(d, w);
        look(d, w, &shared->kept);
        timed = 1; flat_window(d, &top2, 0, 0); timed = 1; flat_window(d, &top2, 1, 0); timed = 0;
        XUnmapWindow(d, top); XSync(d, False); usleep(400000); draw(d, w);
        XMapRaised(d, top); XSync(d, False); usleep(500000);
        for (int i = 0; i < 6; i++) draw(d, w);
        struct look back; look(d, w, &back); shared->kept.declared &= back.declared;
        XReparentWindow(d, w, top2, 5, 5); XRaiseWindow(d, w); XSync(d, False); usleep(300000);
        for (int i = 0; i < 6; i++) draw(d, w);
        look(d, w, &shared->looks[2]); shared->took[2] = 0.001;
        shared->asked = now(); return 0;
    }
    if (is("cancelled-closing")) {
        pthread_t t; void *how;
        p_glXMakeCurrent(d, None, NULL); armed = 1; pthread_create(&t, NULL, close_display, d); pthread_join(t, &how);
        if (how != PTHREAD_CANCELED) shared->reached = 0;
        timed = 1; window(display(), &top2, 0); shared->asked = now(); return 0;
    }
    if (!strncmp(name, "fork-", 5)) {
        int whole = is("fork-closing-whole"), fresh = is("fork-new-window") || is("fork-next-windows");
        pthread_t t; Display *e = fresh ? NULL : display();
        if (fresh) p_glXMakeCurrent(d, None, NULL);
        else { window(e, &top2, 0); usleep(150000); p_glXMakeCurrent(e, None, NULL); }
        armed = 1; pthread_create(&t, NULL, close_display, d);
        for (int i = 0; i < 2000 && !shared->reached; i++) usleep(1000);
        shared->child_from = lseek(2, 0, SEEK_CUR);
        pid_t pid = fork();
        if (!pid) {
            in_child = 1; prctl(PR_SET_PTRACER, PR_SET_PTRACER_ANY);
            if (fresh || whole) child_tells();
            if (fresh) {
                Display *q = display(); timed = 1; flat_window(q, &top2, 0, 0);
                if (is("fork-next-windows")) {
                    timed = 1; flat_window(q, &top2, 1, 0);
                    timed = 1; flat_window(display(), &top2, 2, 0);
                }
                _exit(0);
            }
            shared->child_asked = now(); XCloseDisplay(e); shared->child_closed = now() - shared->child_asked;
            exit(0);
        }
        wait_for_child(pid); shared->child_ended = now();
        shared->child_to = lseek(2, 0, SEEK_CUR);
        if (whole) { asked(); _exit(0); }     /* the child's wait is the row; the parent is not judged after it */
        shared->forked = 1;
        pthread_join(t, NULL); asked(); return 0;
    }
    if (is("grab") || is("grab-closed")) {
        /* the reparenting reaches the observer, whose next request waits for the grab to end */
        armed = 1; XGrabServer(d); XReparentWindow(d, w, DefaultRootWindow(d), 5, 5); XSync(d, False); usleep(250000);
        asked();
        if (is("grab-closed")) { p_glXMakeCurrent(d, None, NULL); close_checked(d); printf("display closed\n"); }
        return 0;
    }
    if (is("fork")) {
        pid_t pid = fork();
        if (!pid) { in_child = 1; alarm(3); exit(0); }
        waitpid(pid, (int *) &shared->child_status, 0);
        p_glXSwapBuffers(d, w); XSync(d, False);   /* the parent's window and observer are untouched by the child's end */
    }
    if (is("two-windows")) window(d, &top2, 0);
    if (is("two-displays")) window(display(), &top2, 0);
    if (is("one-display-closed")) {
        Display *e = display(); window(e, &top2, 0); usleep(150000);
        p_glXMakeCurrent(e, None, NULL); close_checked(e); asked(); return 0;
    }
    if (is("reload")) {
        p_glXMakeCurrent(d, None, NULL); dlclose(gl); load(); window(display(), &top2, 0); usleep(150000);
    }
    if (is("closed")) { p_glXMakeCurrent(d, None, NULL); close_checked(d); }
    return close_and_live();
}

/* GLX's sentences: each is printed by one path only */
#define NOT_ENDED "observer did not end in 1000 ms"
#define CLOSE_IN_USE "observers was in use for 1000 ms; the display is closed without it"
#define EXIT_IN_USE "observers was in use for 1000 ms; the program ends without it"
#define NOT_STARTED "observer did not start: "
#define LIST_IN_USE NOT_STARTED "the list of observers was in use"
#define ENDING NOT_STARTED "the program is ending"
#define ENDED "observer has ended: the program is ending"
#define NO_ENTRY "no memory for the entry of the window"
#define NO_WATCH "observer cannot watch window"
#define MISSED "could not watch it and missed its move"
#define UNLISTED "the window that holds it could not be told"
#define STOPPED "observer stopped: its connection to the X server ended (window"
#define STOPS "observer stopped: its connection to the X server ended; stereo windows stay as they are"
#define FLAT "is shown flat: its 3D window could not be followed to the window that holds it, so the 3D window shows the left picture alone"
/* what must not be said of a window that is not followed: the wait for the compositor, and the advice for a failed pair */
#define NOT_TAKEN "the compositor did not take the child"
#define GENERAL "Update Sparky Stereo OS and log in again"

static int says(const char *text, long from, long to, const char *what)
{
    int n = 0;
    for (const char *s = text + from; (s = strstr(s, what)) && s < text + to; s++) n++;
    return n;
}

/* n windows that are not followed, their messages in text from from to to: "is shown flat" is said times times, and each time
 * with that reason. Returns whether all of it is so. */
static int flat_judged(const char *text, long from, long to, int n, const char *why, int times, double most)
{
    int most_after_first = is("fork-next-windows");   /* its first window waits for the list, within the bound */
    int flat = says(text, from, to, FLAT), reason = says(text, from, to, why), other = says(text, from, to, NOT_TAKEN) + says(text, from, to, GENERAL), ok = 1;
    printf(", shown flat and why was said %d times for %d window%s", flat < reason ? flat : reason, n, n > 1 ? "s" : "");
    if (flat != times || reason != times) { printf(" (%d is right; \"flat\" %d, the reason %d)", times, flat, reason); ok = 0; }
    if (other) { printf(", what DOES NOT APPLY was said %d times", other); ok = 0; }
    for (int i = 0; i < n; i++) {
        struct look *l = &shared->looks[i];
        printf(", window %d %.3f s", i + 1, shared->took[i]);
        if (!l->looked) { printf(" NOT DRAWN"); ok = 0; continue; }
        if (shared->took[i] > most && (i || !most_after_first)) { printf(" WAITED"); ok = 0; }
        if (l->declared) { printf(" STILL DECLARED"); ok = 0; }
        if (!l->left_only) { printf(" NOT THE LEFT PICTURE ALONE"); ok = 0; }
        if (!l->declared && l->left_only) printf(" flat");
    }
    return ok;
}

/* 1 PASS, 0 FAIL, -1 a hang that has nothing to do with the observer, -2 the moment did not come */
static int judge(const char *c)
{
    name = c;
    memset((void *) shared, 0, sizeof *shared);
    int said = memfd_create("stderr", 0), status = 0, gone = 0;
    pid_t pid = fork();
    if (!pid) {
        dup2(said, 2); setenv("CASE", c, 1); setenv("JUDGED", shared_fd, 1);
        if (linked(c)) setenv("LD_PRELOAD", "libGL.so.1", 1);
        execl("/proc/self/exe", "glx-observer-exit", (char *) NULL); _exit(3);
    }
    double start = now(), end;
    while (!(gone = waitpid(pid, &status, WNOHANG) == pid) && now() - start < 30 && !(shared->asked && now() - shared->asked > 6)) usleep(2000);
    end = now();
    if (!gone) {
        stacks(pid); kill(pid, SIGKILL); waitpid(pid, NULL, 0);
    }
    static char text[65536];
    ssize_t n = pread(said, text, sizeof text - 1, 0); text[n > 0 ? n : 0] = 0; close(said);
    if (text[0]) printf("%s%s", text, text[strlen(text) - 1] == '\n' ? "" : "\n");
    long from = shared->child_from, to = shared->child_to, all = sizeof text;
#define PARENT_SAYS(what) (says(text, 0, from, what) + says(text, to, all, what))
#define CHILD_SAYS(what) says(text, from, to, what)
    int left = PARENT_SAYS(NOT_ENDED), in_use = PARENT_SAYS(CLOSE_IN_USE) + PARENT_SAYS(EXIT_IN_USE), not_started = PARENT_SAYS(NOT_STARTED), ok = 1;
    int needs = strstr(c, "grab") || !strncmp(c, "signal-exiting", 14) || !strncmp(c, "fork-", 5) || is("stuck") || is("signal-creating") || is("signal-declaring") || is("signal-closing") || is("signal-on-observer") || is("cancelled-closing") || !strncmp(c, "exiting-", 8) || !strncmp(c, "no-", 3) || is("list-refused") || is("connection-lost");
    int new_in_child = is("fork-new-window") || is("fork-next-windows");
    if (!gone && shared->display_lock && is("signal-drawing")) {
        printf("case %s: HANGS in libglvnd's XESetCloseDisplay(), for the display's lock that the signal's thread holds -> OUTSIDE\n", c);
        return -1;
    }
    if (!gone && shared->x_waits && !shared->glx_closes && is("grab-other-closed")) {
        printf("case %s: HANGS in libX11, for the reply to a request of XCloseDisplay() itself, before GLX is asked -> OUTSIDE\n", c);
        return -1;
    }
    int unclosed = is("fork-closing-whole") && shared->reached && gone && !shared->child_closed && shared->child_driver, status_c = shared->child_status;
    if (unclosed && shared->child_killed && driver(innermost()) && CHILD_SAYS(CLOSE_IN_USE)) {
        printf("case %s: GLX said that the list was in use, then the child HANGS in XCloseDisplay(), in the driver's part of it, in %s%s%s (%s) -> OUTSIDE\n", c,
               innermost(), shared->child_waits[0] ? ", waiting for a thread that only the parent has in " : "", shared->child_waits, shared->child_stack);
        return -1;
    }
    if (unclosed) {
        printf("case %s: the child ", c);
        if (shared->child_killed) printf("HANGS in XCloseDisplay(), in %s (%s)", innermost()[0] ? innermost() : "no library that is known", shared->child_stack);
        else if (WIFSIGNALED(status_c) || shared->child_stack[0]) printf("ends by signal %d in the driver's part of XCloseDisplay()", WIFSIGNALED(status_c) ? WTERMSIG(status_c) : WEXITSTATUS(status_c) - 128);
        else printf("exits with %d in the driver's part of XCloseDisplay()", WEXITSTATUS(status_c));
        printf("%s -> FAIL\n", CHILD_SAYS(CLOSE_IN_USE) ? ", GLX said that the list was in use" : ", GLX SAID NOTHING of the list");
        return 0;
    }
    if (new_in_child && shared->reached && gone && !shared->child_draws && (shared->child_killed || shared->child_stack[0])) {
        int outside = driver(innermost()) && !shared->software;
        printf("case %s: the child gets no OpenGL context, it %s before the first picture in %s (%s)%s -> %s\n", c, shared->child_killed ? "WAITS" : "crashes",
               innermost()[0] ? innermost() : "no library that is known", shared->child_stack,
               outside ? ", the driver" : shared->software ? "; llvmpipe gives a child its context" : ", which is NOT THE DRIVER", outside ? "OUTSIDE" : "FAIL");
        return outside ? -1 : 0;
    }
    double took = shared->asked ? end - shared->asked : -1;
    printf("case %s: ", c);
    if (!gone) { printf("HANGS (killed after %.1f s; %s%s)", took, shared->waits[0] ? "in pthread_join() called from " : "not in a pthread_join(): a lock or a reply", shared->waits); ok = 0; }
    else if (WIFSIGNALED(status)) { printf("ended by signal %d", WTERMSIG(status)); ok = 0; }
    else { printf("exit %d after %.3f s", WEXITSTATUS(status), took); ok = !WEXITSTATUS(status) && took >= 0 && took < 2; }
    if (left != is("stuck")) { printf(left ? ", the observer was LEFT BEHIND" : gone ? ", nothing said of the observer left behind" : ""); ok = 0; }
    else if (left) printf(", the observer left behind and said so");
    if (in_use && !is("cancelled-closing")) { printf(", the list was said to be IN USE"); ok = 0; }
    if (not_started && !is("cancelled-closing") && !is("exiting-new-window")) { printf(", an observer was said NOT TO START"); ok = 0; }
    int may = !strncmp(c, "exiting-", 8) || !strncmp(c, "no-", 3) || is("list-refused") || is("connection-lost") || is("cancelled-closing");
    if (!may && PARENT_SAYS(FLAT)) { printf(", a window was said to be FLAT"); ok = 0; }
    int unforced = !!getenv("SIGNALUS");
    if (gone && !WIFSIGNALED(status) && !unforced && (!needs || shared->reached)) {
        if (shared->mask_lost[0]) { printf(", signals STAY BLOCKED after %s", shared->mask_lost); ok = 0; }
        else if (!is("fork-closing-whole") && !shared->mask_end) { printf(", the signal mask was NOT LOOKED AT after the end"); ok = 0; }
        else printf(", the signal mask as before");
        if (!strncmp(c, "signal-", 7)) { printf(shared->handled ? ", the handler ran" : ", the signal's handler DID NOT RUN"); ok = ok && shared->handled; }
    }
    if (is("fork")) {
        int s = shared->child_status;
        printf(", child %s %d", WIFSIGNALED(s) ? "ended by signal" : "exit", WIFSIGNALED(s) ? WTERMSIG(s) : WEXITSTATUS(s));
        if (shared->child_waits[0]) printf(" waiting for a thread of %s", shared->child_waits);
        if (shared->child_glx) { printf(", GLX waited in the child for a thread it does not have"); ok = 0; }
        /* nothing but Mesa's own queue, which is not GLX's, may keep the child */
        if ((WIFSIGNALED(s) || WEXITSTATUS(s)) && !strstr(shared->child_waits, "libgallium")) ok = 0;
    }
    if (is("cancelled-closing") && shared->reached) {
        if (!shared->drew) { printf(", the first stereo picture after it WAITS"); ok = 0; }
        else printf(", the first stereo picture after it took %.3f s, %s", shared->drew,
                    says(text, 0, all, LIST_IN_USE) ? "the list was in use and that was said" : not_started ? "said for ANOTHER REASON" : "the lock was given back");
        if (shared->drew >= 2 || (shared->drew >= 0.9 && !not_started) || not_started != says(text, 0, all, LIST_IN_USE) || not_started > 1) ok = 0;
    }
    if (is("exiting-new-window") && shared->reached) ok &= flat_judged(text, 0, all, 2, ENDING, 1, 0.5);
    if (is("exiting-shown-display") && shared->reached) ok &= flat_judged(text, 0, all, 2, ENDED, 1, 0.5);
    if (is("no-entry") && shared->reached) ok &= flat_judged(text, 0, all, 1, NO_ENTRY, 1, 0.5);
    if (is("list-refused") && shared->reached) ok &= flat_judged(text, 0, all, 1, UNLISTED, 1, 0.5);
    if ((is("no-watch") || is("connection-lost")) && shared->reached) {
        const char *event = is("no-watch") ? NO_WATCH : STOPS;
        printf(", \"%s\" said %d times, the window %s its declaration", event, says(text, 0, all, event), shared->kept.declared ? "keeps" : "LOSES");
        if (says(text, 0, all, event) != 1 || !shared->kept.declared) ok = 0;
        ok &= is("no-watch") ? flat_judged(text, 0, all, 1, MISSED, 1, 0.5) : flat_judged(text, 0, all, 3, STOPPED, 1, 0.5);
    }
    if (is("exiting-own-window") && shared->reached) {
        int said = says(text, 0, all, NOT_STARTED) + says(text, 0, all, "shown flat");
        printf(", the window of its own %s, %d messages", shared->looks[0].declared ? "stays declared" : "is NOT DECLARED", said);
        if (!shared->looks[0].declared || said) ok = 0;
    }
    if (new_in_child && shared->reached) {
        int s = shared->child_status, more = is("fork-next-windows");
        printf(", child %s %d", WIFSIGNALED(s) ? "ended by signal" : "exit", WIFSIGNALED(s) ? WTERMSIG(s) : WEXITSTATUS(s));
        ok &= flat_judged(text, from, to, more ? 3 : 1, LIST_IN_USE, more ? 2 : 1, more ? 0.5 : 2);
        if (!shared->took[0] || shared->took[0] >= 2 || CHILD_SAYS(NOT_ENDED) || WIFSIGNALED(s) || WEXITSTATUS(s)) ok = 0;
    }
    if (!strncmp(c, "fork-closing", 12) && shared->reached) {
        int s = shared->child_status, said = CHILD_SAYS(CLOSE_IN_USE);
        if (shared->child_closed) printf(", the child's close was given up after %.3f s", shared->child_closed);
        else printf(", the child waits in XCloseDisplay()");
        printf(said ? ", the close said \"the display is closed without it\"" : ", the close SAID NOTHING of the list");
        printf(CHILD_SAYS(EXIT_IN_USE) ? ", the exit said \"the program ends without it\"" : ", the exit SAID NOTHING of the list");
        if (CHILD_SAYS(NOT_ENDED)) { printf(", the child was told that an observer DID NOT END, and it has none"); ok = 0; }
        if (!CHILD_SAYS(EXIT_IN_USE) || (is("fork-closing") && !shared->child_mask)) ok = 0;
        printf(", child %s %d", WIFSIGNALED(s) ? "ended by signal" : "exit", WIFSIGNALED(s) ? WTERMSIG(s) : WEXITSTATUS(s));
        if (shared->child_waits[0]) printf(" waiting for a thread of %s", shared->child_waits);
        printf(" after %.3f s", shared->child_ended - shared->child_asked);
        if (shared->child_queue) printf(" (where util_queue waits for a thread of the parent's)");
        if (shared->child_glx) { printf(", GLX waited in the child for a thread it does not have"); ok = 0; }
        if (!said || !shared->child_closed || shared->child_closed >= 2 || WIFSIGNALED(s) || WEXITSTATUS(s)) ok = 0;
    }
    if (ok && needs && !shared->reached) { printf(", the moment did not come -> NOT REACHED\n"); return -2; }
    printf(" -> %s\n", ok ? "PASS" : "FAIL");
    return ok;
}

int main(void)
{
    const char *one = getenv("CASE"), *judged = getenv("JUDGED");
    int failed = 0, outside = 0, missed = 0, known = 0, fd = judged ? atoi(judged) : memfd_create("shared", 0);
    setvbuf(stdout, NULL, _IOLBF, 0);
    if (!judged && ftruncate(fd, sizeof *shared)) return 2;
    shared = mmap(NULL, sizeof *shared, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (shared == MAP_FAILED) return 2;
    if (judged) { name = one; unsetenv("LD_PRELOAD"); prctl(PR_SET_PTRACER, PR_SET_PTRACER_ANY); return run(); }
    snprintf(shared_fd, sizeof shared_fd, "%d", fd);
    for (unsigned i = 0; i < sizeof cases / sizeof *cases; i++)
        if (!one || !strcmp(one, cases[i])) { int j = judge(cases[i]); known++; failed += !j; outside += j == -1; missed += j == -2; }
    if (!known) { printf("no such case: %s\n", one); return 2; }
    printf("%d of %d cases pass, %d fail, %d not judged (%d OUTSIDE, %d NOT REACHED)\n",
           known - failed - outside - missed, known, failed, outside + missed, outside, missed);
    return failed ? 1 : outside + missed ? 3 : 0;
}
