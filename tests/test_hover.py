#!/usr/bin/env python3
"""Hovering words in wrapped text picks the word under the mouse, and saved words get marks.

    python3 tests/test_hover.py
A monospace font mock (7 px a character) stands in for the game's text measuring.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_lookup  # noqa: E402

FONT = r'''
local function fsMock()
  local fs = {text = ''}
  function fs:SetText(t) self.text = t or '' end
  function fs:GetText() return self.text end
  function fs:GetStringWidth() return #(self.text:gsub('[\128-\191]', '')) * 7 end
  return setmetatable(fs, {__index = function() return function() end end})
end
local ui = CreateFrame()
rawset(ui, 'CreateFontString', function() return fsMock() end)
UIParent = ui
_cursor = {0, 0}
GetCursorPosition = function() return _cursor[1], _cursor[2] end
'''

SPELL = ('Shackles the target undead enemy for up to 40 sec.  The shackled unit is unable to move, attack or cast '
         'spells.  Any damage caused will release the target.  Only one target can be shackled at a time.')
WIDTH, LINE_H, TOP = 245, 14, 500
passed = 0


def check(ok, what):
    global passed
    if not ok:
        print('FAIL', what); sys.exit(1)
    passed += 1
    print('ok  ', what)


def wrap(text):
    """The game's wrapping with the spaces kept, as the addon models it (7 px a char)."""
    lines, line = [], ''
    for space, tok in re.findall(r'( *)([^ ]+)', text):
        nxt = tok if not line else line + space + tok
        if line and len(nxt) * 7 > WIDTH + 2:
            lines.append(line); line = tok
        else:
            line = nxt
    lines.append(line)
    return lines


def main():
    orig = test_lookup.MOCK
    test_lookup.MOCK = orig + FONT
    lua, L = test_lookup.load()
    test_lookup.MOCK = orig
    lines = wrap(SPELL)
    region = lua.eval('''function(text, w, h, n)
      local r = {}
      function r:GetText() return text end
      function r:IsVisible() return true end
      function r:GetEffectiveScale() return 1 end
      function r:GetLeft() return 0 end
      function r:GetRight() return w end
      function r:GetTop() return %d end
      function r:GetBottom() return %d - h end
      function r:GetWidth() return w end
      function r:GetStringHeight() return h end
      function r:GetFont() return 'font', 12, '' end
      function r:GetJustifyH() return 'LEFT' end
      function r:GetJustifyV() return 'TOP' end
      function r:GetSpacing() return 0 end
      function r:GetNumLines() return n end
      function r:CanWordWrap() return true end
      return r end''' % (TOP, TOP))(SPELL, WIDTH, LINE_H * len(lines), len(lines))
    g = lua.globals()
    db = L.db
    db.source = 1; db.target = 2; db.word = True; db.highlight = True

    def hover(word):
        for i, line in enumerate(lines):
            m = re.search(r'\b%s\b' % word, line)
            if m:
                x = (m.start() + len(word) / 2) * 7
                y = TOP - i * LINE_H - LINE_H / 2
                g._cursor[1], g._cursor[2] = x, y
                row, lang, rect, ctx = L.under(region)
                return row, rect, m.start() * 7, (i, line)
        raise AssertionError(word)

    for word in ('caused', 'release', 'shackled', 'Only'):
        row, rect, x, where = hover(word)
        check(row is not None, f'"{word}" ({where[1]!r}): translated')
        check(abs(rect[1] - x) < 0.5, f'"{word}": the highlight starts at the word itself (x={rect[1]:.0f}, want {x})')
        en = row.split('\t')[0].lower()
        check(en[:4] in word.lower() or word.lower()[:4] in en, f'"{word}": translated as itself, not a neighbour ({row.split(chr(9))[0]!r})')

    # saved words: green marks in the text
    rowT = L.under(region) and None
    target = [r for r in [L.rows[i] for i in range(1, len(L.rows) + 1)][:0]]
    t_row, *_ = hover('target')
    L.save(lua.table(row=t_row, **{'from': 1, 'to': 2}))
    rects = L.greenRects(region, 1)
    n = len(rects) if rects else 0
    check(n == SPELL.lower().count('target'), f'saved "target": all {n} places in the text are marked green')
    # learning French on an English client: the English text still shows your saved words
    db.source = 3; db.target = 2
    rects = L.greenRects(region, 1)
    check(rects and len(rects) == SPELL.lower().count('target'), 'French learner, English text: saved words are still marked')
    row, rect, x, where = hover('caused')
    check(row is not None, 'French learner, English client: hovering English text still translates')
    db.source = 1
    print(f'{passed} hover checks passed')


if __name__ == '__main__':
    main()
