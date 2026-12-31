/* Captures the active screen through KWin's ScreenShot2 and judges what is on it, both eyes.
 * Usage: shot SCREEN-WIDTH pair|mono W H [FILE.ppm]   the window of tests/pattern.h of that size: every pixel in its place in
 *                                                     each eye, the two eyes' own pictures (pair) or the same one (mono)
 *        shot SCREEN-WIDTH film - - [FILE.ppm]        the film of film.h, full screen: every pixel in its place in each eye
 * SHOT_READ=FILE.ppm judges that picture instead of the screen; test-shot.py makes its broken ones from a good one.
 * Prints one sentence. Exit 0 when the screen shows it, 1 when it does not, 2 when there is no capture.
 * KWin needs KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1. Needs libsystemd.so.0 to run, nothing else.
 * Build: build-kit-in.sh. Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License. */
#include <errno.h>
#include <math.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <systemd/sd-bus.h>
#include "pattern.h"
#include "film.h"

static int pipe_end;
static uint8_t *raw;
static size_t raw_size;

static void *drain(void *unused)
{
    (void)unused;
    size_t room = 0;
    for (;;) {
        if (raw_size == room && !(raw = realloc(raw, room += 1 << 24)))
            exit(2);
        ssize_t n = read(pipe_end, raw + raw_size, room - raw_size);
        if (n <= 0)
            return NULL;
        raw_size += n;
    }
}

static unsigned number(sd_bus_message *reply, const char *type)
{
    unsigned value = 0;
    if (type[0] == 'u' || type[0] == 'i')
        sd_bus_message_read(reply, "v", type, &value);
    else
        sd_bus_message_skip(reply, "v");
    return value;
}

static uint8_t *capture(unsigned *width, unsigned *height)
{
    sd_bus *bus = NULL;
    sd_bus_message *reply = NULL;
    sd_bus_error error = SD_BUS_ERROR_NULL;
    int ends[2];
    pthread_t reader;
    int r = sd_bus_open_user(&bus);
    if (r < 0 || pipe(ends)) {
        printf("no capture: no session bus (%s)\n", strerror(r < 0 ? -r : errno));
        exit(2);
    }
    pipe_end = ends[0];
    pthread_create(&reader, NULL, drain, NULL);
    r = sd_bus_call_method(bus, "org.kde.KWin", "/org/kde/KWin/ScreenShot2", "org.kde.KWin.ScreenShot2", "CaptureActiveScreen",
                           &error, &reply, "a{sv}h", 2, "native-resolution", "b", 1, "include-cursor", "b", 0, ends[1]);
    close(ends[1]);
    if (r < 0) {
        printf("no capture: KWin answered \"%s\"\n", error.message ? error.message : strerror(-r));
        exit(2);
    }
    pthread_join(reader, NULL);
    unsigned stride = 0, format = 0;
    const char *key, *type;
    sd_bus_message_enter_container(reply, 'a', "{sv}");
    while (sd_bus_message_enter_container(reply, 'e', "sv") > 0) {
        sd_bus_message_read(reply, "s", &key);
        sd_bus_message_peek_type(reply, NULL, &type);
        unsigned value = number(reply, type);
        if (!strcmp(key, "width"))
            *width = value;
        else if (!strcmp(key, "height"))
            *height = value;
        else if (!strcmp(key, "stride"))
            stride = value;
        else if (!strcmp(key, "format"))
            format = value;
        sd_bus_message_exit_container(reply);
    }
    if (!*width || !*height || raw_size < (size_t)stride * *height) {
        printf("no capture: KWin sent %zu bytes for %ux%u\n", raw_size, *width, *height);
        exit(2);
    }
    /* QImage formats: 4 to 6 are B G R A in memory, 16 to 18 are R G B A, 25 to 27 the same with 16 bits each */
    int bgra = format >= 4 && format <= 6, rgba = format >= 16 && format <= 18, wide = format >= 25 && format <= 27;
    if (!bgra && !rgba && !wide) {
        printf("no capture: picture format %u is not one this program reads\n", format);
        exit(2);
    }
    uint8_t *rgb = malloc((size_t)*width * *height * 3);
    if (!rgb)
        exit(2);
    for (size_t y = 0; y < *height; y++)
        for (size_t x = 0; x < *width; x++)
            for (int c = 0; c < 3; c++) {
                const uint8_t *p = raw + y * stride + x * (wide ? 8 : 4);
                rgb[(y * *width + x) * 3 + c] = wide ? (((const uint16_t *)p)[c] * 255u + 32767) / 65535 : p[bgra ? 2 - c : c];
            }
    return rgb;
}

static uint8_t *from_file(const char *name, unsigned *width, unsigned *height)
{
    FILE *f = fopen(name, "rb");
    uint8_t *rgb = NULL;
    if (!f || fscanf(f, "P6 %u %u 255", width, height) != 2 || fgetc(f) != '\n' || !(rgb = malloc((size_t)*width * *height * 3)) ||
        fread(rgb, 3, (size_t)*width * *height, f) != (size_t)*width * *height) {
        printf("no capture: %s is not a picture this program reads\n", name);
        exit(2);
    }
    fclose(f);
    return rgb;
}

static int near(const uint8_t *a, const uint8_t *b)
{
    return abs(a[0] - b[0]) < 4 && abs(a[1] - b[1]) < 4 && abs(a[2] - b[2]) < 4;
}

