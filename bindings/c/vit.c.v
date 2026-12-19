module vit_c

import vit

$if windows {
	#include <windows.h>
}

@[export: 'vit_render']
fn render(rgb &u8, length uint, width i32, height i32, mode i32, depth i32) &char {
	return render_scaled(rgb, length, width, height, width, height, mode, depth)
}

@[export: 'vit_render_scaled']
fn render_scaled(rgb &u8, length uint, width i32, height i32, out_width i32, out_height i32, mode i32, depth i32) &char {
	if isnil(rgb) || length > max_i32 { return unsafe { nil } }
	kind := vit.Mode.from(mode) or { return unsafe { nil } }
	color_depth := vit.ColorDepth.from(depth) or { return unsafe { nil } }
	pixels := unsafe { rgb.vbytes(int(length)) }
	text := vit.render_scaled(pixels, width, height, out_width, out_height, kind, color_depth: color_depth) or {
		return unsafe { nil }
	}
	// The client may retain the string outside the V collector's reach.
	unsafe {
		size := text.len + 1
		out := C.malloc(uint(size))
		if !isnil(out) { vmemcpy(out, text.str, size) }
		text.free()
		return &char(out)
	}
}

@[export: 'vit_free']
fn release(text &char) {
	unsafe { C.free(text) }
}
