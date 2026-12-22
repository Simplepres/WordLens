#!/usr/bin/env python3
"""The windows in the simulator (wowsim.py): real sizes, a clock, the voice.

    python3 tests/test_windows.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import shots

passed = failed = 0


def check(ok, what):
    global passed, failed
    if ok:
        passed += 1
    else:
        failed += 1; print('FAIL', what)


def main():
    # every window draws, no button label is cut, the simulator knows every method used
    s = shots.make()
    cut = s.lua.eval('''function(f) local out={}
      local function walk(o) if not o._shown then return end
        if o.label and o._kind=='Button' and o.label._text~='' and o.label._shown and o.label:IsTruncated() then out[#out+1]=o.label._text end
        for _,k in ipairs(o._kids) do walk(k) end end walk(f) return table.concat(out,' | ') end''')
    for name, draw in shots.SHOTS.items():
        for f in draw(s):
            c = cut(f)
            check(c == '', f'{name}: cut label {c!r}')
        s.L.book.Hide(s.L.book); s.L.mini.Hide(s.L.mini)
    check(not dict(s.sim.unknown), f'methods the simulator does not know: {dict(s.sim.unknown)}')
    check(len(s.sim.errors) == 0, f'errors caught by the addon: {list(s.sim.errors.values())[:3]}')

    # choosing keys ------------------------------------------------------------------------
    s = shots.make(); L, sim, K = s.L, s.sim, s.L['keys']
    down = lambda: bool(s.lua.eval('function(L) return L.lang.keys[L.db.key]() end')(L))
    check(K.text('hover') == 'Alt' and K.text('save') == 'S' and K.text('book') == 'не назначена', 'keys: Alt and S to begin with')
    K.choose('hover'); check(K.text('hover') == 'нажми клавишу…', 'keys: the row asks for a key')
    K.take('F'); check(L.db.key == 'F' and K.text('hover') == 'F' and K.waiting is None, 'keys: any key can translate')
    check(not down(), 'keys: F is up'); sim.key = 'F'; check(down(), 'keys: F is down')
    sim.focus = s.lua.table(); check(not down(), 'keys: a letter typed in the chat box does not translate'); sim.focus = None; sim.key = None
    K.choose('hover'); K.take('BUTTON4'); sim.down = 'Button4'
    check(down() and K.text('hover') == 'кнопка мыши 4', 'keys: an extra mouse button'); sim.down = None
    K.choose('hover'); K.take('S'); check(L.db.key == 'BUTTON4' and K.waiting == 'hover', 'keys: the save key is refused'); K.take('RCTRL')
    check(L.db.key == 2 and K.text('hover') == 'Ctrl', 'keys: either Ctrl')
    K.choose('hover'); K.take('ESCAPE'); check(L.db.key == 2 and K.waiting is None, 'keys: Esc changes nothing')
    K.choose('save'); K.take('LALT'); check(K.waiting == 'save', 'keys: Alt cannot save'); K.take('G')
    check(L.db.saveKey == 'G' and K.saveName() == 'G', 'keys: another save key')
    s.lua.execute("SIM.bind.B='OPENALLBAGS'")
    K.choose('book'); K.take('B'); check(K.waiting == 'book' and sim.bind['B'] == 'OPENALLBAGS', 'keys: a key of the game is not taken away')
    K.take('LCTRL'); sim.ctrl = True; K.take('L'); sim.ctrl = False
    check(sim.bind['CTRL-L'] == 'WORDLENS_BOOK' and K.text('book') == 'Ctrl+L' and sim.saved, 'keys: Ctrl+L opens the book')
    K.choose('book'); K.take('DELETE'); check(sim.bind['CTRL-L'] is None and K.text('book') == 'не назначена', 'keys: Delete clears it')
    sim.combat = True; K.choose('save'); check(K.waiting is None, 'keys: not in combat'); sim.combat = False
    check(len(sim.errors) == 0, f'keys: no errors {list(sim.errors.values())[:2]}')

    # the quest log on the map: the mouse is over the scroll frame, the text lies in a child of its child
    s = shots.make(); L, sim = s.L, s.sim
    L.db.everywhere = False  # an old setting that used to hide such texts
    s.lua.execute("""local sf=CreateFrame('ScrollFrame','QuestScroll',UIParent); sf:SetSize(300,200); sf:SetPoint('CENTER')
      local c=CreateFrame('Frame',nil,sf); c:SetSize(300,200); c:SetPoint('TOPLEFT')
      local d=CreateFrame('Frame',nil,c); d:SetSize(300,200); d:SetPoint('TOPLEFT')
      local t=d:CreateFontString(nil,'ARTWORK'); t:SetFont('Interface\\\\AddOns\\\\WordLens\\\\Fonts\\\\Geist-Regular.ttf',14,''); t:SetWidth(280); t:SetPoint('TOPLEFT',10,-10); t:SetJustifyH('LEFT')
      t:SetText('You have uncovered some sort of strange, egg-shaped device made from metal.')
      GetMouseFoci=function() return {sf} end; QT=t""")
    q = s.lua.globals().QT; sc = q.GetEffectiveScale(q)
    sim.mouse[1], sim.mouse[2] = (q.GetLeft(q) + 45) * sc, (q.GetTop(q) - 7) * sc
    r = L.scan(); check(bool(r) and 'have' in str(r[0] if isinstance(r, tuple) else r).lower(), f'quest log: a word in a scroll child is found ({r})')

    # the voice ---------------------------------------------------------------------------
    s = shots.make(); L, sim, V = s.L, s.sim, s.L.voice
    said = lambda: list(sim.spoken.values())
    L.speak('Lake', 1)
    check(said()[-1].text == 'Lake' and said()[-1].volume == 100 and said()[-1].id == 0, 'voice: English text with an English voice, full volume')
    s.run(.3); check(V.status == 'playing', 'voice: playing once the game says so')
    s.run(1); check(V.status == 'done', 'voice: done')
    L.speak('озеро', 2); check(said()[-1].id == 1, 'voice: Russian text with a Russian voice'); s.run(1.2)
    L.speak('Уменьшить / снизить', 2); check(said()[-1].text == 'Уменьшить, снизить', 'voice: a slash is a pause'); s.run(1.2)
    # the game's helper with its stuck queue is never used
    s.lua.execute("TextToSpeech_Speak = function() error('the helper must not be used') end")
    n = len(said()); L.speak('Lake', 1); check(len(said()) == n + 1, 'voice: the game helper is not used'); s.run(.3)
    n = len(said()); L.speak('candle', 1); s.run(.2)
    check(len(said()) == n + 1 and said()[-1].text == 'candle' and sim.stopped == 1, 'voice: a new word cuts the previous one'); s.run(1.2)
    # a voice that fails: the next one for the language
    sim.voices = s.lua.eval("{{voiceID=7,name='Ava (Premium)'},{voiceID=0,name='Samantha'},{voiceID=9,name='Daniel (French)'}}")
    sim.ttsMode = s.lua.eval("function(id) return id==7 and 13 or 'ok' end")
    n = len(said()); L.speak('Lake', 1); s.run(.6)
    check([x.id for x in said()[n:]] == [7, 0] and V.status == 'playing', 'voice: a broken voice is replaced by the next'); s.run(1)
    check(V.forLanguage(3)[1].name == 'Daniel (French)' and len(V.forLanguage(1)) == 2, 'voice: Daniel (French) is a French voice only')
    r = L.speak('озеро', 2); check(r[0] is False and 'русского' in r[1], 'voice: no Russian voice is said, not mumbled')
    sim.ttsMode = s.lua.eval("function() return 'silent' end")
    L.speak('Lake', 1); s.run(3.2); check(V.status == 'silent', 'voice: no answer from the game is noticed')
    sim.ttsMode = None
    sim.voices = s.lua.eval('{}'); r = L.speak('Lake', 1); check(r[0] is False, 'voice: no voices at all')
    s.g.SlashCmdList.WORDLENS('voice'); check(any('голосов в системе: 0' in m for m in sim.chat.values()), '/wl voice reports')
    sim.voices = None
    a = V.label(1); sim.voices = s.lua.eval("{{voiceID=0,name='Samantha'},{voiceID=3,name='Alex'}}"); V.next(1)
    check(V.label(1) != a and L.db.voice[1] == 'Alex', 'voice: the next voice is chosen and kept'); s.run(1.2)

    # radio: word, then the translation, then the next word
    sim.voices = None; n = len(said())
    shots.mini(s, 'radio'); L.radioStart(); s.run(4)
    ids = [x.id for x in said()[n:]]
    check(ids[-1] == 1 and 0 in ids, f'radio: the word, then its translation {ids}')
    L.mini.Hide(L.mini); s.run(5); n = len(said()); s.run(8); check(len(said()) == n, 'radio: silent once the window is closed')

    # settings: every row can be clicked round and redraws -----------------------------------
    s = shots.make(); L = s.L
    for t in (1, 2, 3):
        L.settingsTab(t); L.open(4)
        for r in list(L.settingRows.values()):
            b = r.b
            if r[1] == t and b.IsShown(b):
                before = r.get()
                for _ in range(5):
                    b.Click(b)
                L.settingsTab(t); L.open(4)
                check(isinstance(before, bool) == isinstance(r.get(), bool), f'settings row {r[2]!r}')
    L.onbPanel.Hide(L.onbPanel)

    # deleting a word and taking it back ------------------------------------------------------
    s = shots.make(); L = s.L; db = L.db
    n = len(db.words); L.open(1)
    i = shots.idx(L, 'seal'); row = db.words[i].row
    L.practice.auto = False; L.practice.mode = 'test'; L.practice.forceId = n; L.newQuestion(); old = L.practice.question
    L.deleteWord(i); q = L.practice.question
    check(len(db.words) == n - 1 and (q is None or q.id <= n - 1), 'delete: the word goes, no question points at an old place')
    L.undoDelete(); check(len(db.words) == n and db.words[i].row == row, 'undo: the word is back in its place')
    L.deleteWord(i); s.run(11); L.undoDelete(); check(len(db.words) == n - 1, 'undo: only for a while')

    # words in a wrapped quest text, whatever the client says about its font -------------------
    T = ('Just recently, a large bank of nomadic ogres arrived in Dustwallow Marsh. I have a feeling they are up to no good.\n\n'
         'Go to their camp and see what they are planning. Bring back anything you find near the lake before nightfall.')
    make_text = s.lua.eval('''function(t) local f=CreateFrame('Frame',nil,UIParent); f:SetSize(280,300); f:SetPoint('CENTER',0,0)
      local x=f:CreateFontString(nil,'ARTWORK'); x:SetFont('',13,''); x:SetJustifyH('LEFT'); x:SetPoint('TOPLEFT',10,-10); x:SetWidth(260); x:SetText(t); f.x=x
      GetMouseFoci=function() return {f} end return f end''')
    f = make_text(T); x = f['x']; l, b, w, h = s.sim.rect(x)
    s.L.book.Hide(s.L.book); s.sim.alt = True

    def words_found():
        got = set()
        for py in range(6, int(h), 13):
            for px in range(6, int(w), 12):
                s.sim.mouse[1] = l + px; s.sim.mouse[2] = b + h - py; s.run(.5)
                if s.L.card.IsShown(s.L.card) and s.L.lastWord:
                    got.add(s.L.lastWord)
        return got
    full = words_found()
    check({'recently', 'bank', 'camp', 'lake', 'nightfall'} <= full, f'hover: words of a quest text {sorted(full)[:8]}')
    x['_nofile'] = True
    x['_fobj'] = s.lua.eval("{_font={'',13,''}}")
    check(words_found() == full, 'hover: the same words when the client names no font file')
    x['_fobj'] = None; x['_font'][2] = 15  # the font cannot be copied at all: the client's own letter search
    l, b, w, h = s.sim.rect(x)
    s.lua.execute("WL_real=UIParent.SetFont")
    got = words_found(); check({'recently', 'camp', 'nightfall'} <= got, f'hover: found through the client {sorted(got)[:8]}')
    # an error in the window under the mouse does not stop the search
    x['_nofile'] = None; x['_font'][2] = 13; l, b, w, h = s.sim.rect(x)
    s.lua.execute("GetMouseFoci=function() return {{GetRegions=function() error('forbidden') end}} end")
    check(words_found() == full, 'hover: a failing window does not hide the texts on screen')
    check('forbidden' in (s.L.scanError or ''), 'hover: the error is kept for /wl debug')
    s.L.db.debug = True; s.sim.mouse[1] = l + 255; s.run(3); check(any('ошибка поиска' in m for m in s.sim.chat.values()), '/wl debug says the error')
    s.sim.alt = False; f.Hide(f); s.run(.3)

    # onboarding: the sentence of the last step can be pointed at
    s.L.onboarding(); s.L.onbPanel.i = 5; s.L.onbDraw(); d = s.L.onbPanel.demo; l, b, w, h = s.sim.rect(d)
    s.lua.execute("GetMouseFoci=function() return {} end"); s.sim.alt = True
    s.sim.mouse[1] = l + 85; s.sim.mouse[2] = b + h - 8; s.run(.5)
    check(s.L.card.IsShown(s.L.card) and s.L.lastWord == 'candle', f'onboarding: try a word ({s.L.lastWord})')
    s.sim.alt = False; s.L.onbPanel.Hide(s.L.onbPanel); s.run(.3)

    # letter case never gives the answer away
    cap = L.cap
    check([cap(x) for x in ('печать', 'seal', 'épée', 'Труп существа', 'СТАРОЕ', 'PvP', 'NPC', '|cff94bcffle|r lac', "l'épée", '')] ==
          ['Печать', 'Seal', 'Épée', 'Труп существа', 'Старое', 'PvP', 'NPC', '|cff94bcffLe|r lac', "L'épée", ''], 'case: a capital first letter everywhere')
    shots.mini(s, 'test', 'crate'); labels = [s.lua.eval("function(m) local o={} for _,k in ipairs(m._kids) do if k._shown and k.value and k.label then o[#o+1]=k.label._text end end return table.concat(o,'|') end")(L.mini)][0].split('|')
    check(len(labels) == 4 and all(x[0].isupper() for x in labels), f'case: all four answers {labels}')
    # by default the answer stays until «Продолжить»
    N = s.lua.eval("function(p) for _,k in ipairs(p._kids) do if k.label and k.label._text=='Продолжить' then return k end end end")
    shots.book(s, 2, 'test', 'Lake'); q = L.practice.question; L.answer(q.right); s.run(5); nb = N(L.practice)
    check(L.practice.question == q or L.practice.question.answered == q.right, 'continue: the answer stays')
    check(nb.IsShown(nb), 'continue: the button is there'); nb.Click(nb); check(L.practice.question.answered is None and not nb.IsShown(nb), 'continue: the next word')
    shots.book(s, 2, 'cards', 'Lake'); c = L.practice.cursor; L.cardGrade(True); s.run(3)
    check(L.practice.cursor == c and L.practice.shown and nb.IsShown(nb), 'continue: a card graded unseen opens first'); nb.Click(nb); check(not L.practice.shown and not nb.IsShown(nb), 'continue: then the next card')
    shots.book(s, 2, 'cards', 'Lake'); c = L.practice.cursor; L.practice.shown = True; L.refresh(); L.cardGrade(True); check(not L.practice.shown, 'continue: a card already read moves on at once')
    m = L.mini; shots.mini(s, 'test', 'Lake'); c = m.cursor; t0 = L.db.stats.today; L.miniChoose(m.q.right); s.run(5); mb = m.nextB
    check(m.cursor == c and mb.IsShown(mb) and m.ex.IsShown(m.ex), 'continue: the mini window waits, with an example')
    mb.Click(mb); check(not mb.IsShown(mb) and L.db.stats.today == t0 + 1, 'continue: the next word, counted once')
    shots.mini(s, 'cards', 'Lake'); c = m.cursor; L.miniGrade(False); s.run(3); check(m.cursor == c and m.shown and mb.IsShown(mb), 'continue: a mini card graded unseen opens first'); mb.Click(mb); check(not m.shown, 'continue: then the next one')
    # the mouse reaches the speaker and the bulb: the word's own hover area ends before them
    shots.mini(s, 'cards', 'Lake'); h, b = m.wordHover, m.lamp
    check(b.IsShown(b) and h.GetRight(h) <= b.GetLeft(b), 'bulb: not covered by the word in the mini window')
    L.db.autoNext = True
    # one click, one answer; the next word comes by itself
    shots.book(s, 2, 'test', 'Lake'); q = L.practice.question
    L.answer(q.right); s.run(.3); check(L.practice.question.answered == q.right, 'choice: the answer is shown'); s.run(1)
    check(L.practice.question.answered is None, 'choice: the next word by itself')
    # the gap exercise does not say its answer
    shots.book(s, 2, 'cloze', 'Lake'); b = L.practice.speakB
    check(not b.IsShown(b), 'gap: no speaker before the answer')
    L.answer(L.practice.question.right); s.run(.1); check(b.IsShown(b), 'gap: a speaker after it')
    # the light bulb ------------------------------------------------------------------------------
    s = shots.make(); L = s.L; db = L.db; A = L.assoc; P = L.practice; db.autoNext = True
    import time
    t0 = time.time(); ph = L.phrases(db.words[shots.idx(L, 'crate')]); dt = time.time() - t0
    check(ph[1][1] == 'Crate of Candles' and ph[1].link == 'Candles', 'bulb: a phrase that links two of your words comes first')
    check(dt < .4, f'bulb: phrases found quickly ({dt * 1000:.0f} ms)')
    check(L.phrases(db.words[shots.idx(L, 'Reduce')])[2][1] == 'Reduce Threat', 'bulb: short clean phrases')
    r = shots.idx(L, 'Reduce'); w = db.words[r]
    o = L.assocLines(w, False)
    check('Уменьш' not in o.head and o.pair is None and 'Снижение' not in ''.join(o.ex.values()) and 'ducere' in o.hook, 'bulb: before the answer no translation')
    check(L.hookGives('воздушный мешок', 'мешок') and not L.hookGives('карта мира', 'мешок'), 'bulb: a hook that says the answer is noticed')
    bad = []
    for text, from_ in ((L.hintsText, 1), (L.hintsTextFR, 3)):
        for line in text.strip().split('\n'):
            a, h, pair = line.split('|')
            if not (h and pair[0] in '~=' and ':' in pair and L.translate(a, from_) is not None):
                bad.append(a)
    check(not bad, f'bulb: every hook is complete and its word is in the lexicon {bad}')
    shots.book(s, 2, 'test', 'Lake'); check(not P.lamp.IsShown(P.lamp), 'bulb: hidden before the answer of a choice')
    q = P.question; L.answer(q.right); check(P.lamp.IsShown(P.lamp), 'bulb: there after the answer')
    s.sim.fire(P.lamp, 'OnEnter'); s.run(4); check(P.question.answered is not None and A.IsShown(A), 'bulb: the next word waits while the card is read')
    s.sim.fire(P.lamp, 'OnLeave'); s.run(1); check(P.question.answered is None and not A.IsShown(A), 'bulb: and comes after it')
    w.lapses = 4; shots.book(s, 2, 'test', 'Reduce'); check(P.lamp.IsShown(P.lamp), 'bulb: a clue for a hard word before the answer')
    P.reverse = True; L.refresh(); check(not P.lamp.IsShown(P.lamp), 'bulb: no clue when the word itself is asked'); P.reverse = False; w.lapses = 0
    # your own association: written, kept, shown after a miss, removed
    shots.book(s, 2, 'cards', 'Reduce'); P.lamp.Click(P.lamp); box = s.sim.focus
    check(box is not None and A.edit, 'bulb: a click opens the field')
    box.SetText(box, '  редуктор |cffвелосипеда  '); s.sim.fire(box, 'OnEnterPressed')
    check(w.note == 'редуктор cffвелосипеда' and not A.IsShown(A), f'bulb: the association is kept ({w.note})')
    shots.book(s, 2, 'test', 'Reduce'); L.answer('нет'); s.run(.1)
    check(any('велосипеда' in (x._text or '') for x in s.lua.eval("function(p) return p._regions end")(P).values()), 'bulb: after a miss your association is on screen')
    q = P.question; s.run(1.6); check(P.question.answered is not None, 'bulb: and long enough to read'); s.run(2)
    shots.mini(s, 'test', 'Reduce'); L.miniChoose('нет'); s.run(.1); check('велосипеда' in (L.mini.ex.src._text or ''), 'bulb: in the mini window too')
    shots.book(s, 2, 'cards', 'Reduce'); P.lamp.Click(P.lamp); s.sim.fire(s.sim.focus, 'OnEscapePressed'); check(w.note is not None, 'bulb: Esc keeps the old one')
    P.lamp.Click(P.lamp); s.sim.focus.SetText(s.sim.focus, ''); s.sim.fire(s.sim.focus, 'OnEnterPressed'); check(w.note is None, 'bulb: empty removes it')
    # French: the same bulb
    db.source = 3
    for a in ('bougie', 'caisse', 'trésor'):
        r3 = L.translate(a, 3); L.save(s.lua.table_from({'row': r3[0] if isinstance(r3, tuple) else r3, 'from': 3, 'to': 2}))
    k = len(db.words); o = L.assocLines(db.words[k], True)
    check('Тезаурус' in (o.hook or '').replace('т', 'Т', 1) or 'тезаурус' in (o.hook or '').lower(), f'bulb: a French word has its hook ({o.hook})')
    check('butin' in (o.pair or ''), 'bulb: and its pair')
    check(L.phrases(db.words[k - 2])[1].link is not None, 'bulb: French phrases link your words (Caisse de bougies)')
    check(len(s.sim.errors) == 0, f'bulb: no errors {list(s.sim.errors.values())[:2]}')
    print(f'{passed} window checks passed' if not failed else f'{failed} failed, {passed} passed')
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    main()
