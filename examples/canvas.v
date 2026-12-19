import strings
import vit

const sky = u32(0x10162e)

// Tilt the rings. Draw the far side behind the planet and the near side over it.
fn planet(x int, y int) u32 {
	v := y + x / 4
	ring := x * x + 25 * v * v
	radius := x * x + y * y
	if v >= 0 || radius > 30 * 30 {
		if ring >= 43 * 43 && ring < 57 * 57 {
			return 0xffde9d
		}
		if ring >= 60 * 60 && ring < 70 * 70 {
			return 0xe88885
		}
	}
	if radius > 30 * 30 {
		return 0 // Fully transparent, leaving the stars underneath.
	}
	band := v + x * x / 120
	base := if band < -19 {
		0xffe6aa
	} else if band < -9 {
		0xffae79
	} else if band < -5 {
		0xffdd94
	} else if band < 7 {
		0xfb816c
	} else if band < 18 {
		0xce5369
	} else {
		0x8e416c
	}
	// Shade the lower right limb.
	if (x + 10) * (x + 10) + (y + 6) * (y + 6) > 32 * 32 {
		return u32((base >> 1) & 0x7f7f7f) + 0x100d2e
	}
	return u32(base)
}

fn main() {
	mut rgba := []u8{cap: 160 * 80 * 4}
	for y in 0 .. 80 {
		for x in 0 .. 160 {
			color := planet(x - 80, y - 40)
			rgba << [u8(color >> 16), u8(color >> 8), u8(color), u8(if color == 0 { 0 } else { 255 })]
		}
	}
	image := vit.raster(rgba, 160, 80, .rgba8)!
	view := image.grid(80, 20, .mosaic, matte: sky)!
	mut out := strings.new_builder(4096)
	depth := vit.ColorDepth.truecolor
	for y in 0 .. 20 {
		// Draw only the middle 64 columns over a star field.
		mut cells := []vit.RasterCell{len: 64}
		for x in 0 .. cells.len {
			star := (x * 37 + y * 17 + x * y * 3) % 97
			glyph := if star == 0 {
				`+`
			} else if star < 5 {
				`.`
			} else {
				` `
			}
			cells[x] = vit.RasterCell{ glyph: glyph, fg: u32(0x93bded), bg: sky }
		}
		row := view.row(y) or { continue }
		row.draw(8, mut cells)
		for cell in cells {
			depth.write_color(mut out, cell.fg or { u32(0xffffff) }, false)
			depth.write_color(mut out, cell.bg or { sky }, true)
			out.write_rune(cell.glyph)
		}
		out.write_string('\x1b[0m\n')
	}
	print(out.str())
}
