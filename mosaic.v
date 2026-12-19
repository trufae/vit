module vit

// Swapping ink and paper covers the complementary shapes. The last two
// candidates isolate the top and bottom sample rows respectively.
const mosaic_glyphs = [`▀`, `▌`, `▚`, `▘`, `▝`, `▖`, `▗`, `▆`, `▂`]!

fn mosaic_cell(pixels [8][3]u8) RasterCell {
	mut sums := [9][3]int{}
	mut scores := [9]int{}
	mut total := [3]int{}
	for c in 0 .. 3 {
		tl := int(pixels[0][c]) + pixels[2][c]
		tr := int(pixels[1][c]) + pixels[3][c]
		bl := int(pixels[4][c]) + pixels[6][c]
		br := int(pixels[5][c]) + pixels[7][c]
		total[c] = tl + tr + bl + br
		top := int(pixels[0][c]) + pixels[1][c]
		bottom := int(pixels[6][c]) + pixels[7][c]
		parts := [tl + tr, tl + bl, tl + br, tl, tr, bl, br, top, bottom]!
		// Minimize squared RGB error by maximizing between-group variance.
		// For k of 8 pixels this is proportional to (8*sum - k*total)^2 / (k*(8-k)).
		for i, sum in parts {
			sums[i][c] = sum
			scores[i] += if i < 3 {
				3 * square(2 * sum - total[c])
			} else {
				square(4 * sum - total[c])
			}
		}
	}
	mut best := 0
	for i in 1 .. scores.len {
		if scores[i] > scores[best] {
			best = i
		}
	}
	n := if best < 3 { 4 } else { 2 }
	mut fg := [3]u8{}
	mut bg := [3]u8{}
	for c in 0 .. 3 {
		sum := sums[best][c]
		fg[c] = u8((sum + n / 2) / n)
		bg[c] = u8((total[c] - sum + (8 - n) / 2) / (8 - n))
	}
	if fg == bg {
		return RasterCell{` `, pack_rgb(fg), pack_rgb(bg)}
	}
	// The top quarter is represented by the inverse of the lower three quarters.
	if mosaic_glyphs[best] == `▆` {
		return RasterCell{`▆`, pack_rgb(bg), pack_rgb(fg)}
	}
	return RasterCell{mosaic_glyphs[best], pack_rgb(fg), pack_rgb(bg)}
}
