module vit

// Braille layout and color split follow radare2's libr/cons/stiv.c (pancake, MIT).
const braille_dots = [u8(1), 8, 2, 16, 4, 32, 64, 128]!
const foreground_thresholds = [16, 144, 208, 80, 48, 176, 240, 112]!

fn foreground_cell(pixels [8][3]u8) RasterCell {
	// Dither brightness into dots so solid colors still have visible foreground.
	mut mask := u8(0)
	mut sums := [3]int{}
	mut count := 0
	for i, rgb in pixels {
		if 3 * int(rgb[0]) + 6 * int(rgb[1]) + int(rgb[2]) >= 10 * foreground_thresholds[i] {
			mask |= braille_dots[i]
			count++
			for c in 0 .. 3 {
				sums[c] += rgb[c]
			}
		}
	}
	mut fg := [3]u8{}
	if count > 0 {
		for c in 0 .. 3 {
			fg[c] = u8(sums[c] / count)
		}
	}
	return RasterCell{
		glyph: rune(0x2800 + int(mask))
		fg:    if count > 0 { pack_rgb(fg) } else { none }
	}
}

fn mono_cell(pixels [8][3]u8) u8 {
	mut mask := u8(0)
	for i, rgb in pixels {
		if 3 * int(rgb[0]) + 6 * int(rgb[1]) + int(rgb[2]) >= 1280 {
			mask |= braille_dots[i]
		}
	}
	return mask
}

fn color_cell(pixels [8][3]u8) RasterCell {
	mut low := [255, 255, 255]!
	mut high := [3]int{}
	for rgb in pixels {
		for c in 0 .. 3 {
			value := int(rgb[c])
			if value < low[c] {
				low[c] = value
			}
			if value > high[c] {
				high[c] = value
			}
		}
	}
	// Split on the widest channel range to keep contrasts between hues.
	mut channel := 0
	for c in 1 .. 3 {
		if high[c] - low[c] > high[channel] - low[channel] {
			channel = c
		}
	}
	midpoint := (low[channel] + high[channel]) / 2
	mut mask := u8(0)
	mut sums := [2][3]int{}
	mut counts := [2]int{}
	for i, rgb in pixels {
		group := int(int(rgb[channel]) > midpoint)
		if group == 1 {
			mask |= braille_dots[i]
		}
		counts[group]++
		for c in 0 .. 3 {
			sums[group][c] += int(rgb[c])
		}
	}
	mut colors := [2][3]u8{}
	for i, count in counts {
		if count > 0 {
			for c in 0 .. 3 {
				colors[i][c] = u8(sums[i][c] / count)
			}
		}
	}
	return RasterCell{rune(0x2800 + int(mask)), pack_rgb(colors[1]), pack_rgb(colors[0])}
}
