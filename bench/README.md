# Compare terminal renderings

See the [measured tables](RESULTS.md). At 96 columns with truecolor and nearest
sampling, mosaic averaged 62.49% RGB SSIM and half blocks averaged 54.26%.
Mosaic spends more time per cell to preserve edges. The mountain stream
retains less detail than the other images in every full-color block mode.

## Run

The renderer still uses only V. The comparison tool needs Python 3, NumPy,
Pillow 9.1 or later and scikit-image 0.19 or later. From the repository root,
use a Python environment containing those packages.

```sh
make compare PYTHON=python3.11
make compare PYTHON=python3.11 COMPAREFLAGS=--baseline
```

The second command also builds the local `v0.1.0` tag in a temporary directory.
It compares the ANSI bytes of every original mode at both applicable color
depths for the unfiltered images and stops on a mismatch. Omit `PYTHON` to
use `python3`. Both commands write under `build/compare/`.

- Open `index.html` locally. Pick a photo, palette and sampling method.
  Click any score to set the right image and its resolution. Use the slider
  to compare against the original or another mode on the left.
- `results.md` contains the summary and per-image tables. `scores.csv` includes
  the timings, frame sizes in bytes and paths to the raw output.
- `frames/` holds the actual ANSI strings and native-size PNG renderings.
  For example, run `cat build/compare/frames/Parrots-96.mosaic.truecolor.ansi`
  in a truecolor terminal wider than 96 columns.

## Inputs

The first run downloads these files into `build/compare/assets/` and checks
their SHA-256 digests. Later runs use the local cache. The photos and font
stay outside the source tree tracked by Git.

| Input | Size | Source |
|---|---|---|
| Parrots | 768×512 | [Steve Kelly, Kodak 23](https://r0k.us/graphics/kodak/kodim23.html) |
| Lena, cropped portrait | 512×512 | [OpenCV 4.10.0 sample](https://github.com/opencv/opencv/blob/4.10.0/samples/data/lena.jpg) |
| Mountain stream | 768×512 | [Norm Kerr, Kodak 13](https://r0k.us/graphics/kodak/kodim13.html) |
| Terminus | 8×16 | [Terminus 4.49.1, ter-u16n.bdf](https://github.com/mikebeaton/terminus-font-4.49.1/blob/master/ter-u16n.bdf) |

## What the scores mean

1. Hold the terminal cell count constant across modes. The two photos
   in 3:2 format use 48×16, 96×32 and 192×64 cells. The square portrait
   uses 48×24, 96×48 and 192×96. No cropping or letterboxing is needed.
2. Run `vit.render_scaled` with the original RGB buffer for nearest sampling.
   For the Lanczos experiment, Pillow first resizes the source to the mode's
   exact sample grid, either 1×2 or 2×4 samples per cell. This step is external
   to VIT. Monochrome output is identical at both palette settings and is
   recorded once. This gives 288 frames across nine modes.
3. Decode the emitted foreground and background escapes, resets and glyphs
   with the Terminus bitmaps. Use white ink on black by default and the fixed
   xterm color cube and grayscale ramp for ANSI 256. Other fonts, themes and
   terminal-specific block drawing can change the appearance.
4. Resize the completed RGB frame back to the original dimensions with
   Lanczos. Compute scikit-image structural similarity using a 7×7 window,
   range 255 and equal weights for R, G and B. Report 100 × SSIM, where 100%
   is an exact match and negative values are possible. Average all three
   photos equally. Sparse ink on black scores particularly low. The metric
   measures photographic fidelity, so it cannot tell you how legible an
   ASCII drawing is.

## Timing

The [driver](measure.v) builds with `v -prod`. It discards three warmups and
takes the median of 21 calls for each case. Raster measures
`raster_cells_scaled`. Render measures `render_scaled` from RGB through ANSI.
Both include allocation. File I/O, image decoding, terminal drawing, external
filtering and scoring are excluded. Filtered cases have blank timing fields.

The summary compares median time per cell over all nine photo/width
combinations. A negative percentage means less time per cell. Timing depends on CPU load and compiler.
The recorded run used macOS arm64, V 0.5.3 (0a66b10), Python 3.11,
NumPy 1.25.2, Pillow 10.3.0 and scikit-image 0.21.0.
