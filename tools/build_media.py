#!/usr/bin/env python3
"""WordLens media: rounded shapes for nine-slice panels, a soft shadow, and the Geist font.

    python3 tools/build_media.py

Media/Fill.tga, Line.tga        64x64, radius 12: panel background and 1 px outline
Media/FillSmall.tga, LineSmall  32x32, radius 7: buttons, inputs, the highlight
Media/Shadow.tga                64x64: a soft shadow around a radius-12 rectangle
All white (tinted in game with SetVertexColor), drawn anti-aliased with cairo.
"""
from pathlib import Path
import shutil

import cairocffi as cairo
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent / 'WordLens'
MEDIA = ROOT / 'Media'


def rounded(ctx, x, y, w, h, r):
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -1.5708, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, 1.5708)
    ctx.arc(x + r, y + h - r, r, 1.5708, 3.1416)
    ctx.arc(x + r, y + r, r, 3.1416, 4.7124)
    ctx.close_path()


def shape(size, radius, line=False):
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    ctx = cairo.Context(surface)
    ctx.set_source_rgba(1, 1, 1, 1)
    if line:
        rounded(ctx, .5, .5, size - 1, size - 1, radius - .5)
        ctx.set_line_width(1)
        ctx.stroke()
    else:
        rounded(ctx, 0, 0, size, size, radius)
        ctx.fill()
    return to_image(surface, size)


def to_image(surface, size):
    a = np.frombuffer(surface.get_data(), np.uint8).reshape(size, size, 4)  # premultiplied BGRA
    alpha = a[:, :, 3]
    rgba = np.dstack([np.full_like(alpha, 255)] * 3 + [alpha])
    return Image.fromarray(rgba, 'RGBA')


def shadow(size=64, inset=16, radius=12, blur=7):
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    ctx = cairo.Context(surface)
    ctx.set_source_rgba(1, 1, 1, 1)
    rounded(ctx, inset, inset + 2, size - 2 * inset, size - 2 * inset, radius)  # a little lower: light from above
    ctx.fill()
    mask = to_image(surface, size).getchannel('A').filter(ImageFilter.GaussianBlur(blur))
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    img.putalpha(mask)
    return img


def main():
    MEDIA.mkdir(parents=True, exist_ok=True)
    shape(64, 12).save(MEDIA / 'Fill.tga', compression=None)
    shape(64, 12, line=True).save(MEDIA / 'Line.tga', compression=None)
    shape(32, 7).save(MEDIA / 'FillSmall.tga', compression=None)
    shape(32, 7, line=True).save(MEDIA / 'LineSmall.tga', compression=None)
    shadow().save(MEDIA / 'Shadow.tga', compression=None)
    fonts = Path('/tmp/fonts/package/dist/fonts/geist-sans')
    if fonts.exists():
        (ROOT / 'Fonts').mkdir(exist_ok=True)
        for name in ('Geist-Regular.ttf', 'Geist-Medium.ttf'):
            shutil.copy(fonts / name, ROOT / 'Fonts' / name)
        shutil.copy(fonts.parent.parent.parent / 'LICENSE.txt', ROOT / 'Fonts' / 'Geist-OFL.txt')
    print('media written to', MEDIA)


if __name__ == '__main__':
    main()
