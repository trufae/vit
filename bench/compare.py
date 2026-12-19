"""Render VIT's actual ANSI output with an 8x16 console font and score it against the source."""
import argparse
import csv
import hashlib
import json
import re
import subprocess
import shutil
import tempfile
import urllib.request
import zipfile
from pathlib import Path
from statistics import mean, median

import numpy as np
from PIL import Image
from skimage.metrics import structural_similarity

HERE = Path(__file__).resolve().parent
WIDTHS = (48, 96, 192)
KODAK = 'https://r0k.us/graphics/kodak/kodak/'
IMAGES = {
    'Parrots': (KODAK + 'kodim23.png', 'e3111a2fd4da24af15d6459ef9eacfe54106b38e27b4a21821b75c3f5d2d5baf'),
    'Lena': ('https://raw.githubusercontent.com/opencv/opencv/4.10.0/samples/data/lena.jpg',
             '7de7ed51a1594fff247f4cae2301eceacf5313d6011e37b4a4c8733f7bb72c07'),
    'Stream': (KODAK + 'kodim13.png', 'bc34a3ce58dea09dce1704c997171602de90cb34d0c8503a988b77f473d39b08'),
}
FONT = ('https://raw.githubusercontent.com/mikebeaton/terminus-font-4.49.1/master/ter-u16n.bdf',
        '5197662b22bf9f3e68d4af9f969a7fefa3edae40dd82ae969a147381130fb4ae')


def asset(folder, url, sha):
    path = folder / url.split('/')[-1]
    if path.exists():
        data = path.read_bytes()
    else:
        with urllib.request.urlopen(url, timeout=30) as response:
            data = response.read()
    if hashlib.sha256(data).hexdigest() != sha:
        raise ValueError(f'Unexpected checksum for {path}')
    if not path.exists():
        path.write_bytes(data)
    return path


def load_font(path):
    glyphs = {}
    for entry in path.read_text('ascii').split('STARTCHAR ')[1:]:
        code = int(entry.split('ENCODING ')[1].splitlines()[0])
        bits = bytes.fromhex(entry.split('BITMAP\n')[1].split('ENDCHAR')[0])
        glyphs[chr(code)] = np.unpackbits(np.frombuffer(bits, np.uint8)).reshape(16, 8).astype(bool)
    return glyphs


