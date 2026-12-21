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
    check(hero.size == (512, 128) and hero.mode == 'RGBA', 'Hero.tga banner is 512x128 RGBA')
    check(hero.getpixel((0, 0))[3] == 0 and hero.getpixel((256, 127))[3] == 0 and hero.getpixel((256, 5))[3] == 255,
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
    check(db.words[1].box == min(5, box0 + 1), 'mini window: "Помню" raises the level')
    L.miniGrade(False)
    check(db.words[1].box == 1, 'mini window: "Не помню" resets the level')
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
