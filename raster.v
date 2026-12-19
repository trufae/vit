module vit

import math

pub enum PixelFormat {
	rgb8
	rgba8
}

// Raster borrows tightly packed row-major RGB or straight-alpha RGBA pixels.
pub struct Raster {
	pixels   []u8
	width    int
	height   int
	channels int
}

pub fn raster(pixels []u8, width int, height int, format PixelFormat) !Raster {
	channels := if format == .rgba8 { 4 } else { 3 }
	if width <= 0 || height <= 0 || height > pixels.len / channels / width
		|| pixels.len != width * height * channels {
		return error('Invalid raster image dimensions or pixel buffer length')
	}
	return Raster{pixels, width, height, channels}
}

pub fn (img &Raster) size() (int, int) {
	return img.width, img.height
}

// RasterCell holds a glyph and optional packed 24-bit RGB colors.
pub struct RasterCell {
pub:
	glyph rune
	fg    ?u32
	bg    ?u32
}

pub enum Sampling {
	center
	edge
}

@[params]
pub struct GridOptions {
pub:
	sampling Sampling
	matte    u32 // Background RGB for translucent blocks, mosaics and two-color Braille.
}

// Grid maps terminal cells to source pixels without allocating an output image.
pub struct Grid {
	img       Raster
	width     i64
	height    i64
	mode      Mode
	sampling  Sampling
	matte     [3]u8
	x_offsets []int
}

// grid targets a rectangle in terminal cells. Read only the rows and columns
// inside the clip to keep sampling anchored to the entire rectangle.
pub fn (img &Raster) grid(columns int, rows int, mode Mode, options GridOptions) !Grid {
	if img.width <= 0 || columns <= 0 || rows <= 0 {
		return error('Image and grid dimensions must be positive')
	}
	scale := mode.cell_width()
	bg := options.matte
	return Grid{
		img:      *img
		width:    i64(columns) * scale
		height:   i64(rows) * 2 * scale
		mode:     mode
		sampling: options.sampling
		matte:    if mode in [.blocks, .blocks_gray, .braille, .mosaic] {
			[u8(bg >> 16), u8(bg >> 8), u8(bg)]!
		} else {
			[3]u8{}
		}
	}
}

// Full-frame output may end in a partial cell. Cache scaled columns once
// for the entire image, avoiding a division on every row.
fn rgb_grid(rgb []u8, width int, height int, output_width int, output_height int, mode Mode) !Grid {
	img := raster(rgb, width, height, .rgb8)!
	return Grid{
		img:       img
		width:     output_width
		height:    output_height
		mode:      mode
		x_offsets: if width == output_width {
			[]int{}
		} else {
			[]int{len: output_width, init: sample_index(index, width, output_width, .center) * 3}
		}
	}
}

fn sample_index(at i64, source int, target i64, sampling Sampling) int {
	if source == target { return int(at) }
	offset := if sampling == .center { source / 2 } else { 0 }
	return int((at * source + offset) / target)
}

fn (g &Grid) size() (int, int) {
	w := g.mode.cell_width()
	return int((g.width + w - 1) / w), int((g.height + 2 * w - 1) / (2 * w))
}

pub struct Row {
	grid    Grid
	offsets [4]int
	count   int
}

// row computes vertical sample offsets once for a zero-based cell row.
pub fn (g &Grid) row(y int) ?Row {
	h := 2 * g.mode.cell_width()
	top := i64(y) * h
	if y < 0 || top >= g.height { return none }
	count := int(math.min(i64(h), g.height - top))
	mut offsets := [4]int{}
	for i in 0 .. count {
		offsets[i] = sample_index(top + i, g.img.height, g.height, g.sampling) * g.img.width * g.img.channels
	}
	if count == 1 { offsets[1] = offsets[0] }
	return Row{*g, offsets, count}
}

fn (g &Grid) column(x i64) int {
	if g.x_offsets.len > 0 { return g.x_offsets[int(x)] }
	return sample_index(x, g.img.width, g.width, g.sampling) * g.img.channels
}