def palette(index):
    if 232 <= index <= 255:
        return (8 + 10 * (index - 232),) * 3
    if 16 <= index < 232:
        levels = (0, 95, 135, 175, 215, 255)
        return tuple(levels[(index - 16) // step % 6] for step in (36, 6, 1))
    raise ValueError(f'Unexpected theme-dependent color {index}')


def paint(ansi, cols, rows, font):
    """Decode VIT's SGR subset. Never approximate Braille dots as filled rectangles."""
    default = [(0, 0, 0), (255, 255, 255)]
    colors = default.copy()
    ink, paper, masks = [], [], []
    lines = ansi.split('\n')
    if len(lines) != rows + 1 or lines[-1]:
        raise ValueError('Wrong number of rows or missing final newline')
    for y, line in enumerate(lines[:-1]):
        for part in re.split(r'(\x1b\[[0-9;]+m)', line):
            if part.startswith('\x1b['):
                codes = list(map(int, part[2:-1].split(';')))
                if codes == [0]:
                    colors = default.copy()
                elif codes[0] in (38, 48) and len(codes) == 3 and codes[1] == 5:
                    colors[codes[0] == 38] = palette(codes[2])
                elif codes[0] in (38, 48) and len(codes) == 5 and codes[1] == 2:
                    colors[codes[0] == 38] = codes[2:]
                else:
                    raise ValueError(f'Unsupported SGR sequence {codes}')
            else:
                for glyph in part:
                    masks.append(font[glyph])
                    ink.append(colors[1])
                    paper.append(colors[0])
        if len(ink) != (y + 1) * cols:
            raise ValueError(f'Unexpected width at row {y}')
    tiles = np.where(np.asarray(masks)[..., None], np.asarray(ink, np.uint8)[:, None, None],
                     np.asarray(paper, np.uint8)[:, None, None])
    pixels = tiles.reshape(rows, cols, 16, 8, 3).transpose(0, 2, 1, 3, 4)
    return Image.fromarray(pixels.reshape(rows * 16, cols * 8, 3))


def run(binary, raw, size, cols, rows, prefix, filtered=None):
    cmd = [binary, raw, *map(str, (*size, cols, rows)), prefix]
    if filtered is not None:
        cmd.append(filtered)
    output = subprocess.check_output(cmd, text=True)
    for line in output.splitlines():
        mode, depth, sampling, raster, render = line.split()
        suffix = '' if sampling == 'nearest' else '.lanczos'
        frame = Path(f'{prefix}{suffix}.{mode}.{depth}.ansi')
        yield mode, depth, sampling, int(raster), int(render), frame


def compare(out, baseline):
    assets = out / 'assets'
    assets.mkdir(parents=True, exist_ok=True)
    (out / 'frames').mkdir(exist_ok=True)
    font = load_font(asset(assets, *FONT))
    for name, source in IMAGES.items():
        path = asset(assets, *source)
        original = Image.open(path).convert('RGB')
        reference = np.asarray(original)
        raw = path.with_suffix('.rgb')
        raw.write_bytes(original.tobytes())
        for cols in WIDTHS:
            rows = round(cols * original.height / (2 * original.width))
            print(f'{name} {cols}×{rows}', flush=True)
            prefix = out / 'frames' / f'{name}-{cols}'
            filtered = assets / prefix.name
            for scale in (1, 2):
                size = (cols * scale, rows * 2 * scale)
                data = original.resize(size, Image.Resampling.LANCZOS).tobytes()
                Path(f'{filtered}.{scale}x{2 * scale}.rgb').write_bytes(data)
            old = {}
            if baseline:
                (out / 'baseline').mkdir(exist_ok=True)
                for mode, depth, _, raster, render, frame in run(
                        baseline, raw, original.size, cols, rows, out / 'baseline' / prefix.name):
                    old[mode, depth] = (raster, render, frame)
            for mode, depth, sampling, raster, render, frame in run(
                    out / 'measure', raw, original.size, cols, rows, prefix, filtered):
                old_raster = old_render = None
                if sampling == 'nearest' and (mode, depth) in old:
                    old_raster, old_render, previous = old.pop((mode, depth))
                    if previous.read_bytes() != frame.read_bytes():
                        raise ValueError(f'ANSI output differs from baseline for {frame}')
                rendered = paint(frame.read_text('utf-8'), cols, rows, font)
                rendered.save(frame.with_suffix('.png'), compress_level=2)
                # Compare at the same original resolution for every terminal width.
                pixels = np.asarray(rendered.resize(original.size, Image.Resampling.LANCZOS))
                score = structural_similarity(reference, pixels, data_range=255, channel_axis=2)
                yield dict(image=name, original=path.relative_to(out).as_posix(), cols=cols, rows=rows,
                           mode=mode, depth=depth, sampling=sampling, ssim=round(100 * score, 4),
                           size=frame.stat().st_size, raster_ns=raster or None, render_ns=render or None,
                           baseline_raster_ns=old_raster, baseline_render_ns=old_render,
                           frame=frame.relative_to(out).as_posix())
            if old:
                raise ValueError(f'Baseline modes missing from current output: {list(old)}')


def report(records):
    modes = list(dict.fromkeys(r['mode'] for r in records))
    scores = {(r['image'], r['mode'], r['depth'], r['sampling'], r['cols']): r['ssim']
              for r in records}
    has_baseline = any(r['baseline_render_ns'] for r in records)
    lines = ['# VIT rendering comparison', '',
             'RGB SSIM × 100 against the original photos. Higher is closer. '
             'See `bench/README.md` for reproduction steps and limitations.', '',
             '## Truecolor quality and performance', '',
             'Scores are means over three photos. Times are median ns per cell across nine '
             'nearest-neighbor cases. Render includes sampling and ANSI encoding.']
    if has_baseline:
        lines.extend(['', 'Time changes compare the current median with v0.1.0. Negative means faster. '
                      'All original modes produced byte-identical ANSI on the unfiltered images. '
                      'Mosaic is new.'])
    headings = ['Mode', '48 cols', '96 cols', '192 cols']
    for label in ('Raster', 'Render'):
        headings += [label + ' v0.1.0', label + ' now', 'Δ time'] if has_baseline else [label]
    lines.extend(['', '| ' + ' | '.join(headings) + ' |', '|---|' + '---:|' * (len(headings) - 1)])
    for mode in modes:
        rows = [r for r in records if r['mode'] == mode and r['depth'] == 'truecolor'
                and r['sampling'] == 'nearest']
        values = [f'{mean(r["ssim"] for r in rows if r["cols"] == cols):.2f}%' for cols in WIDTHS]
        for field in ('raster_ns', 'render_ns'):
            elapsed = median(r[field] / (r['cols'] * r['rows']) for r in rows)
            if has_baseline:
                before = [r['baseline_' + field] / (r['cols'] * r['rows'])
                          for r in rows if r['baseline_' + field]]
                old = median(before) if before else None
                values.extend([f'{old:.2f}' if old else '—', f'{elapsed:.2f}',
                               f'{elapsed / old - 1:+.1%}' if old else '—'])
            else:
                values.append(f'{elapsed:.2f}')
        lines.append(f'| `{mode}` | ' + ' | '.join(values) + ' |')
    lines.extend(['', '## Truecolor sampling comparison', '',
                  '| Mode | Nearest 48 | Nearest 96 | Nearest 192 | Lanczos 48 | Lanczos 96 | Lanczos 192 |',
                  '|---|---:|---:|---:|---:|---:|---:|'])
    for mode in modes:
        values = [mean(scores[name, mode, 'truecolor', sampling, cols] for name in IMAGES)
                  for sampling in ('nearest', 'lanczos') for cols in WIDTHS]
        lines.append(f'| `{mode}` | ' + ' | '.join(f'{v:.2f}%' for v in values) + ' |')
    heights = {(r['image'], r['cols']): r['rows'] for r in records}
    labels = [f'{name} {cols}×{heights[name, cols]}' for name in IMAGES for cols in WIDTHS]
    for depth in ('truecolor', 'ansi256'):
        for sampling in ('nearest', 'lanczos'):
            lines.extend(['', f'## {depth} · {sampling}', '', '| Mode | ' + ' | '.join(labels) + ' |',
                          '|---|' + '---:|' * len(labels)])
            for mode in modes:
                if mode in ('ascii', 'braille_mono') and depth == 'ansi256':
                    continue
                values = [scores[name, mode, depth, sampling, cols] for name in IMAGES for cols in WIDTHS]
                lines.append(f'| `{mode}` | ' + ' | '.join(f'{v:.2f}%' for v in values) + ' |')
    return '\n'.join(lines) + '\n'


def build_baseline(v, directory):
    # Compile the identical driver against the tag without touching the checkout.
    src = directory / 'vit'
    archive = directory / 'release.zip'
    subprocess.run(['git', 'archive', '--format=zip', '-o', archive, 'v0.1.0', '*.v', 'v.mod'],
                   check=True)
    with zipfile.ZipFile(archive) as release:
        release.extractall(src)
    (src / 'bench').mkdir(exist_ok=True)
    shutil.copyfile(HERE / 'measure.v', src / 'bench/measure.v')
    binary = directory / 'baseline'
    subprocess.run([v, '-prod', '-o', binary, 'bench/measure.v'], cwd=src, check=True)
    return binary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, default=Path('build/compare'))
    parser.add_argument('--baseline', action='store_true', help='compare against the local v0.1.0 tag')
    parser.add_argument('--v', default='v', help='V compiler')
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    v = shutil.which(args.v)
    if not v:
        parser.error(f'V compiler not found: {args.v}')
    v = Path(v).resolve()
    subprocess.run([v, '-prod', '-o', args.out / 'measure', HERE / 'measure.v'], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        baseline = build_baseline(v, Path(tmp)) if args.baseline else None
        records = list(compare(args.out, baseline))
    with (args.out / 'scores.csv').open('w', newline='') as f:
        writer = csv.DictWriter(f, fieldnames=records[0])
        writer.writeheader()
        writer.writerows(records)
    page = (HERE / 'report.html').read_text().replace('/*RESULTS*/', json.dumps(records))
    (args.out / 'index.html').write_text(page)
    table = report(records)
    (args.out / 'results.md').write_text(table)
    print(table)


if __name__ == '__main__':
    main()
