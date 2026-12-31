/* The picture of the film of the hardware rows, for one eye of a 1920x1080 screen. It says where each pixel belongs, as
 * tests/pattern.h does for a window, and it is made for a video decoder: H.264 with 4:2:0 keeps one colour for four pixels and
 * the film's half width is stretched on the screen, so a picture with hard steps comes back changed at each step. Here every
 * channel is a slope: red goes up and down with the column and green with the row, one level per pixel and 512 pixels per wave,
 * and blue climbs slowly along both, which tells one wave from the next, and stands 126 higher in the right eye. */
#ifndef FILM_H
#define FILM_H
#include <stdint.h>
#define FILM_WIDTH 1920
#define FILM_HEIGHT 1080
#define FILM_NEAR 7 /* levels: below it is rounding of the video's own numbers; tiles of 8 pixels exchanged give 8 or more */
static inline void film_pattern(double x, double y, unsigned eye, double rgb[3])
{
    double u = x - 512 * (int)(x / 512), v = y - 512 * (int)(y / 512);
    rgb[0] = u < 256 ? u : 511 - u;
    rgb[1] = v < 256 ? v : 511 - v;
    rgb[2] = 2 + x * 10 / 512 + y * 40 / 512 + (eye ? 126 : 0);
}
#endif
