#include <stdio.h>
#include <vit.h>

/* A sunset in 64 by 18 terminal cells. Mosaic samples 2 by 4 pixels per cell. */
enum { WIDTH = 128, HEIGHT = 72 };

static unsigned sunset(int x, int y) {
    int dx = x - 76, dy = y - 32;
    if (y >= 46) {
        int ripple = (x / 4 + y * 13 + y * y) % 17;
        int offset = dx + (y * 7 % 13) - 6;
        if (offset * offset < 20 * (y - 40) && ripple < 11) {
            return y < 55 ? 0xffce73 : 0xe96a66;
        }
        return ripple < 3 ? 0x554580 : 0x282659;
    }
    int ridge = x < 68 ? x / 3 + 22 : (WIDTH - x) / 3 + 29;
    if (y > ridge + (x / 4 % 3)) {
        return 0x251e45;
    }
    if (dx * dx + dy * dy < 15 * 15) {
        return 0xffefac;
    }
    return ((71 + 4 * y) << 16) | ((39 + 2 * y) << 8) | (133 - y);
}

int main(void) {
    uint8_t rgb[WIDTH * HEIGHT * 3];
    for (int y = 0; y < HEIGHT; y++) {
        for (int x = 0; x < WIDTH; x++) {
            unsigned pixel = sunset(x, y);
            int i = (y * WIDTH + x) * 3;
            rgb[i] = pixel >> 16;
            rgb[i + 1] = pixel >> 8;
            rgb[i + 2] = pixel;
        }
    }
    char *text = vit_render(rgb, sizeof rgb, WIDTH, HEIGHT, VIT_MOSAIC, VIT_TRUECOLOR);
    if (!text) {
        return 1;
    }
    fputs(text, stdout);
    vit_free(text);
    return 0;
}
