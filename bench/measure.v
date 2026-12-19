module main

import os
import time
import vit

const warmup = 3
const trials = 21

// Time public calls including allocation but excluding decoding, file I/O and terminal display.
fn measure(rgb []u8, w int, h int, cols int, rows int, mode vit.Mode, prefix string, timed bool) ! {
	sx, sy := mode.cell_size()
	ow, oh := cols * sx, rows * sy
	mut raster := []u64{}
	if timed {
		for i in 0 .. warmup + trials {
			start := time.sys_mono_now()
			cells := vit.raster_cells_scaled(rgb, w, h, ow, oh, mode)!
			elapsed := time.sys_mono_now() - start
			if cells.len != cols * rows {
				return error('unexpected cell count')
			}
			if i >= warmup {
				raster << elapsed
			}
		}
		raster.sort()
	}
	for depth in [vit.ColorDepth.truecolor, .ansi256] {
		if depth == .ansi256 && mode in [.ascii, .braille_mono] {
			continue
		}
		mut times := []u64{}
		reps := if timed { warmup + trials } else { 1 }
		for i in 0 .. reps {
			start := time.sys_mono_now()
			frame := vit.render_scaled(rgb, w, h, ow, oh, mode, color_depth: depth)!
			elapsed := time.sys_mono_now() - start
			if i >= warmup {
				times << elapsed
			}
			if i == reps - 1 {
				os.write_file('${prefix}.${mode}.${depth}.ansi', frame)!
			}
		}
		times.sort()
		raster_ns := if timed { raster[raster.len / 2] } else { u64(0) }
		render_ns := if timed { times[times.len / 2] } else { u64(0) }
		sampling := if timed { 'nearest' } else { 'lanczos' }
		println('${mode} ${depth} ${sampling} ${raster_ns} ${render_ns}')
	}
}

fn main() {
	if os.args.len !in [7, 8] {
		eprintln('usage: measure input.rgb width height columns rows output-prefix [prefiltered-prefix]')
		exit(1)
	}
	rgb := os.read_bytes(os.args[1])!
	w, h := os.args[2].int(), os.args[3].int()
	cols, rows := os.args[4].int(), os.args[5].int()
	prefix := os.args[6]
	for index := 0; ; index++ {
		mode := vit.Mode.from(index) or { break }
		measure(rgb, w, h, cols, rows, mode, prefix, true)!
		if os.args.len == 8 {
			sx, sy := mode.cell_size()
			filtered := '${os.args[7]}.${sx}x${sy}.rgb'
			measure(os.read_bytes(filtered)!, cols * sx, rows * sy, cols, rows, mode,
				prefix + '.lanczos', false)!
		}
	}
}