/* the share, in thousandths, of the window's pixels that are where the pattern puts them, at the place most pixels name */
static unsigned placed(const uint8_t *picture, unsigned width, unsigned x0, unsigned sw, unsigned sh, unsigned w, unsigned h,
                       unsigned eye, int *ox, int *oy)
{
    unsigned votes_w = sw + 1280, *votes = calloc((size_t)votes_w * (sh + 768), sizeof(*votes)), best = 0, right = 0;
    if (!votes)
        exit(2);
    *ox = *oy = 0;
    for (unsigned y = 0; y < sh; y++)
        for (unsigned x = 0; x < sw; x++) {
            const uint8_t *p = picture + ((size_t)y * width + x0 + x) * 3;
            unsigned high = p[2] < 132 ? (p[2] - 4u) / 8 : (p[2] - 132u) / 8;
            if (p[2] < 4 || high > 14)
                continue;
            unsigned ix = high % 5 * 256 + p[0], iy = high / 5 * 256 + p[1];
            unsigned *v = &votes[(size_t)(y + 768 - iy) * votes_w + x + 1280 - ix];
            if (++*v > best) {
                best = *v;
                *ox = (int)x - (int)ix;
                *oy = (int)y - (int)iy;
            }
        }
    free(votes);
    for (unsigned y = 0; y < h; y++)
        for (unsigned x = 0; x < w; x++) {
            int sx = *ox + (int)x, sy = *oy + (int)y;
            uint8_t want[3];
            pattern(x, y, eye, want);
            right += sx >= 0 && sy >= 0 && sx < (int)sw && sy < (int)sh &&
                     near(picture + ((size_t)sy * width + x0 + sx) * 3, want);
        }
    return (unsigned)((uint64_t)right * 1000 / ((uint64_t)w * h));
}

/* the share, in thousandths, of the film's pixels that are where film.h puts them; a film fills the screen, so its place is known */
static unsigned film_placed(const uint8_t *picture, unsigned width, unsigned x0, unsigned eye)
{
    uint64_t right = 0;
    for (unsigned y = 0; y < FILM_HEIGHT; y++)
        for (unsigned x = 0; x < FILM_WIDTH; x++) {
            const uint8_t *p = picture + ((size_t)y * width + x0 + x) * 3;
            double want[3];
            film_pattern(x, y, eye, want);
            right += fabs(p[0] - want[0]) < FILM_NEAR && fabs(p[1] - want[1]) < FILM_NEAR && fabs(p[2] - want[2]) < FILM_NEAR;
        }
    return (unsigned)(right * 1000 / ((uint64_t)FILM_WIDTH * FILM_HEIGHT));
}

int main(int argc, char **argv)
{
    unsigned width = 0, height = 0, screen = argc > 1 ? atoi(argv[1]) : 0;
    if (argc < 5 || !screen || (strcmp(argv[2], "pair") && strcmp(argv[2], "mono") && strcmp(argv[2], "film"))) {
        fprintf(stderr, "usage: shot SCREEN-WIDTH pair|mono|film W H [FILE.ppm]\n");
        return 64;
    }
    const char *file = getenv("SHOT_READ");
    uint8_t *picture = file ? from_file(file, &width, &height) : capture(&width, &height);
    if (argc > 5) {
        FILE *f = fopen(argv[5], "wb");
        if (!f || fprintf(f, "P6\n%u %u\n255\n", width, height) < 0 || fwrite(picture, 3, (size_t)width * height, f) !=
            (size_t)width * height || fclose(f)) {
            printf("no capture: %s cannot be written\n", argv[5]);
            return 2;
        }
    }
    int two = width == 2 * screen;
    if (!two && width != screen) {
        printf("the capture is %u wide, the screen %u\n", width, screen);
        return 2;
    }
    if (!strcmp(argv[2], "film")) {
        if (screen != FILM_WIDTH || height != FILM_HEIGHT) {
            printf("the film is made for a screen of %dx%d, this one is %ux%u\n", FILM_WIDTH, FILM_HEIGHT, screen, height);
            return 2;
        }
        if (!two) {
            printf("the screen is flat: no pair was shown\n");
            return 1;
        }
        unsigned left = film_placed(picture, width, 0, 0), right = film_placed(picture, width, screen, 1);
        int ok = left >= 995 && right >= 995;
        printf("%s: left eye %u.%u %% of its pixels in place; right eye %u.%u %% of its pixels in place\n", ok ?
               "each eye has its own picture of the film, whole" : "the film is not whole", left / 10, left % 10, right / 10, right % 10);
        return !ok;
    }
    int pair = !strcmp(argv[2], "pair"), ok = 1, x[2], y[2];
    unsigned w = atoi(argv[3]), h = atoi(argv[4]), at[2];
    if (pair && !two) {
        printf("the screen is flat: no pair was shown\n");
        return 1;
    }
    for (int eye = 0; eye <= two; eye++) {
        at[eye] = placed(picture, width, eye ? screen : 0, screen, height, w, h, pair && eye, &x[eye], &y[eye]);
        ok &= at[eye] >= 995;
    }
    ok &= !two || (x[0] == x[1] && y[0] == y[1]);
    printf("%s: ", ok ? pair ? "each eye has its own picture, whole" : "the picture is whole" : "the picture is not whole");
    for (int eye = 0; eye <= two; eye++)
        printf("%s%s %u.%u %% of its pixels in place at %d,%d", eye ? "; " : "", !two ? "screen" : eye ? "right eye" : "left eye",
               at[eye] / 10, at[eye] % 10, x[eye], y[eye]);
    printf("\n");
    return !ok;
}
