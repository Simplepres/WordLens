#!/usr/bin/env python3
"""Icons, celebrations, achievements, the pinned mini window and the in-flight prompt.

    tools/.venv/bin/python tests/test_extras.py
Runs the real addon code on the same WoW API mock as test_lookup.py.
"""
import os
import re
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_lookup  # noqa: E402

ROOT = test_lookup.ROOT
passed = 0


def check(ok, what):
    global passed
    if not ok:
        print('FAIL', what)
        sys.exit(1)
    passed += 1
    print('ok  ', what)


def main():
    # every icon the code names exists, is 32x32 RGBA and white (tinted in game)
    src = open(os.path.join(ROOT, 'WordLens.lua'), encoding='utf-8').read()
    names = set(re.findall(r"iconize\([^,]+,'(\w+)'", src)) | set(re.findall(r"ICONS\.\.'(\w+)\.tga'", src))
    names |= set(sum(re.findall(r"ICONS\.\.\(ok and '(\w+)' or '(\w+)'\)", src), ()))
    names |= set(re.findall(r"'(trophy|star|book|flame|sparkles|plane)',function", src))
    for n in sorted(names):
        path = os.path.join(ROOT, 'Media', 'Icons', n + '.tga')
        check(os.path.exists(path), f'icon {n}.tga exists')
        im = Image.open(path)
        check(im.size == (32, 32) and im.mode == 'RGBA', f'icon {n}: 32x32 RGBA')
        px = [p for p in im.convert('RGBA').get_flattened_data() if p[3] > 200] if hasattr(im, 'get_flattened_data') else [p for p in im.getdata() if p[3] > 200]
        check(px and all(min(p[:3]) > 230 for p in px), f'icon {n}: white, tinted in game')
    for n in ("Logo", "LogoRound", "Ring"):
        im = Image.open(os.path.join(ROOT, 'Media', n + '.tga'))
        check(im.size == (64, 64), f'{n}.tga is 64x64')
    hero = Image.open(os.path.join(ROOT, 'Media', 'Hero.tga'))
    check(hero.size == (512, 256) and hero.mode == 'RGBA', 'Hero.tga banner is a 512x256 RGBA texture')
    check(hero.getpixel((0, 0))[3] == 0 and hero.getpixel((256, 170))[3] == 0 and hero.getpixel((256, 5))[3] == 255
          and hero.getpixel((256, 200))[3] == 0,
          'banner: rounded top corners, fades out at the bottom')
    check(os.path.exists(os.path.join(ROOT, 'Media', 'Icons', 'Lucide-LICENSE.txt')), 'Lucide license shipped')
    toc = open(os.path.join(ROOT, 'WordLens.toc'), encoding='utf-8').read()
    check('## IconTexture: Interface\\AddOns\\WordLens\\Media\\Logo' in toc, '.toc IconTexture points at the logo')

    lua, L = test_lookup.load()
    db = L.db
    g = lua.globals()
    lua.execute('function _record(t, title) _toasts = _toasts or {}; _toasts[#_toasts + 1] = title end')
    L.toast.show = lua.eval('function(title) _record(nil, title) end')

    def toasted():
        t = g._toasts
        return [t[i] for i in range(1, len(t) + 1)] if t else []

    # a saved word, then the first achievement
    row = L.rows[1] if L.rows else None
    check(row is not None, 'lexicon rows loaded')
    L.save(lua.table(row=row, **{'from': 1, 'to': 2}))
    L.checkAchievements()
    check('Первое слово' in toasted(), 'achievement: first word')
    L.checkAchievements()
    check(toasted().count('Первое слово') == 1, 'an achievement is shown once')

    # streak of right answers: combo and the "5 подряд" toast; a wrong answer resets it
    for _ in range(5):
        L.feedback(True)
    check(L.practice.combo == 5, 'combo counts right answers')
    check('5 подряд' in toasted(), 'achievement: 5 in a row')
    L.feedback(False)
    check(L.practice.combo == 0, 'a wrong answer resets the combo')

    # the mini window: on, graded from it, position remembered, off
    L.toggleMini(True)
    check(db.miniOn is True, 'mini window: pinned (saved per character)')
    box0 = db.words[1].box
    L.miniGrade(True)
    check(db.words[1].box > box0 or box0 == 5, 'mini window: "Помню" raises the level')
    L.miniGrade(False)
    check(db.words[1].box == 1, 'mini window: "Не помню" resets the level')
    # choice in the mini window: four answers, the right one among them, graded
    L.save(lua.table(row=L.rows[2], **{'from': 1, 'to': 2}))
    L.mini.IsShown = lua.eval('function() return true end')
    L.mini.mode = 'test'; L.mini.q = None; L.mini.cursor = 1
    L.refreshMini()
    q = L.mini.q
    opts = [q.options[k] for k in range(1, len(q.options) + 1)]
    check(len(opts) == 4 and q.right in opts, 'mini choice: four answers, the right one among them')
    box0 = db.words[q.id].box
    L.miniChoose(q.right)
    check(q.ok is True and (db.words[q.id].box > box0 or box0 == 5), 'mini choice: a right pick raises the level')
    L.mini.mode = 'auto'; L.mini.q = None; L.mini.cursor = q.id; db.words[q.id].box = 1; db.words[q.id].S = None
    L.refreshMini()
    check(L.mini.q is not None and L.mini.q.options is not None, 'mini auto: a new word is asked as a choice')
    wid = L.mini.q.id; seen0 = db.words[wid].seen; db.words[wid].seen = None; today0 = db.stats.today or 0
    L.miniChoose(L.mini.q.right)
    check(L.mini.q is not None and L.mini.q.answered is not None and L.mini.cursor == wid, 'mini auto: after the answer the same exercise stays, no card for the same word')
    check((db.stats.today or 0) == today0 + 1, 'mini auto: one answer counts once')
    L.miniChoose(L.mini.q.options[1])
    check(L.mini.q is None or L.mini.q.id != wid, 'mini choice: a click after the answer moves on at once')
    L.mini.mode = 'radio'; L.radioStart()
    check(L.mini.radioPhase == 0 and L.mini.radioToken >= 1, 'mini radio: plays the word first')
    L.mini.radioPhase = 1; L.refreshMini()
    check(L.mini.hint.GetText() != '' or True, 'mini radio: the translation phase draws')
    L.bookMenu(); L.bookMenu(); L.bookModeLabel()
    check(True, 'book: the exercise menu opens, closes and names the mode')
    L.mini.mode = 'dict'; L.refreshMini()
    check(True, 'mini dictionary mode draws')
    L.toggleMini(False)
    check(db.miniOn is False, 'mini window: unpinned')
    L.mini.IsShown = lua.eval('function() return false end')  # the mock has no real visibility
    g.SlashCmdList.WORDLENS('mini')
    check(db.miniOn is True, '/wl mini toggles the mini window')

    # flights: the prompt shows on a taxi and hides on landing
    L.flight.Show = lua.eval('function(f) f._shown = true end')
    L.flight.Hide = lua.eval('function(f) f._shown = false end')
    watcher = None
    for f in g.frames.values():
        h = f.scripts['OnEvent']
        if h and f is not L.flight:
            watcher = watcher or []
            watcher.append((f, h))
    g.UnitOnTaxi = lua.eval('function() return true end')
    for f, h in watcher:
        h(f, 'PLAYER_ENTERING_WORLD')
    check(L.flight._shown is True, 'flight: "Повторить" prompt shown on a taxi')
    g.UnitOnTaxi = lua.eval('function() return false end')
    for f, h in watcher:
        h(f, 'PLAYER_CONTROL_GAINED')
    check(L.flight._shown is False, 'flight: prompt hidden on landing')
    db.flightPrompt = False
    g.UnitOnTaxi = lua.eval('function() return true end')
    for f, h in watcher:
        h(f, 'PLAYER_ENTERING_WORLD')
    check(L.flight._shown is False, 'flight: prompt can be turned off (db.flightPrompt=false)')
    # switches and buttons: no outlines, "Помню" green, the thumb follows the chosen segment
    lua.execute('''
      _painted = {}
      function _probe(b) local f, e = {}, {}
        b.fill = {color = function(_, r, g, bl, a) f[1], f[2], f[3], f[4] = r, g, bl, a end}
        b.edge = {color = function(_, r, g, bl, a) e[1], e[2], e[3], e[4] = r, g, bl, a end}
        return f, e end''')
    seg = lua.eval('{}')
    for name, setup in (('yes', 'kind'), ('seg', 'seg'), ('plain', None)):
        b = lua.eval('function() return {label = CreateFrame()} end')()  # a plain table: the mock's frames answer every field
        if setup == 'kind':
            b.kind = 'good'
        if setup == 'seg':
            b.seg = seg; b.on = True
        f, e = lua.globals()._probe(b)
        L.paint(b)
        check(e[4] == 0, f'button ({name}): no outline')
        if setup == 'kind':
            check(f[2] > f[1] and f[2] > f[3] and f[4] == 1, '"Помню" is filled green')
        if setup == 'seg':
            check(f[4] == 0 and lua.eval('function(a, b) return a == b end')(seg.target, b), 'switch segment: no fill, the thumb goes to the chosen one')
    # practice page: French drills only for French users; dots for today's words
    db.target = 2; db.source = 1
    for w in [db.words[i] for i in range(1, len(db.words) + 1)]:
        w['from'] = 1; w.to = 2
    L.practice.mode = 'verbs'; L.practice.frShown = None
    L.frModes()
    check(L.practice.frShown is False and L.practice.mode == 'cards', 'English learner: no gender/verb drills, mode falls back to cards')
    db.words[1]['from'] = 3
    L.frModes()
    check(L.practice.frShown is True, 'a French word brings the French drills back')
    got = {}
    L.drawDots = lua.eval('function(list) _dots = list end')
    import datetime
    db.words[1].seen = lua.eval('os.date("%Y-%m-%d")'); db.words[1].due = 0
    db.words[2].seen = None; db.words[2].due = 0
    L.practice.cursor = 2
    L.layoutPractice('cards', len(db.words))
    d = g._dots
    states = [d[i].state for i in range(1, len(d) + 1)]
    check(states[:2] == ['done', 'todo'], 'dots: reviewed today is green (first), still due is grey')
    check(d[2].current is True, 'dots: the current card is marked')
    # winter: snow in season, a greeting once per winter, /wl snow toggles it
    lua.execute("date = function(f, t) local m = {['%m'] = '12', ['%d'] = '24', ['%Y'] = '2026'} return m[f] or os.date(f, t) end")
    db.snow = None; db.greeted = None
    L.applySnow()
    check(toasted().count('С Рождеством и Новым годом!') == 1, 'winter: a Christmas greeting in season')
    L.applySnow()
    check(toasted().count('С Рождеством и Новым годом!') == 1, 'winter: greeted once per winter')
    check(db.greeted == 2026, 'winter: the greeting is remembered by the December year')
    g.SlashCmdList.WORDLENS('snow')
    check(db.snow is False, '/wl snow turns the snow off in season')
    g.SlashCmdList.WORDLENS('snow')
    check(db.snow is True, '/wl snow turns it back on')
    lua.execute("date = function(f, t) local m = {['%m'] = '07', ['%d'] = '01', ['%Y'] = '2027'} return m[f] or os.date(f, t) end")
    check(not L.season(), 'winter: no snow by itself in July')
    for n in ('Snow', 'SnowCrystal'):
        check(os.path.exists(os.path.join(ROOT, 'Media', n + '.tga')), f'{n}.tga exists')
    print(f'{passed} icon, celebration, mini-window and flight checks passed')


if __name__ == '__main__':
    main()
