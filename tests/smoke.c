#include <vit.h>
#include <assert.h>
#include <string.h>

int main(void) {
    const uint8_t rgb[] = {255, 0, 0, 0, 0, 255};
    char *blocks = vit_render(rgb, sizeof rgb, 1, 2, VIT_BLOCKS, VIT_ANSI256);
    char *ascii = vit_render_scaled(rgb, sizeof rgb, 1, 2, 3, 4, VIT_ASCII, VIT_TRUECOLOR);
    assert(blocks && !strcmp(blocks, "\033[0m\033[38;5;196m\033[48;5;21m▀\033[0m\n"));
    assert(ascii && strlen(ascii) == 8 && ascii[3] == '\n' && ascii[7] == '\n');
    vit_free(blocks);
    vit_free(ascii);
    vit_free(NULL);
    const uint8_t grid[] = {255, 0, 0, 0, 0, 255, 0, 255, 0, 255, 255, 255};
    char *row = vit_render(grid, sizeof grid, 2, 2, VIT_BLOCKS, VIT_ANSI256);
    assert(row && !strcmp(row, "\033[0m\033[38;5;196m\033[48;5;46m▀"
                               "\033[38;5;21m\033[48;5;231m▀\033[0m\n"));
    vit_free(row);
    assert(!vit_render(NULL, sizeof rgb, 1, 2, VIT_BLOCKS, VIT_ANSI256));
    assert(!vit_render(rgb, sizeof rgb - 1, 1, 2, VIT_BLOCKS, VIT_ANSI256));
    assert(!vit_render(rgb, SIZE_MAX, 1, 2, VIT_BLOCKS, VIT_ANSI256));
    assert(!vit_render(rgb, sizeof rgb, 1, 2, -1, VIT_TRUECOLOR));
    assert(!vit_render(rgb, sizeof rgb, 1, 2, VIT_BLOCKS, 2));
    assert(!vit_render_scaled(rgb, sizeof rgb, 1, 2, 4097, 1, VIT_BLOCKS, VIT_ANSI256));
    char *mosaic = vit_render_scaled(rgb, sizeof rgb, 2, 1, 2, 4, VIT_MOSAIC, VIT_ANSI256);
    assert(mosaic && !strcmp(mosaic, "\033[0m\033[38;5;196m\033[48;5;21m▌\033[0m\n"));
    vit_free(mosaic);
    return 0;
}
