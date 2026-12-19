#ifndef VIT_H
#define VIT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum vit_mode {
    VIT_BLOCKS, VIT_BLOCKS_GRAY, VIT_BRAILLE, VIT_BRAILLE_FOREGROUND,
    VIT_BRAILLE_MONO, VIT_ASCII, VIT_ASCII_COLOR, VIT_ASCII_BACKGROUND,
    VIT_MOSAIC
};

enum vit_color_depth { VIT_TRUECOLOR, VIT_ANSI256 };

/* Use VIT from the program's main thread. */
/* Borrow packed RGB8 for this call. Length must equal width * height * 3.
 * Dimensions are in pixels. Output dimensions range from 1 to 4096.
 * Returns newline-terminated UTF-8, or NULL for invalid input. */
char *vit_render_scaled(const uint8_t *rgb, size_t length, int32_t width, int32_t height,
                        int32_t output_width, int32_t output_height, int32_t mode, int32_t depth);
char *vit_render(const uint8_t *rgb, size_t length, int32_t width, int32_t height,
                 int32_t mode, int32_t depth);
/* Release each returned string once. NULL is accepted. */
void vit_free(char *text);

#ifdef __cplusplus
}
#endif
#endif
