import vit

fn main() {
	// Render a slice through the RGB cube with the terminal's 256-color palette.
	mut rgb := []u8{cap: 64 * 24 * 3}
	for y in 0 .. 24 {
		for x in 0 .. 64 {
			rgb << [u8(x * 255 / 63), u8(y * 255 / 23), u8((63 - x) * 255 / 63)]
		}
	}
	print(vit.render(rgb, 64, 24, .blocks, color_depth: .ansi256)!)
}
