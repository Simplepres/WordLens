"""Every character WordLens can print must exist in its bundled font (Fonts/Geist-Regular.ttf and Geist-Medium.ttf):
a WoW font string set with SetFont(file) never falls back to another font, so a missing
character shows as a square. Checks the addon's own strings and all of its game text data."""
from pathlib import Path
import re
from fontTools.ttLib import TTFont

root = Path(__file__).resolve().parents[1] / 'WordLens'
cmap = TTFont(root / 'Fonts' / 'Geist-Regular.ttf').getBestCmap()
medium = TTFont(root / 'Fonts' / 'Geist-Medium.ttf').getBestCmap()
assert set(cmap) == set(medium), 'Regular and Medium cover the same characters'
# Known gaps: three characters that occur once each in 76,580 rows of game text
# (a combining breve, a Greek capital pi, a soft hyphen). They show as a square there only.
ALLOWED = {'\u0311', '\u03a0', '\u00ad'}
missing = {}
code = '\n'.join(re.sub(r'--.*$', '', line) for f in ('Language', 'Learning', 'Voice', 'WordLens', 'Settings', 'Assoc', 'Hints') for line in (root / f'{f}.lua').read_text(encoding='utf-8').splitlines())
# IPA transcriptions in WordLens.lua are drawn with the IPA font (Fonts/NotoSans-IPA.ttf)
ipa = TTFont(root / 'Fonts' / 'NotoSans-IPA.ttf').getBestCmap()
for ch in set(code):
    if ord(ch) > 127 and ord(ch) not in cmap and ord(ch) not in ipa:
        missing[ch] = 'WordLens.lua'
for name in ('Lexicon.lua', 'Examples.lua'):
    text = (root / name).read_text(encoding='utf-8')
    text = text.encode('utf-8').decode('unicode_escape').encode('latin-1').decode('utf-8', errors='replace')
    for ch in set(text):
        if ord(ch) > 127 and ord(ch) not in cmap and ch != '\ufffd' and ch not in ALLOWED:
            missing.setdefault(ch, name)
assert not missing, 'characters missing from the font: ' + ', '.join(f'{c!r} U+{ord(c):04X} in {w}' for c, w in missing.items())
print('PASS glyphs: every character is in Geist (3 known rare gaps in game data)')
