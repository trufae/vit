# VIT · V Image Terminal

VIT converts packed RGB or straight-alpha RGBA pixels into terminal glyphs and
colors. It uses only the V standard library. VTK uses the clipped cell API for
canvases. V3D uses the same sampling code for terminal output and animation.

Keep the `vit` checkout beside the project that imports it, or put it on the V
module search path. Run `make test` in this directory.

## Run the examples

Run `make -C examples run` from the repository root or `make run` inside
`examples/`. This builds the local shared library and runs all three examples.
No installation or linker flags are needed. Use a terminal at least 64 columns wide.

| Command from the repository root | Output |
| --- | --- |
| `make run-demo` | [C sunset](examples/demo.c) rendered with two-color mosaic tiles |
| `make run-canvas` | [Ringed planet](examples/canvas.v) clipped over a star field |
| `make run-rgb` | [RGB gradient](examples/rgb.v) mapped to the 256-color palette |

Use `make examples` or `make -C examples` to build without running. The
executables are in `build/` next to the library.

## Build with CFabric

Run `make cfabric` to build the shared library, the [C demo](examples/demo.c),
the [RGB](examples/rgb.v) and [canvas](examples/canvas.v) examples, and the C
smoke test in `build/cfabric/`. Run `make test-cfabric` to build them and run
the C smoke test and V unit tests. The default `make` target still uses V.

Use a CFabric build with both the C and V frontends and support for runtime
strings in V shared libraries. CFabric finds the V standard library through
`v env VROOT` by default. To build without `v` on `PATH`, point `VLIBROOT` at
the standard library sources. You can also override the compiler path.

```sh
make cfabric CFABRIC=../cfabric/cfabric VLIBROOT=../v/vlib
./build/cfabric/demo
./build/cfabric/rgb
./build/cfabric/canvas
```

## Use from C

Run `make lib` for the shared library, `make test-lib` for the C smoke test and
`make install-lib PREFIX="$HOME/.local"` to install the library, [vit.h](include/vit.h)
and `vit.pc`. C clients need only the installed files. On Windows use MinGW
and keep the DLL on `PATH`.

```c
#include <stdio.h>
#include <vit.h>

int main(void) {
    const uint8_t rgb[] = {255, 0, 0, 0, 0, 255};
    char *text = vit_render(rgb, sizeof rgb, 1, 2, VIT_BLOCKS, VIT_TRUECOLOR);
    if (!text) return 1;
    fputs(text, stdout);
    vit_free(text);
    return 0;
}
```

```sh
export PKG_CONFIG_PATH="$HOME/.local/lib/pkgconfig:$PKG_CONFIG_PATH"
cc demo.c $(pkg-config --cflags --libs vit) -o demo
```

Use `vit_render_scaled` to specify output dimensions in pixels. Both functions
borrow packed RGB8 during the call. Each successful call returns a separate
string owned by the caller. Call the C API on the main thread.

## Print an RGB image

```v
import vit

fn main() {
	// Two columns, with red and blue above green and white.
	rgb := [u8(255), 0, 0, 0, 0, 255, 0, 255, 0, 255, 255, 255]
	print(vit.render(rgb, 2, 2, .blocks, color_depth: .ansi256)!)
}
```

| Mode | Samples per cell | Colors |
| --- | --- | --- |
| `.ascii`, `.ascii_color`, `.ascii_background` | 1 × 2 | Monochrome, foreground, or foreground and background |
| `.blocks`, `.blocks_gray` | 1 × 2 | RGB or grayscale half blocks |
| `.braille`, `.braille_foreground`, `.braille_mono` | 2 × 4 | Two colors, dithered foreground, or monochrome |
| `.mosaic` | 2 × 4 | Two colors fitted to the best half block, quadrant, diagonal or quarter-height block |

Use `.blocks` for fast color output or `.mosaic` (`VIT_MOSAIC` in C) for
finer edges. Mosaic fits two mean colors to nine Unicode block shapes and
extends partial tiles with the nearest edge pixels. For 96 columns and 32
rows, pass 192 × 128 output pixels to `render_scaled` with `.mosaic`.

See the [measured quality and speed tables](bench/RESULTS.md). Run
[`make compare`](bench/README.md) to compare the original photos and actual
ANSI output at 48, 96 and 192 columns in an interactive report.

`render` returns newline-terminated rows. `raster_cells` returns a row-major
array without ANSI escapes. Their `_scaled` variants take output dimensions
in **pixels** from 1 to 4096. Use `mode.cell_size()` to convert a terminal size
to pixel dimensions. Truecolor is the default.

## Draw part of a canvas

The [canvas example](examples/canvas.v) draws the middle 64 columns of an
80-column RGBA image over a star field. `row.draw` leaves the stars visible
through transparent cells. When printing the resulting cells, apply both
colors before writing the glyph. A space can represent a solid fill.

`raster` borrows the pixel buffer. Update pixels in place between frames.
`grid` takes the full destination size in **cells**. Read only the visible rows
and columns with `row(y)` and `row.cell(x)`, or pass a slice to `row.draw`.
All coordinates are zero-based. Fully transparent or out-of-range samples
return `none` and leave existing cells untouched. Each cell has a rune and
optional packed `0xRRGGBB` foreground and background colors.

Nearest-neighbor scaling samples pixel centers by default. Use
`sampling: .edge` to align samples to the top left as in VTK.

## Animate a viewport

Use `vit.fit(width, height, columns, rows)!` to center an image, assuming
terminal cells are twice as tall as they are wide. Keep a `mut screen :=
vit.Screen{}` and write the result of
`screen.update_viewport(rgb, width, height, area, mode)!` each frame. It
returns an empty string when nothing changed. Pass `text: []vit.Text` for
ASCII overlays. Clear the old viewport and call `screen.invalidate()` when
the terminal resizes.

The renderer derives from the MIT-licensed STIV implementation in V3D and
the alpha-aware image renderer in VTK. See [LICENSE](LICENSE).
