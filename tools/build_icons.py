#!/usr/bin/env python3
"""WordLens icons: line icons from Lucide (ISC license) and the addon's own logo.

    python3 tools/build_icons.py [path/to/lucide-static/icons]

Media/Icons/<name>.tga  32x32 white line icons (tinted in game), Lucide, 2 px stroke
Media/Logo.tga          64x64 addon logo: a lens over the letters A and Я, violet
Media/LogoRound.tga     64x64 round minimap button with its own dark rim
Media/Ring.tga          64x64 soft ring (answer burst, minimap hover)
Media/Snow.tga, SnowCrystal.tga  snowflakes for the winter season
The lucide-static icons come from npm (npm pack lucide-static).
"""
from pathlib import Path
import io
import math
import sys

import cairocffi as cairo
import cairosvg
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent / 'WordLens'  # the addon folder
MEDIA = ROOT / 'Media'
ICONS = {  # file name in the addon : Lucide icon
    'book': 'book-open', 'practice': 'graduation-cap', 'dialogs': 'messages-square',
    'settings': 'settings', 'cards': 'layers', 'choice': 'list-checks', 'type': 'keyboard',
    'gender': 'venus-and-mars', 'prev': 'chevron-left', 'next': 'chevron-right', 'show': 'eye',
    'hide': 'eye-off', 'yes': 'check', 'no': 'x', 'close': 'x', 'pin': 'pin', 'unpin': 'pin-off',
    'plane': 'plane', 'trophy': 'trophy', 'sparkles': 'sparkles', 'flame': 'flame',
    'repeat': 'rotate-ccw', 'plus': 'plus', 'swap': 'arrow-left-right', 'lang': 'languages',
    'star': 'star', 'search': 'search', 'expand': 'maximize-2', 'cloze': 'text-cursor-input', 'speak': 'volume-2', 'goal': 'target', 'quest': 'scroll-text', 'down': 'chevron-down',
    'pause': 'pause', 'play': 'play', 'radio': 'radio', 'auto': 'wand-sparkles', 'bulb': 'lightbulb',
}
VIOLET = (0.30, 0.55, 1.0)   # top-left of the logo: bright blue
INDIGO = (0.08, 0.22, 0.80)  # bottom-right: deep blue, like the banner sky


def save_tga(img, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, compression=None)


def icon(svg_path, size=32):
    svg = svg_path.read_text().replace('currentColor', '#ffffff')
    png = cairosvg.svg2png(bytestring=svg.encode(), output_width=size, output_height=size)
    return Image.open(io.BytesIO(png)).convert('RGBA')


def surface_to_image(surface, size):
    a = np.frombuffer(surface.get_data(), np.uint8).reshape(size, size, 4).astype(np.float32)
    alpha = a[:, :, 3:4]
    rgb = np.where(alpha > 0, a[:, :, :3] * 255.0 / np.maximum(alpha, 1), 0)  # un-premultiply
    bgr = rgb[:, :, ::-1]
    return Image.fromarray(np.concatenate([bgr, alpha], axis=2).astype(np.uint8), 'RGBA')


def logo(size=64, rim=False):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    c = cairo.Context(s)
    k = size / 64
    if rim:  # round button with a dark rim (the minimap draws no frame of its own here)
        c.arc(32 * k, 32 * k, 31 * k, 0, 2 * math.pi)
        c.set_source_rgba(0.08, 0.075, 0.07, 1); c.fill()
        r = 27.5
    else:
        r = 30
    g = cairo.LinearGradient(0, 0, size, size)
    g.add_color_stop_rgb(0, *VIOLET); g.add_color_stop_rgb(1, *INDIGO)
    c.arc(32 * k, 32 * k, r * k, 0, 2 * math.pi); c.set_source(g); c.fill()
    # soft light from the top
    hl = cairo.LinearGradient(0, 4 * k, 0, 34 * k)
    hl.add_color_stop_rgba(0, 1, 1, 1, .22); hl.add_color_stop_rgba(1, 1, 1, 1, 0)
    c.arc(32 * k, 32 * k, r * k, 0, 2 * math.pi); c.set_source(hl); c.fill()
    # the lens: a ring with a handle
    c.set_source_rgba(1, 1, 1, 1); c.set_line_width(4.2 * k); c.set_line_cap(cairo.LINE_CAP_ROUND)
    cx, cy, lr = 28.5 * k, 28 * k, 14.5 * k
    c.arc(cx, cy, lr, 0, 2 * math.pi); c.stroke()
    c.move_to(cx + lr * .72, cy + lr * .72); c.line_to(46 * k, 46 * k); c.set_line_width(5.2 * k); c.stroke()
    # A and Я inside the lens
    face = str(ROOT / 'Fonts' / 'Geist-Medium.ttf')
    try:
        from PIL import ImageFont, ImageDraw
        img = surface_to_image(s, size)
        d = ImageDraw.Draw(img)
        f = ImageFont.truetype(face, int(13 * k))
        d.text((cx - 8.8 * k, cy - 8.2 * k), 'A', font=f, fill=(255, 255, 255, 255))
        d.text((cx + 0.6 * k, cy - 8.2 * k), 'Я', font=f, fill=(215, 230, 255, 255))
        return img
    except OSError:
        return surface_to_image(s, size)


