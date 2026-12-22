#!/usr/bin/env python3
"""The CurseForge avatar (docs/avatar.png): a hovered word and its card, as in the addon."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

R = Path(__file__).resolve().parent.parent
S = 1600
F = lambda n, s: ImageFont.truetype(str(R / f'WordLens/Fonts/Geist-{n}.ttf'), s)
im = Image.new('RGB', (S, S), (10, 14, 34))
# deep blue night with a light behind the word
for (x, y, r, c) in ((500, 380, 900, (38, 92, 255)), (1350, 1500, 800, (62, 40, 190))):
    glow = Image.new('L', (S, S), 0)
    ImageDraw.Draw(glow).ellipse([x - r, y - r, x + r, y + r], fill=190)
    im.paste(Image.new('RGB', (S, S), c), (0, 0), glow.filter(ImageFilter.GaussianBlur(260)))


def box(xy, rad, fill, shadow=0):
    global im
    if shadow:
        sh = Image.new('L', (S, S), 0)
        ImageDraw.Draw(sh).rounded_rectangle([xy[0], xy[1] + 40, xy[2], xy[3] + 40], rad, fill=shadow)
        im.paste(Image.new('RGB', (S, S), (4, 6, 18)), (0, 0), sh.filter(ImageFilter.GaussianBlur(50)))
    m = Image.new('L', (S, S), 0)
    ImageDraw.Draw(m).rounded_rectangle(xy, rad, fill=fill[3] if len(fill) > 3 else 255)
    im.paste(Image.new('RGB', (S, S), fill[:3]), (0, 0), m)


# the hovered word under the lens, its card below with a tail
box((190, 250, 1130, 690), 120, (255, 255, 255))
d = ImageDraw.Draw(im)
d.text((660, 462), 'word', font=F('Medium', 360), fill=(28, 62, 214), anchor='mm')
box((330, 800, 1450, 1330), 130, (18, 21, 32), 210)
d = ImageDraw.Draw(im)
d.polygon([(560, 810), (660, 700), (760, 810)], fill=(18, 21, 32))
d.text((890, 1055), 'слово', font=F('Medium', 330), fill=(148, 188, 255), anchor='mm')
im.resize((400, 400), Image.LANCZOS).save(R / 'docs/avatar.png')
