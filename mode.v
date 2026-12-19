module vit

pub enum Mode {
	blocks
	blocks_gray
	braille
	braille_foreground
	braille_mono
	ascii
	ascii_color
	ascii_background
	mosaic
}

pub fn (mode Mode) is_ascii() bool {
	return mode in [.ascii, .ascii_color, .ascii_background]
}

// cell_width is the number of horizontal pixels in a cell. Its height is twice this value.
pub fn (mode Mode) cell_width() int {
	return if mode in [.braille, .braille_mono, .braille_foreground, .mosaic] { 2 } else { 1 }
}

// ascii_fallback keeps the color treatment when a terminal cannot show Unicode glyphs.
pub fn (mode Mode) ascii_fallback() Mode {
	return match mode {
		.braille, .blocks, .mosaic { .ascii_background }
		.braille_foreground { .ascii_color }
		.braille_mono, .blocks_gray { .ascii }
		else { mode }
	}
}

fn (mode Mode) uses_color() bool {
	return mode !in [.braille_mono, .ascii]
}

fn (mode Mode) uses_background() bool {
	return mode in [.braille, .ascii_background, .blocks, .blocks_gray, .mosaic]
}

// cell_size returns the horizontal and vertical samples per cell.
pub fn (mode Mode) cell_size() (int, int) {
	w := mode.cell_width()
	return w, w * 2
}