def ring(size=64):
    # a soft white ring: the burst on a right answer and the minimap hover
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    c = cairo.Context(s)
    for w, a in ((9, .18), (6, .35), (3.2, 1)):
        c.set_line_width(w); c.set_source_rgba(1, 1, 1, a)
        c.arc(size / 2, size / 2, size / 2 - 6, 0, 2 * math.pi); c.stroke()
    return surface_to_image(s, size)


def snow():
    # a soft round flake and a six-armed crystal, white (tinted and faded in game)
    out = []
    size = 16
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size); c = cairo.Context(s)
    g = cairo.RadialGradient(8, 8, 0, 8, 8, 7.5)
    g.add_color_stop_rgba(0, 1, 1, 1, 1); g.add_color_stop_rgba(.45, 1, 1, 1, .8); g.add_color_stop_rgba(1, 1, 1, 1, 0)
    c.set_source(g); c.paint(); out.append(surface_to_image(s, size))
    size = 32
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size); c = cairo.Context(s)
    c.translate(16, 16); c.set_source_rgba(1, 1, 1, 1); c.set_line_cap(cairo.LINE_CAP_ROUND); c.set_line_width(1.8)
    for k in range(6):
        c.save(); c.rotate(k * math.pi / 3)
        c.move_to(0, 0); c.line_to(0, -13)
        for y, l in ((-6, 4), (-10, 3)):
            c.move_to(0, y); c.line_to(-l, y - l); c.move_to(0, y); c.line_to(l, y - l)
        c.stroke(); c.restore()
    out.append(surface_to_image(s, size))
    return out


def dot(size=16):
    # a solid round dot for the progress row (tinted in game)
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size); c = cairo.Context(s)
    c.arc(size / 2, size / 2, size / 2 - 1, 0, 2 * math.pi); c.set_source_rgba(1, 1, 1, 1); c.fill()
    return surface_to_image(s, size)


def goal_ring():
    # 16 frames (4x4, 64 px each) of a ring filling clockwise from the top: the daily goal
    # around the minimap button. Track faint, progress solid; tinted in game.
    sheet = Image.new('RGBA', (256, 256), (0, 0, 0, 0))
    for k in range(16):
        s = cairo.ImageSurface(cairo.FORMAT_ARGB32, 64, 64); c = cairo.Context(s)
        c.set_line_width(4.5); c.set_line_cap(cairo.LINE_CAP_ROUND)
        c.set_source_rgba(1, 1, 1, .22); c.arc(32, 32, 28.5, 0, 2 * math.pi); c.stroke()
        frac = k / 15
        if frac > 0:
            c.set_source_rgba(1, 1, 1, 1)
            c.arc(32, 32, 28.5, -math.pi / 2, -math.pi / 2 + 2 * math.pi * frac); c.stroke()
        sheet.alpha_composite(surface_to_image(s, 64), ((k % 4) * 64, (k // 4) * 64))
    return sheet


def grip(size=16):
    # the resize corner: three short diagonal strokes, white (tinted in game)
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size); c = cairo.Context(s)
    c.set_source_rgba(1, 1, 1, 1); c.set_line_width(1.4); c.set_line_cap(cairo.LINE_CAP_ROUND)
    for k in (4, 8, 12):
        c.move_to(size - 2, size - 2 - k); c.line_to(size - 2 - k, size - 2); c.stroke()
    return surface_to_image(s, size)


def fade(h=64):
    # a vertical white gradient, clear at the top: tinted with the panel colour, it melts a picture into the window
    a = np.linspace(0, 255, h).astype(np.uint8)[:, None].repeat(8, 1)
    return Image.fromarray(np.dstack([np.full((h, 8, 3), 255, np.uint8), a]), 'RGBA')


def main():
    src = Path(sys.argv[1]) if len(sys.argv) > 1 else Path('/tmp/fonts/lucide/package/icons')
    for name, lucide in ICONS.items():
        path = src / f'{lucide}.svg'
        if not path.exists():
            path = src / 'languages.svg'
        save_tga(icon(path), MEDIA / 'Icons' / f'{name}.tga')
    save_tga(logo(64), MEDIA / 'Logo.tga')
    save_tga(logo(64, rim=True), MEDIA / 'LogoRound.tga')
    save_tga(ring(), MEDIA / 'Ring.tga')
    save_tga(fade(), MEDIA / 'Fade.tga')
    save_tga(dot(), MEDIA / 'Dot.tga')
    save_tga(grip(), MEDIA / 'Grip.tga')
    save_tga(goal_ring(), MEDIA / 'GoalRing.tga')
    flake, crystal = snow()
    save_tga(flake, MEDIA / 'Snow.tga'); save_tga(crystal, MEDIA / 'SnowCrystal.tga')
    print('icons written:', len(ICONS) + 3)


if __name__ == '__main__':
    main()
