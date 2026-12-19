module vit

import math

const ascii_ramp = ' `.,-:+*%$#'

fn pack_rgb(rgb [3]u8) u32 {
	return u32(rgb[0]) << 16 | u32(rgb[1]) << 8 | u32(rgb[2])
}

fn block_rgb(rgb [3]u8, gray bool) u32 {
	if gray {
		level := u32((3 * int(rgb[0]) + 6 * int(rgb[1]) + int(rgb[2])) / 10)
		return level * 0x010101
	}
	return pack_rgb(rgb)
}

fn pair_cell(top Sample, bottom Sample, matte [3]u8, mode Mode) ?RasterCell {
	alpha_sum := top.alpha + bottom.alpha
	if alpha_sum == 0 { return none }
	if mode in [.blocks, .blocks_gray] {
		fg := block_rgb(top.composite(matte), mode == .blocks_gray)
		bg := block_rgb(bottom.composite(matte), mode == .blocks_gray)
		if top.alpha == 0 { return RasterCell{ glyph: `▄`, fg: bg } }
		if bottom.alpha == 0 { return RasterCell{ glyph: `▀`, fg: fg } }
		return RasterCell{if fg == bg { ` ` } else { `▀` }, fg, bg}
	}
	// Opacity reduces glyph density without darkening the ink.
	mut sum := 0
	mut color := [3]u8{}
	for i in 0 .. 3 {
		channel := int(top.rgb[i]) * top.alpha + int(bottom.rgb[i]) * bottom.alpha
		sum += channel
		color[i] = u8(channel / alpha_sum)
	}
	return ascii_cell(sum / 255, color, mode, alpha_sum == 510)
}

// RGB pairs are always opaque. Skip alpha weighting and compositing.
fn rgb_pair(top [3]u8, bottom [3]u8, mode Mode) RasterCell {
	if mode in [.blocks, .blocks_gray] {
		fg := block_rgb(top, mode == .blocks_gray)
		bg := block_rgb(bottom, mode == .blocks_gray)
		return RasterCell{if fg == bg { ` ` } else { `▀` }, fg, bg}
	}
	mut sum := 0
	mut color := [3]u8{}
	for i in 0 .. 3 {
		channel := int(top[i]) + bottom[i]
		sum += channel
		color[i] = u8(channel / 2)
	}
	return ascii_cell(sum, color, mode, true)
}

fn ascii_cell(sum int, color [3]u8, mode Mode, opaque bool) RasterCell {
	index := math.min(sum / (6 * (255 / ascii_ramp.len)), ascii_ramp.len - 1)
	return RasterCell{
		glyph: rune(ascii_ramp[index])
		fg:    if mode != .ascii { pack_rgb(color) } else { none }
		bg:    if mode == .ascii_background && opaque {
			pack_rgb([color[0] / 2, color[1] / 2, color[2] / 2]!)
		} else {
			none
		}
	}
}
