module vit

fn test_raster_rejects_bad_dimensions_and_borrows_pixels() {
	assert raster([], 0, 1, .rgb8) == none
	assert raster([u8(1), 2, 3], max_i32, max_i32, .rgba8) == none
	assert raster([u8(1), 2, 3, 4], 1, 1, .rgb8) == none
	mut pixels := [u8(0), 0, 0]
	img := raster(pixels, 1, 1, .rgb8)!
	assert img.grid(0, 1, .ascii) == none
	view := img.grid(1, 1, .ascii)!
	assert view.row(-1) == none
	assert view.row(1) == none
	row := view.row(0)?
	assert row.cell(0)?.glyph == ` `
	pixels[0], pixels[1], pixels[2] = 255, 255, 255
	assert row.cell(0)?.glyph == `#`
	assert row.cell(1) == none
}

fn test_rgba_draw_clips_and_preserves_transparent_cells() {
	img := raster([u8(255), 0, 0, 255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 0, 0, 0, 0, 255, 128, 0,
		0, 0, 0], 3, 2, .rgba8)!
	view := img.grid(3, 1, .blocks, matte: 0xffffff)!
	row := view.row(0)?
	under := RasterCell{ glyph: `.`, fg: u32(123) }
	mut cells := []RasterCell{len: 5, init: under}
	row.draw(-1, mut cells)
	assert cells == [under, RasterCell{ glyph: `▀`, fg: u32(0xff0000) },
		RasterCell{ glyph: `▄`, fg: u32(0x7f7fff) }, under, under]
	row.draw(1, mut cells[..1])
	assert cells[0] == cells[2]
	row.draw(max_i32, mut cells)
	assert cells[4] == under
}

fn test_alpha_changes_density_and_composites_only_visible_braille() {
	img := raster([u8(255), 255, 255, 128], 1, 1, .rgba8)!
	row := img.grid(1, 1, .ascii_background)!.row(0)?
	assert row.cell(0)? == RasterCell{ glyph: `:`, fg: u32(0xffffff) }
	braille := img.grid(1, 1, .braille, matte: 0x0000ff)!.row(0)?
	assert braille.cell(0)?.bg? == 0x8080ff
	empty := raster([u8(255), 255, 255, 0], 1, 1, .rgba8)!
	for mode in [Mode.braille, .braille_mono, .braille_foreground, .blocks, .blocks_gray, .ascii,
		.ascii_color, .ascii_background, .mosaic] {
		assert empty.grid(1, 1, mode, matte: 0xffffff)!.row(0)?.cell(0) == none
	}
}

fn test_clipped_sampling_and_ascii_fallback() {
	img := raster([u8(0), 0, 0, 255, 255, 255], 2, 1, .rgb8)!
	center := img.grid(5, 1, .ascii)!.row(0)?
	edge := img.grid(5, 1, .ascii, sampling: .edge)!.row(0)?
	assert center.cell(2)?.glyph == `#`
	assert edge.cell(2)?.glyph == ` `
	assert edge.cell(3)?.glyph == `#`
	assert Mode.braille.ascii_fallback() == .ascii_background
	assert Mode.braille_foreground.ascii_fallback() == .ascii_color
	assert Mode.blocks_gray.ascii_fallback() == .ascii
}

fn test_scaled_cells_use_the_same_samples_as_the_canvas() {
	rgb := [u8(255), 12, 14, 111, 130, 100, 220, 240, 100, 250, 145, 175]
	img := raster(rgb, 2, 2, .rgb8)!
	for mode in [Mode.braille, .braille_mono, .braille_foreground, .blocks, .blocks_gray, .ascii,
		.ascii_color, .ascii_background, .mosaic] {
		w, h := mode.cell_size()
		view := img.grid(5, 3, mode)!
		expected := raster_cells_scaled(rgb, 2, 2, 5 * w, 3 * h, mode)!
		mut cells := []RasterCell{len: 15}
		for y in 0 .. 3 {
			row := view.row(y)?
			row.draw(0, mut cells[y * 5..y * 5 + 5])
		}
		assert cells == expected
	}
}

fn test_rgb_shortcut_matches_opaque_rgba() {
	mut rgb := []u8{}
	mut rgba := []u8{}
	for i in 0 .. 35 {
		color := [u8(11 * i), u8(67 * i), u8(53 * i)]
		rgb << color
		rgba << color
		rgba << u8(255)
	}
	a := raster(rgb, 7, 5, .rgb8)!
	b := raster(rgba, 7, 5, .rgba8)!
	for mode in [Mode.blocks, .blocks_gray, .ascii, .ascii_color, .ascii_background, .braille,
		.braille_foreground, .braille_mono, .mosaic] {
		for sampling in [Sampling.center, .edge] {
			left := a.grid(5, 3, mode, sampling: sampling)!
			right := b.grid(5, 3, mode, sampling: sampling)!
			for y in 0 .. 3 {
				for x in 0 .. 5 {
					assert left.row(y)?.cell(x)? == right.row(y)?.cell(x)?
				}
			}
		}
	}
}