// cell returns none for an out-of-bounds column or a fully transparent cell.
// Unset colors inherit the caller's foreground and background.
pub fn (row &Row) cell(x int) ?RasterCell {
	g := &row.grid
	w := g.mode.cell_width()
	column := i64(x) * w
	if x < 0 || column >= g.width { return none }
	left := g.column(column)
	if g.img.channels == 3 {
		return row.opaque_cell(column, left)
	}
	if w == 1 {
		return pair_cell(g.img.sample(row.offsets[0] + left), g.img.sample(row.offsets[1] + left), g.matte, g.mode)
	}
	right := if column + 1 < g.width { g.column(column + 1) } else { -1 }
	mut pixels := [8][3]u8{}
	mut visible := false
	for i in 0 .. row.count {
		a := g.img.sample(row.offsets[i] + left)
		pixels[i * 2] = a.composite(g.matte)
		visible = visible || a.alpha > 0
		if right >= 0 {
			b := g.img.sample(row.offsets[i] + right)
			pixels[i * 2 + 1] = b.composite(g.matte)
			visible = visible || b.alpha > 0
		}
	}
	if !visible { return none }
	return tile_cell(pixels, g.mode)
}

// The caller has already checked the column and the pixel format.
fn (row &Row) opaque_cell(column i64, left int) RasterCell {
	g := &row.grid
	if g.mode.cell_width() == 1 {
		return rgb_pair(g.img.rgb(row.offsets[0] + left), g.img.rgb(row.offsets[1] + left), g.mode)
	}
	right := if column + 1 < g.width { g.column(column + 1) } else { -1 }
	mut pixels := [8][3]u8{}
	for i in 0 .. row.count {
		pixels[i * 2] = g.img.rgb(row.offsets[i] + left)
		if right >= 0 {
			pixels[i * 2 + 1] = g.img.rgb(row.offsets[i] + right)
		}
	}
	// Extend partial mosaics to the nearest edge. Braille pads missing dots with black.
	if g.mode == .mosaic {
		if right < 0 {
			for i in 0 .. row.count {
				pixels[i * 2 + 1] = pixels[i * 2]
			}
		}
		for i in row.count * 2 .. 8 {
			pixels[i] = pixels[i - 2]
		}
	}
	return tile_cell(pixels, g.mode)
}

fn tile_cell(pixels [8][3]u8, mode Mode) RasterCell {
	return match mode {
		.mosaic { mosaic_cell(pixels) }
		.braille { color_cell(pixels) }
		.braille_foreground { foreground_cell(pixels) }
		else { RasterCell{ glyph: rune(0x2800 + int(mono_cell(pixels))) } }
	}
}

struct Sample {
	rgb   [3]u8
	alpha int
}

@[inline]
fn (img &Raster) rgb(at int) [3]u8 {
	return [img.pixels[at], img.pixels[at + 1], img.pixels[at + 2]]!
}

fn (img &Raster) sample(at int) Sample {
	alpha := if img.channels == 4 { int(img.pixels[at + 3]) } else { 255 }
	return Sample{img.rgb(at), alpha}
}

fn (sample Sample) composite(matte [3]u8) [3]u8 {
	if sample.alpha == 0 { return matte }
	if sample.alpha == 255 { return sample.rgb }
	mut rgb := [3]u8{}
	for i in 0 .. 3 {
		rgb[i] = u8((int(sample.rgb[i]) * sample.alpha + int(matte[i]) * (255 - sample.alpha) + 127) / 255)
	}
	return rgb
}

// draw fills a caller-owned slice starting at a grid column. Values outside
// the image or under fully transparent pixels stay untouched.
pub fn (row &Row) draw(start int, mut cells []RasterCell) {
	columns, _ := row.grid.size()
	first := math.max(i64(0), -i64(start))
	end := math.min(i64(cells.len), i64(columns) - start)
	for i in first .. end {
		if cell := row.cell(int(start + i)) {
			cells[int(i)] = cell
		}
	}
}
