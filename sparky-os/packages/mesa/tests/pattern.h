/* A picture that says where each of its pixels belongs, for windows up to 1280x768: red and green are the low eight bits
 * of the column and the row, blue carries their high bits and the eye. Plain colours look right through a wrong tiling
 * layout; this picture does not, because every pixel that lands elsewhere no longer names its place. */
#ifndef PATTERN_H
#define PATTERN_H
#include <stdint.h>
static inline void pattern(unsigned x, unsigned y, unsigned eye, uint8_t rgb[3])
{
   rgb[0] = x & 255;
   rgb[1] = y & 255;
   rgb[2] = (eye ? 136 : 8) + 8 * ((x >> 8) + 5 * (y >> 8));
}
#endif
