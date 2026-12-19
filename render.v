module vit

import strings

const reset = '\x1b[0m'
const max_scaled_dimension = 4096

// render converts packed RGB8 to terminal text. Braille and mosaic cells cover 2×4 pixels.
// ASCII and half-block cells cover 1×2 pixels. Rows end with a newline.
pub fn render(rgb []u8, width int, height int, mode Mode, options RenderOptions) !string {
	return render_raster(rgb, width, height, width, height, mode, options)
}

// render_scaled samples packed RGB8 directly at the output pixel dimensions.
// It uses nearest-neighbor scaling without allocating an upscaled RGB buffer.
pub fn render_scaled(rgb []u8, width int, height int, output_width int, output_height int, mode Mode, options RenderOptions) !string {
	check_scaled_size(output_width, output_height)!
	return render_raster(rgb, width, height, output_width, output_height, mode, options)
}

fn check_scaled_size(output_width int, output_height int) ! {
	if output_width < 1 || output_height < 1 || output_width > max_scaled_dimension
		|| output_height > max_scaled_dimension {
		return error('scaled STIV dimensions must be between 1 and ${max_scaled_dimension}')
	}
}

fn render_raster(rgb []u8, source_width int, source_height int, width int, height int, mode Mode, options RenderOptions) !string {
	grid := rgb_grid(rgb, source_width, source_height, width, height, mode)!
	columns, rows := grid.size()
	mut cells := []Cell{len: columns}
	bytes_per_cell := if mode.is_ascii() { 1 } else { 3 }
	mut out := strings.new_builder((columns * bytes_per_cell + 1) * rows)
	if mode.uses_color() {
		out.write_string(reset)
	}
	for row in 0 .. rows {
		grid.fill_row(row, mut cells)
		options.prepare_row(row, mode, mut cells)
		write_cells(mut out, cells, mode, options.color_depth)
		if mode.uses_color() {
			out.write_string(reset)
		}
		out.write_u8(`\n`)
	}
	return out.str()
}

struct Cell {
	glyph rune
mut:
	// Background and foreground are packed RGB until encoded for ANSI output.
	colors [2]u32
}

fn encode_colors(mut cells []Cell, mode Mode, depth ColorDepth) {
	if depth != .ansi256 || !mode.uses_color() {
		return
	}
	background := mode.uses_background()
	for mut cell in cells {
		cell.colors[1] = ansi256_index(cell.colors[1])
		if background {
			cell.colors[0] = ansi256_index(cell.colors[0])
		}
	}
}

fn write_cells(mut out strings.Builder, cells []Cell, mode Mode, depth ColorDepth) {
	if mode == .ascii {
		for cell in cells {
			out.write_u8(u8(cell.glyph))
		}
		return
	}
	mut previous := [2]u32{}
	mut color_set := false
	ascii := mode.is_ascii()
	color := mode.uses_color()
	background := mode.uses_background()
	for cell in cells {
		if color && (background || !ascii || cell.glyph != ` `) {
			if !color_set || cell.colors[1] != previous[1] {
				write_encoded_color(mut out, cell.colors[1], depth, false)
			}
			if background && (!color_set || cell.colors[0] != previous[0]) {
				write_encoded_color(mut out, cell.colors[0], depth, true)
			}
			previous = cell.colors
			color_set = true
		}
		if ascii {
			out.write_u8(u8(cell.glyph))
		} else {
			out.write_rune(cell.glyph)
		}
	}
}

// Full-frame RGB output uses compact colors for the previous-frame cache.
fn (g &Grid) fill_row(y int, mut cells []Cell) {
	row := g.row(y) or { return }
	for x in 0 .. cells.len {
		cell := row.rgb_cell(x)
		cells[x] = Cell{cell.glyph, [cell.bg or { u32(0) }, cell.fg or { u32(0) }]!}
	}
}

// raster_cells converts packed RGB to row-major cells without ANSI escapes.
pub fn raster_cells(rgb []u8, width int, height int, mode Mode) ![]RasterCell {
	return rgb_grid(rgb, width, height, width, height, mode)!.cells()
}

// raster_cells_scaled takes output dimensions in pixels, including partial cells.
pub fn raster_cells_scaled(rgb []u8, width int, height int, output_width int, output_height int, mode Mode) ![]RasterCell {
	check_scaled_size(output_width, output_height)!
	return rgb_grid(rgb, width, height, output_width, output_height, mode)!.cells()
}

fn (g &Grid) cells() []RasterCell {
	columns, rows := g.size()
	mut result := []RasterCell{len: columns * rows}
	for y in 0 .. rows {
		row := g.row(y) or { continue }
		for x in 0 .. columns {
			result[y * columns + x] = row.rgb_cell(x)
		}
	}
	return result
}

// RGB output has a fixed color layout per mode. Invisible foreground ink
// is black so a change in its shade doesn't trigger an ANSI update.
fn (row &Row) rgb_cell(x int) RasterCell {
	column := i64(x) * row.grid.mode.cell_width()
	cell := row.opaque_cell(column, row.grid.column(column))
	if (row.grid.mode == .ascii_color && cell.glyph == ` `)
		|| (row.grid.mode == .braille_foreground && cell.fg == none) {
		return RasterCell{ glyph: cell.glyph, fg: u32(0) }
	}
	return cell
}
