#!/usr/bin/env python3
"""The banner at the top of the book (Media/Hero.tga), like a game's cover art.

    python3 tools/make_hero.py                 # draw the built-in dusk valley
    python3 tools/make_hero.py picture.png     # or use your own picture (cropped to fit)
    python3 tools/make_hero.py picture.png 0.3 # ... the crop 30% of the way down instead of the centre

The picture is cropped to 3:1, sized to 512x171 (in a 512x256 texture), its top corners rounded like the book
and its lower part faded into the book's colour. After a new file: restart WoW fully.
"""
from pathlib import Path
import math
import random
import sys

import cairocffi as cairo
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent / 'WordLens'  # the addon folder
W, H = 512, 171   # the picture: 3:1, the book's width
TEX_H = 256       # the texture is a power of two; the rest below the picture is transparent
RADIUS = 16  # the book's corner


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(len(a)))


def ridge(rng, base, amp, rough, n=7):
    """A mountain line: sum of a few sines with random phases."""
    ph = [rng.uniform(0, 6.28) for _ in range(n)]
    return [base - sum(amp / (k + 1) ** rough * math.sin(x * (k + 1) * .011 + ph[k]) for k in range(n)) for x in range(W + 1)]


def scene(seed=7):
    rng = random.Random(seed)
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    c = cairo.Context(s)
    sky = cairo.LinearGradient(0, 0, 0, H)
    sky.add_color_stop_rgb(0, .10, .08, .22)
    sky.add_color_stop_rgb(.45, .36, .24, .52)
    sky.add_color_stop_rgb(.80, .93, .62, .52)
    sky.add_color_stop_rgb(1, 1.0, .80, .60)
    c.set_source(sky); c.paint()
    # stars
    for _ in range(60):
        x, y = rng.uniform(0, W), rng.uniform(0, H * .4)
        c.set_source_rgba(1, 1, 1, rng.uniform(.25, .8) * (1 - y / (H * .4)))
        c.arc(x, y, rng.uniform(.4, 1.0), 0, 6.3); c.fill()
    # the sun low on the horizon, with a glow
    sx, sy = W * .68, H * .70
    glow = cairo.RadialGradient(sx, sy, 2, sx, sy, 120)
    glow.add_color_stop_rgba(0, 1, .93, .78, .95); glow.add_color_stop_rgba(.12, 1, .82, .6, .55)
    glow.add_color_stop_rgba(1, 1, .7, .55, 0)
    c.set_source(glow); c.paint()
    # mountain layers, far (hazy violet) to near (dark)
    layers = [((.55, .40, .62), H * .62, 26, 1.1), ((.38, .27, .50), H * .74, 22, 1.3),
              ((.22, .16, .33), H * .86, 16, 1.5), ((.12, .10, .18), H * .98, 10, 1.7)]
    for i, (col, base, amp, rough) in enumerate(layers):
        ys = ridge(rng, base, amp, rough)
        c.move_to(0, H)
        for x, y in enumerate(ys):
            c.line_to(x, y)
        c.line_to(W, H); c.close_path()
        g = cairo.LinearGradient(0, base - amp, 0, H)
        g.add_color_stop_rgb(0, *col); g.add_color_stop_rgb(1, *lerp(col, (.06, .05, .09), .5))
        c.set_source(g); c.fill()
        if i == 1:  # a castle on the middle ridge
            cx = int(W * .27); top = ys[cx] - 2
            c.set_source_rgb(*lerp(col, (.15, .1, .22), .5))
            for dx, w, h in ((-14, 7, 16), (-6, 12, 22), (7, 7, 14), (14, 5, 19)):
                c.rectangle(cx + dx, top - h, w, h + 6); c.fill()
                c.move_to(cx + dx - 1, top - h); c.line_to(cx + dx + w / 2, top - h - 7); c.line_to(cx + dx + w + 1, top - h); c.fill()
            c.set_source_rgba(1, .85, .55, .9)
            for wx, wy in ((cx - 1, top - 14), (cx + 9, top - 8)):
                c.rectangle(wx, wy, 1.6, 2.4); c.fill()
        if i == 2:  # a mist band
            m = cairo.LinearGradient(0, base - 6, 0, base + 14)
            m.add_color_stop_rgba(0, 1, .85, .8, 0); m.add_color_stop_rgba(.5, 1, .85, .8, .16); m.add_color_stop_rgba(1, 1, .85, .8, 0)
            c.set_source(m); c.rectangle(0, base - 6, W, 20); c.fill()
    # pines in front
    c.set_source_rgb(.07, .06, .10)
    for _ in range(46):
        x = rng.choice([rng.uniform(0, W * .3), rng.uniform(W * .78, W)])
        h = rng.uniform(14, 40); y = H + 2; w = h * .32
        c.move_to(x, y - h)
        for k in range(4):
            t = (k + 1) / 4
            c.line_to(x + w * t, y - h + h * t * .9); c.line_to(x + w * t * .45, y - h + h * t * .9)
        for k in range(3, -1, -1):
            t = (k + 1) / 4
            c.line_to(x - w * t * .45, y - h + h * t * .9); c.line_to(x - w * t, y - h + h * t * .9)
        c.close_path(); c.fill()
    # fireflies
    for _ in range(14):
        x, y = rng.uniform(0, W), rng.uniform(H * .7, H)
        f = cairo.RadialGradient(x, y, 0, x, y, 3.5)
        f.add_color_stop_rgba(0, 1, .95, .6, .9); f.add_color_stop_rgba(1, 1, .9, .5, 0)
        c.set_source(f); c.arc(x, y, 3.5, 0, 6.3); c.fill()
    a = np.frombuffer(s.get_data(), np.uint8).reshape(H, W, 4)
    return Image.fromarray(a[:, :, [2, 1, 0]].copy(), 'RGB')


def from_picture(path, top=None):
    im = Image.open(path).convert('RGB')
    im.thumbnail((2048, 2048))  # big photos: shrink first, the banner is only 512 wide
    w, h = im.size
    ch = min(h, round(w / 3)); cw = round(ch * 3)
    x0 = (w - cw) // 2
    y0 = round((h - ch) * (top if top is not None else .5))
    return im.crop((x0, y0, x0 + cw, y0 + ch)).resize((W, H), Image.LANCZOS)


def finish(im):
    """Rounded top corners and a fade into the book's colour (alpha)."""
    rgb = np.asarray(im, np.float32)
    y = np.arange(H)[:, None] / (H - 1)
    alpha = np.clip((1 - y) / .7, 0, 1) ** 1.3 * np.ones((1, W))  # fully visible at the top, gone at the bottom
    alpha = np.minimum(alpha * 1.0, 1)
    yy, xx = np.mgrid[0:H, 0:W]
    for cx in (RADIUS - .5, W - RADIUS - .5):
        d = np.hypot(xx - cx, yy - (RADIUS - .5)) - RADIUS
        corner = (yy < RADIUS) & ((xx < RADIUS) if cx < W / 2 else (xx >= W - RADIUS))
        alpha = np.where(corner, alpha * np.clip(.5 - d, 0, 1), alpha)
    rgba = np.dstack([rgb, alpha * 255]).astype(np.uint8)
    tex = Image.new('RGBA', (W, TEX_H), (0, 0, 0, 0))
    tex.paste(Image.fromarray(rgba, 'RGBA'), (0, 0))
    return tex


def main():
    im = from_picture(sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else None) if len(sys.argv) > 1 else scene()
    out = ROOT / 'Media' / 'Hero.tga'
    finish(im).save(out, compression=None)
    print('written', out)


if __name__ == '__main__':
    main()
