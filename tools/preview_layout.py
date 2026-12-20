#!/usr/bin/env python3
"""Rough layout preview from the offline mock (tests/dump_layout.lua output).

    python3 tools/preview_layout.py dump.txt out.png [scale]

Draws backdrops, textures, status bars and text at the positions the addon code asks for,
using the addon's own TGA files. It is a geometry check for development only: fonts, masks,
blending and the 3D/2D portraits differ from the game, so it is never a screenshot.
"""
from pathlib import Path
import sys

from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parent.parent
FONT = str(REPO / 'WordLens/Fonts/Geist-Regular.ttf')
_cache = {}


def art(path):
    if path in _cache:
        return _cache[path]
    im = None
    p = path.replace('\\', '/')
    if p.startswith('Interface/AddOns/'):
        f = REPO / p[len('Interface/AddOns/'):]
        if f.is_file():
            im = Image.open(f).convert('RGBA')
    _cache[path] = im
    return im


def tint(im, r, g, b, a):
    px = Image.new('RGBA', im.size, (int(r * 255), int(g * 255), int(b * 255), int(a * 255)))
    return Image.composite(Image.new('RGBA', im.size), im, Image.new('L', im.size, 0)) if a <= 0 else \
        Image.fromarray(__import__('numpy').clip(__import__('numpy').asarray(im, float) * __import__('numpy').asarray(px, float) / 255, 0, 255).astype('uint8'), 'RGBA')


def main():
    dump, out = sys.argv[1], sys.argv[2]
    k = float(sys.argv[3]) if len(sys.argv) > 3 else 2.0
    rows = [line.rstrip('\n').split('\t') for line in open(dump, encoding='utf-8') if line.strip()]
    xs = [float(r[2]) for r in rows] + [float(r[2]) + float(r[4]) for r in rows]
    ys = [float(r[3]) for r in rows] + [float(r[3]) + float(r[5]) for r in rows]
    x0, y0 = min(xs) - 10, min(ys) - 10
    W, H = int((max(xs) - x0 + 10) * k), int((max(ys) - y0 + 10) * k)
    canvas = Image.new('RGBA', (W, H), (52, 64, 48, 255))  # a muted "world" behind the UI

    def box(r):
        x, y, w, h = (float(v) for v in r[2:6])
        return int((x - x0) * k), int((y - y0) * k), max(1, int(w * k)), max(1, int(h * k))

    for r in rows:
        kind = r[0]
        if kind == 'B':
            x, y, w, h = box(r)
            bg = art(r[6])
            col = [float(v) for v in r[7:11]]
            edge = [float(v) for v in r[11:15]]
            if bg is not None:
                layer = tint(bg.resize((w, h)), *col)
            else:
                layer = Image.new('RGBA', (w, h), tuple(int(c * 255) for c in col))
            canvas.alpha_composite(layer, (x, y))
            if edge[3] > 0:
                d = ImageDraw.Draw(canvas, 'RGBA')
                d.rectangle([x, y, x + w - 1, y + h - 1], outline=tuple(int(c * 255) for c in edge), width=max(1, int(k)))
        elif kind == 'T':
            x, y, w, h = box(r)
            col = [float(v) for v in r[7:11]]
            alpha = float(r[12])
            if r[11] == '1':
                layer = Image.new('RGBA', (w, h), tuple(int(c * 255) for c in col[:3]) + (int(col[3] * alpha * 255),))
            else:
                src = art(r[6])
                if src is None:
                    continue
                if len(r) > 16:
                    l_, r_, t_, b_ = (float(v) for v in r[13:17])
                    W_, H_ = src.size
                    src = src.crop((int(round(l_ * W_)), int(round(t_ * H_)), max(int(round(l_ * W_)) + 1, int(round(r_ * W_))), max(int(round(t_ * H_)) + 1, int(round(b_ * H_)))))
                layer = tint(src.resize((w, h)), col[0], col[1], col[2], col[3] * alpha)
            canvas.alpha_composite(layer, (x, y))
        elif kind == 'S':
            x, y, w, h = box(r)
            col = [float(v) for v in r[7:11]]
            frac = max(0.0, min(1.0, float(r[11])))
            fw = max(0, int(w * frac))
            if fw == 0:
                continue
            src = art(r[6])
            if src is None:
                layer = Image.new('RGBA', (fw, h), tuple(int(c * 255) for c in col[:3]) + (255,))
            else:
                layer = tint(src.resize((w, h)).crop((0, 0, fw, h)), *col)
            canvas.alpha_composite(layer, (x, y))
        elif kind == 'F':
            x, y, w, h = box(r)
            text = r[6]
            col = tuple(int(float(v) * 255) for v in r[7:10]) + (int(float(r[10]) * float(r[13]) * 255),)
            size = float(r[11]) * k * 0.95
            font = ImageFont.truetype(FONT, max(6, int(size)))
            point = r[14]
            justify = r[12]
            d = ImageDraw.Draw(canvas, 'RGBA')
            lines = []
            for para in text.split('\n'):
                if w > 1:
                    cur = ''
                    for word in para.split(' '):
                        trial = (cur + ' ' + word).strip()
                        if cur and d.textlength(trial, font=font) > w:
                            lines.append(cur); cur = word
                        else:
                            cur = trial
                    lines.append(cur)
                else:
                    lines.append(para)
            tw = max(d.textlength(t, font=font) for t in lines)
            lh = int(size * 1.2)
            th = lh * len(lines)
            if w > 1:  # anchored width: wrap is ignored, justify inside the width
                tx = x + (w - tw if justify == 'RIGHT' else (w - tw) / 2 if justify == 'CENTER' else 0)
            else:
                tx = x - (tw if 'RIGHT' in point else 0 if 'LEFT' in point else tw / 2)
            if h > 1:
                ty = y + (h - th) / 2
            else:
                ty = y - (0 if 'TOP' in point else th if 'BOTTOM' in point else th / 2)
            for i, t in enumerate(lines):
                d.text((tx + 1, ty + i * lh + 1), t, font=font, fill=(0, 0, 0, col[3] // 2))
                d.text((tx, ty + i * lh), t, font=font, fill=col)
    canvas.convert('RGB').save(out)
    print('wrote', out, canvas.size)


if __name__ == '__main__':
    main()
