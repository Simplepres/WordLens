#!/usr/bin/env python3
"""Draw every WordLens window to PNG with the simulator, to look at the design.

    python3 tests/shots.py /tmp/shots [name ...]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowsim import Sim

WORDS = [('Prowler', 2), ('Decrease', 2), ('Judgement', 2), ('seal', 5), ('Increase', 3), ('Report', 1), ('Reduce', 2),
         ('Receive', 1), ('crate', 3), ('Lake', 2), ('candle', 4), ('Shield', 1)]
CONTEXT = {'Receive': "You have a 5% chance to receive 100% increased Merchant's Favor when you turn in a crate.",
           'Lake': 'I have heard rumors that the local bandits have been practicing spells near Stone Cairn Lake.',
           'candle': 'Kobold Miner: You no take candle!'}
LOG = [('Good Steel', "Oh, very nice. Do you see that shine? Truly, they don't make them like they used to."), ('Good Steel', 'Have you been to the mine yet?'),
       ('Red Linen Goods', 'Ah, these are nice bandanas, if a little rough... Here you are!'), ('Red Linen Goods', "I'm running low on linen, Kurapika. Do you have any for me?"),
       ('Stolen Enchanting Supplies', "Oh, that's a relief! It looks like it's all here. Thank you!"), ('Stolen Enchanting Supplies', 'Did you find the supplies?'),
       ('Marshal Dughan', "You have done well. The bandits near the lake will think twice before they come back, but I fear this is only the beginning of our troubles in Elwynn Forest. Take this and rest.")] * 3


def make(onboarded=True, words=True):
    s = Sim()
    lua = s.lua
    acc = lua.eval("{source=0,target=2,key=1,words={},onboarded=%s,miniOn=false,goal=20,xp=224,snow=true}" % ('true' if onboarded else 'nil'))
    s.login(acc)
    L, db = s.L, s.L.db
    if words:
        for w, box in WORDS:
            r = L.translate(w)
            r = r[0] if isinstance(r, tuple) else r
            if not r:
                print('no word', w); continue
            L.save(lua.table_from({'row': r, 'from': 1, 'to': 2, 'context': CONTEXT.get(w)}))
        for i, w in enumerate(db.words.values()):
            w.box = 1 + (i * 2) % 5
        for i, (a, b) in enumerate(LOG):
            db.npcLog[i + 1] = lua.table_from({'speaker': a, 'text': b})
        db.stats.today = 7; db.stats.streak = 2; db.stats.day = lua.eval("date('%Y-%m-%d')")
    return s


def idx(L, word):
    for i, w in L.db.words.items():
        if w.row.split('\t')[0].lower() == word.lower():
            return i


def book(s, page, mode=None, word=None, after=None, auto=False):
    L = s.L
    L.open(page)
    if mode:
        L.practice.auto = auto; L.practice.mode = mode; L.practice.question = None
        i = idx(L, word) if word else None
        if i:
            L.practice.cursor = i; L.practice.forceId = i
        L.refresh()
    s.run(1)
    if after:
        after(L); s.run(.3)
    return [L.book]


def mini(s, mode, word='Receive', after=None):
    L = s.L
    L.toggleMini(True)
    L.mini.mode = mode; L.mini.q = None; L.mini.tq = None; L.mini.shown = False; L.mini.cursor = idx(L, word)
    L.refreshMini(); s.run(1)
    if after:
        after(L); s.run(.2)
    return [L.mini]


def hover(s, text, word):
    """A window with a line of text, Alt held, the mouse over one word."""
    lua = s.lua
    f = lua.eval('''function(t) local f=CreateFrame('Frame',nil,UIParent); f:SetSize(420,60); f:SetPoint('CENTER',0,120)
      local b=f:CreateTexture(nil,'BACKGROUND'); b:SetAllPoints(f); b:SetColorTexture(.1,.09,.07,.9)
      local x=f:CreateFontString(nil,'OVERLAY'); x:SetFont('',14,''); x:SetPoint('LEFT',12,0); x:SetText(t); f.x=x
      GetMouseFoci=function() return {f} end; return f end''')(text)
    x = f['x']; l, b, w, h = s.sim.rect(x)
    at = l + w * (text.index(word) + len(word) / 2) / len(text)
    s.sim.mouse[1] = at; s.sim.mouse[2] = b + h / 2; s.sim.alt = True
    s.run(1)
    return [f, s.L.card]


def lamp(s, frames, b, edit=False):
    if edit:
        b.Click(b)
        s.L.assoc  # the card stays open with its field
    else:
        s.sim.fire(b, 'OnEnter')
    s.run(.1)
    return frames + [s.L.assoc]


def toast(s):
    t = s.L.toast
    t['show']('Заморозка сохранила серию', 'Вчера без повторений, но серия идёт: 12 дн. Осталось заморозок: 1', 'flame')
    t.SetAlpha(t, 1)
    return [t]


def french(s, mode, answer=None):
    s.L.db.source = 3; s.L.practice.auto = False
    r = book(s, 2, mode)
    if answer:
        s.L.answer(s.L.practice.question.right); s.run(.2)
    return r


SHOTS = {
    'hover': lambda s: hover(s, 'Bring the treasure to the lake before nightfall.', 'treasure'),
    'dict': lambda s: book(s, 1),
    'cards': lambda s: book(s, 2, 'cards', 'Receive'),
    'choice': lambda s: book(s, 2, 'test', 'Lake', auto=True),
    'choice-wrong': lambda s: book(s, 2, 'test', 'Lake', after=lambda L: L.answer('нет')),
    'type': lambda s: book(s, 2, 'type', 'Receive'),
    'type-done': lambda s: book(s, 2, 'type', 'Receive', after=lambda L: L.answer('получать')),
    'cloze': lambda s: book(s, 2, 'cloze', 'Lake'),
    'menu': lambda s: book(s, 2, 'test', 'Lake', auto=True, after=lambda L: L.bookMenu()),
    'dialogs': lambda s: book(s, 3),
    'settings': lambda s: book(s, 4),
    'settings2': lambda s: (s.L.settingsTab(2), book(s, 4))[1],
    'settings3': lambda s: (s.L.settingsTab(3), book(s, 4))[1],
    'cards-open': lambda s: book(s, 2, 'cards', 'Receive', after=lambda L: (setattr(L.practice, 'shown', True), L.refresh())),
    'onboarding': lambda s: (s.L.onboarding(), s.run(.3), [s.L.onbPanel])[2],
    'flight': lambda s: (setattr(s.sim, 'taxi', True), s.event('PLAYER_CONTROL_LOST'), s.run(2), [s.L.flight])[3],
    'quest': lambda s: (s.L.showQuestWords('Collect the kelp fronds and bring them to the alchemist. Beware the murlocs near the shore, they guard their treasure.'), [s.L.questPanel])[1],
    **{f'onboarding{i}': (lambda i: lambda s: (s.L.onboarding(), setattr(s.L.onbPanel, 'i', i), s.L.onbDraw(), s.run(.3), [s.L.onbPanel])[4])(i) for i in (2, 3, 4, 5)},
    'assoc': lambda s: lamp(s, book(s, 2, 'cards', 'crate', after=lambda L: (setattr(L.practice, 'shown', True), L.refresh())), s.L.practice.lamp),
    'assoc-clue': lambda s: lamp(s, book(s, 2, 'cards', 'Reduce', after=lambda L: (setattr(L.practice, 'shown', False), L.refresh())), s.L.practice.lamp),
    'assoc-edit': lambda s: lamp(s, book(s, 2, 'cards', 'Reduce', after=lambda L: (setattr(L.practice, 'shown', True), L.refresh())), s.L.practice.lamp, True),
    'assoc-mini': lambda s: lamp(s, mini(s, 'dict', 'candle'), s.L.mini.lamp),
    'toast': toast,
    'mini-menu': lambda s: mini(s, 'auto', 'Lake', after=lambda L: L.miniMenu()) ,
    'mini-wrong': lambda s: mini(s, 'test', 'Lake', after=lambda L: L.miniChoose('нет')),
    'mini-open': lambda s: mini(s, 'cards', 'Lake', after=lambda L: (setattr(L.mini, 'shown', True), L.refreshMini())),
    'mini-typed': lambda s: mini(s, 'type', 'Lake', after=lambda L: L.miniType('река')),
    'mini-cards': lambda s: mini(s, 'cards'),
    'mini-choice': lambda s: mini(s, 'test', 'Lake'),
    'mini-type': lambda s: mini(s, 'type'),
    'mini-radio': lambda s: mini(s, 'radio', after=lambda L: L.radioStart()),
    'mini-dict': lambda s: mini(s, 'dict'),
}

SHOTS.update({
    'choice-ok': lambda s: book(s, 2, 'test', 'Lake', after=lambda L: L.answer(L.practice.question.right)),
    'cloze-done': lambda s: book(s, 2, 'cloze', 'Lake', after=lambda L: L.answer(L.practice.question.right)),
    'card-graded': lambda s: book(s, 2, 'cards', 'Lake', after=lambda L: L.cardGrade(True)),
    'mini-ok': lambda s: mini(s, 'test', 'Lake', after=lambda L: L.miniChoose(L.mini.q.right)),
    'mini-graded': lambda s: mini(s, 'cards', 'Receive', after=lambda L: L.miniGrade(True)),
})
SHOTS['fr-gender'] = lambda s: french(s, 'gender', True)
SHOTS['fr-verbs'] = lambda s: french(s, 'verbs')

if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else '/tmp/shots'
    os.makedirs(out, exist_ok=True)
    s = make()
    for name in sys.argv[2:] or SHOTS:
        frames = SHOTS[name](s)
        s.shot(f'{out}/{name}.png', *frames)
        s.L.book.Hide(s.L.book); s.L.mini.Hide(s.L.mini)
        print('drawn', name)
    print('unknown methods', dict(s.sim.unknown) if s.sim.unknown else None)
