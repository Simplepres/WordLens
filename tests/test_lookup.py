#!/usr/bin/env python3
"""Run the real WordLens.lua lookup code in Lua 5.1 (lupa) on a minimal WoW API mock.

    tools/.venv/bin/python tests/test_lookup.py
"""
import os
import sys

from lupa.lua51 import LuaRuntime

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.join(REPO, 'WordLens')  # the addon folder

MOCK = r'''
local function stub()
  local o = {scripts = {}}
  return setmetatable(o, {
    __index = function(t, k)
      if k == 'SetScript' then return function(self, n, f) self.scripts[n] = f end end
      if k == 'GetScript' then return function(self, n) return self.scripts[n] end end
      return stub()
    end,
    __call = function() return stub() end,
    __add = function() return 0 end, __sub = function() return 0 end,
    __mul = function() return 0 end, __div = function() return 0 end,
    __unm = function() return 0 end, __concat = function() return '' end,
  })
end
frames = {}
CreateFrame = function() local f = stub(); frames[#frames + 1] = f; return f end
GetLocale = function() return 'enUS' end
strsplit = function(sep, s)
  local out, pos = {}, 1
  while true do
    local a, b = s:find(sep, pos, true)
    if not a then out[#out + 1] = s:sub(pos) break end
    out[#out + 1] = s:sub(pos, a - 1); pos = b + 1
  end
  return unpack(out)
end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
GetTime = function() return 0 end
time = os.time
date = os.date
UISpecialFrames = {}
SlashCmdList = {}
setmetatable(_G, {__index = function(_, k)
  if type(k) == 'string' and k:match('^[A-Z]') and k ~= 'WordLensDB' and k ~= 'WordLensAccountDB' then local s = stub(); rawset(_G, k, s); return s end
end})
'''


def load():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(MOCK)
    L = lua.table()
    toc = open(os.path.join(ROOT, 'WordLens.toc'), encoding='utf-8').read().split('\n')
    for name in [l.strip() for l in toc if l.strip().endswith('.lua')]:
        src = open(os.path.join(ROOT, name), encoding='utf-8').read()
        chunk = lua.eval('function(src, name) local f, e = loadstring(src, name); if not f then error(e) end; return f end')(src, name)
        chunk('WordLens', L)
    # PLAYER_LOGIN: creates the saved variables (db)
    for f in lua.globals().frames.values():
        h = f.scripts['OnEvent']
        if h:
            h(f, 'PLAYER_LOGIN')
    return lua, L


