/* Writes one frame of the film of the hardware rows to standard output: 1920x1080, RGB of 8 bits, half side by side with the
 * left eye first. Each pixel of the frame stands for two columns of the screen, so it takes the value between them.
 * Build and use: build-kit-in.sh. Created by Daniel Ramos (Capitain Jack) 2026/12/29. Copyright 2026 under the GNU GPL3 License. */
#include <stdio.h>
#include "film.h"

int main(void)
{
    for (unsigned y = 0; y < FILM_HEIGHT; y++)
        for (unsigned x = 0; x < FILM_WIDTH; x++) {
            double rgb[3];
            film_pattern(x % (FILM_WIDTH / 2) * 2 + 0.5, y, x >= FILM_WIDTH / 2, rgb);
            for (int c = 0; c < 3; c++)
                putchar((int)(rgb[c] < 0 ? 0 : rgb[c] > 255 ? 255 : rgb[c] + 0.5));
        }
    return ferror(stdout) || fflush(stdout);
}
