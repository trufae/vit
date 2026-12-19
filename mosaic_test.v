module vit

fn test_mosaic_fits_each_shape_with_two_colors() {
	// Bit i is the color of sample i in row-major order, independent of Braille dot order.
	for i, mask in [0x0f, 0x55, 0xa5, 0x05, 0x0a, 0x50, 0xa0, 0xfc, 0xc0] {
		mut rgb := []u8{}
		for bit in 0 .. 8 {
			if mask & (1 << bit) != 0 {
				rgb << [u8(240), 40, 100]
			} else {
				rgb << [u8(20), 210, 80]
			}
		}
		glyph := [`▀`, `▌`, `▚`, `▘`, `▝`, `▖`, `▗`, `▆`, `▂`][i]
		cell := raster_cells(rgb, 2, 4, .mosaic)![0]
		assert cell == RasterCell{glyph, u32(0xf02864), u32(0x14d250)}
		assert render(rgb, 2, 4, .mosaic)! == '\x1b[0m\x1b[38;2;240;40;100m\x1b[48;2;20;210;80m' + glyph.str() + '\x1b[0m\n'
	}
}

fn test_mosaic_partial_edges_matte_and_screen() {
	assert Mode.mosaic.ascii_fallback() == .ascii_background
	solid := raster_cells([u8(11), 22, 33], 1, 1, .mosaic)!
	assert solid == [RasterCell{` `, u32(0x0b1621), u32(0x0b1621)}]
	rgb := [u8(255), 0, 0, 0, 0, 255]
	assert raster_cells(rgb, 1, 2, .mosaic)! == [RasterCell{`▆`, u32(0x0000ff), u32(0xff0000)}]
	mut screen := Screen{}
	first := screen.update(rgb, 2, 1, 2, 4, .mosaic, color_depth: .ansi256)!
	second := screen.update(rgb, 2, 1, 2, 4, .mosaic, color_depth: .ansi256)!
	assert first == '\x1b[1;1H\x1b[38;5;196m\x1b[48;5;21m▌\x1b[0m'
	assert second == ''
	img := raster([u8(255), 0, 0, 128, 0, 0, 0, 0], 2, 1, .rgba8)!
	view := img.grid(1, 1, .mosaic, matte: 0x0000ff)!
	assert view.row(0)?.cell(0)? == RasterCell{`▌`, u32(0x80007f), u32(0x0000ff)}
}