def main():
    lua, L = load()
    db = L.db
    names = {1: 'EN', 2: 'RU', 3: 'FR'}

    def tr(text, src, dst):
        db.source, db.target = src, dst
        res = L.translate(text)
        row = res[0] if isinstance(res, tuple) else res
        if not row:
            return None
        return row.split('\t')

    # (text, from, to, expected substring in the translation, or None = must resolve)
    cases = [
        # French conjugated verbs that are spelled like another word in the lexicon
        ('est', 3, 2, 'быть'), ('sont', 3, 2, None), ('peut', 3, 2, 'мо'),
        ('affichent', 3, 2, None), ('maintenez', 3, 2, 'держ'), ('choisissez', 3, 2, None),
        ('réduisent', 3, 2, None), ('permettent', 3, 2, None), ('obtenez', 3, 2, None),
        ('yeux', 3, 1, None), ('Points de vie', 3, 2, 'доров'), ('Point de vie', 3, 2, None),
        ("l'épée", 3, 2, 'еч'), ('épées', 3, 2, 'еч'),
        # Russian forms a suffix stemmer gets wrong
        ('волков', 2, 1, 'wol'), ('людей', 2, 1, None), ('шла', 2, 1, None),
        ('заклинаний', 2, 1, None), ('ударов', 2, 1, None),
        # English irregulars
        ('went', 1, 2, None), ('wolves', 1, 2, 'олк'), ('used', 1, 2, None), ('using', 1, 2, None),
        ('dragging', 1, 2, None), ('options', 1, 2, None), ('enabled', 1, 2, None),
        ('Seal', 1, 2, None),
        # Fixed lexicon quirks & Wiktionary general vocabulary
        ('écran', 3, 2, 'экран'), ('réduit', 3, 2, 'уменьш'),
        ('bibliothèque', 3, 2, 'библиотек'), ('ordinateur', 3, 2, 'компьютер'),
        ('voiture', 3, 1, 'car'), ('umbrella', 1, 3, 'parapluie'),
        ('library', 1, 2, 'библиотек'), ('компьютер', 2, 3, 'ordinateur'),
    ]
    fails = 0
    for text, src, dst, want in cases:
        r = tr(text, src, dst)
        got = r and r[dst - 1]
        ok = bool(got) and (want is None or want.lower() in got.lower())
        fails += not ok
        mark = 'ok  ' if ok else 'FAIL'
        src_field = r and r[src - 1]
        tag = ' ~' if r and len(r) > 3 and r[3] == '~' else ''
        print(f'{mark} {names[src]}>{names[dst]} {text!r:18} -> {got!r} (as {src_field!r}){tag}')
    print(f'\n{len(cases) - fails}/{len(cases)} lookup passed')

    ipa_cases = [
        ("épée", 3), ("l'épée", 3), ("Points de vie", 3), ("Temps de recharge", 3),
        ("écran", 3), ("bibliothèque", 3), ("Paramètres", 3), ("Guide de l'aventurier", 3),
        ("dictionary", 1), ("Return to Game", 1), ("wolves", 1),
        ("собака", 2), ("здоровье", 2),
    ]
    ipa_fails = 0
    for text, lang in ipa_cases:
        ru = L.ipa_for(text, lang, 'ru')
        en = L.ipa_for(text, lang, 'en')
        ip = L.ipa_for(text, lang, 'ipa')
        ok = all(bool(x) and x.startswith('[') and x.endswith(']') for x in (ru, en, ip))
        ipa_fails += not ok
        print(f"{'ok  ' if ok else 'FAIL'} {names[lang]} {text!r:24} RU={ru!r:24} EN={en!r:26} IPA={ip!r}")
    assert L.ipa_for('épée', 3, 'off') is None
    print(f'{len(ipa_cases) - ipa_fails}/{len(ipa_cases)} IPA (ru/en/ipa) passed')

    # Verify French article learning helpers: (un)/(une) on l', ending rules & toggle, Род (FR) SRS
    assert '(une)' in L.withArticle('épée', 3, True), L.withArticle('épée', 3, True)
    assert '(un)' in L.withArticle('écran', 3, True), L.withArticle('écran', 3, True)
    assert '(une)' not in L.withArticle('épée', 3, False)  # plain typing mode stays clean
    db.genderHint = True
    assert 'на -ure' in L.grammar('armure', 3), L.grammar('armure', 3)
    assert 'на -ment' in L.grammar('équipement', 3), L.grammar('équipement', 3)
    assert 'исключение' in L.grammar('page', 3), L.grammar('page', 3)
    db.genderHint = False
    assert 'на -ure' not in L.grammar('armure', 3), L.grammar('armure', 3)
    db.genderHint = True
    # Род (FR) works even with 0 saved words and updates db.genderSRS
    L.practice.mode = 'gender'
    L.newQuestion()
    q = L.practice.question
    assert q and not q.empty and q.word and q.right in ('le', 'la', 'un', 'une'), q
    L.answer('wrong_answer')
    k = L.fold(q.word)
    assert db.genderSRS[k].box == 1 and db.genderSRS[k].wrong == 1
    print(f'ok   FR articles: (un)/(une), ending rules + toggle, Род (FR) on empty dict ({q.word} -> {q.right}) + SRS')

    # Verify lookup counter + optional auto-save ('off', '3', '1')
    db.source, db.target = 3, 2
    r_row = tr('affichent', 3, 2)
    assert L.lastWord == 'affichent' and r_row[2].lower() == 'afficher'
    p = lua.table(row='\t'.join(r_row), **{'from': 3, 'to': 2, 'context': 'Ils affichent les options.'})
    db.autoSave = 'off'
    L.remember(p)
    assert len(db.words) == 0 and db.seen['3:2:afficher'] == 1
    db.autoSave = '3'
    L.remember(p)
    assert len(db.words) == 0 and db.seen['3:2:afficher'] == 2
    L.remember(p)
    assert len(db.words) == 1 and db.seen['3:2:afficher'] == 3
    db.autoSave = '1'
    r2 = tr('écran', 3, 2)
    L.remember(lua.table(row='\t'.join(r2), **{'from': 3, 'to': 2}))
    assert len(db.words) == 2

    # Verify NPC dialogue log & deduplication
    L.logNpc('Thrall', 'Pour la Horde !')
    L.logNpc('Thrall', 'Pour la Horde !')  # consecutive duplicate ignored
    assert len(db.npcLog) == 1 and db.npcLog[1].speaker == 'Thrall'
    L.logNpc('Jaina', 'Les points de vie sont bas.')
    assert len(db.npcLog) == 2 and db.npcLog[1].speaker == 'Jaina'
    for tab in (1, 2, 3, 4):
        L.open(tab)
    print('ok   base-form hint, lookup counter + auto-save (off/3/1), NPC dialogue log, all 4 UI tabs')

    # Verify French & English verb conjugations, amber verb detection, and Глаголы (FR) SRS drill
    db.verbInfo = True
    assert "j'affiche" in L.grammar('affichent', 3) and 'vous affichez' in L.grammar('affichent', 3), L.grammar('affichent', 3)
    assert 'je peux' in L.grammar('peut', 3) and 'ils peuvent' in L.grammar('peut', 3), L.grammar('peut', 3)
    assert 'je choisis' in L.grammar('choisissez', 3), L.grammar('choisissez', 3)
    assert 'went' in L.grammar('go', 1) and 'gone' in L.grammar('go', 1), L.grammar('go', 1)
    assert L.isVerb('maintenez', 3) and L.isVerb('afficher', 3) and not L.isVerb('clavier', 3)
    db.verbInfo = False
    assert L.grammar('afficher', 3) is None
    db.verbInfo = True
    L.practice.mode = 'verbs'
    L.newQuestion()
    vq = L.practice.question
    assert vq and not vq.empty and vq.inf and vq.right and len(vq.options) == 4
    L.answer('wrong_verb')
    assert db.verbSRS[vq.inf].box == 1 and db.verbSRS[vq.inf].wrong == 1
    L.open(2)
    print(f'ok   verbs: FR (-er/-ir/irreg) + EN irreg + isVerb + Глаголы SRS ({vq.pron}{vq.right} <- {vq.inf})')
    return fails + ipa_fails


if __name__ == '__main__':
    sys.exit(1 if main() else 0)
