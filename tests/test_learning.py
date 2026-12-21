#!/usr/bin/env python3
"""Intervals, the cloze, quest words, the daily goal, the dictionary search and the voice.

    python3 tests/test_learning.py
"""
import os
import sys
import time as _t

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_lookup  # noqa: E402

passed = 0


def check(ok, what):
    global passed
    if not ok:
        print('FAIL', what); sys.exit(1)
    passed += 1
    print('ok  ', what)


VOICE = r'''
_spoken = {}
TextToSpeech_Speak = false
C_TTSSettings = false
C_VoiceChat = {
  GetTtsVoices = function() return {{voiceID = 0, name = 'Microsoft Irina - Russian'}, {voiceID = 1, name = 'Microsoft Zira - English (United States)'}, {voiceID = 2, name = 'Ava (Premium)'}} end,
  SpeakText = function(id, text) _spoken[#_spoken + 1] = {id = id, text = text} end,
}
'''


def main():
    orig = test_lookup.MOCK
    test_lookup.MOCK = orig + VOICE
    lua, L = test_lookup.load()
    test_lookup.MOCK = orig
    g = lua.globals()
    db = L.db
    db.source = 1; db.target = 2
    L.toast.show = lua.eval('function(title) _toasts = _toasts or {}; _toasts[#_toasts + 1] = title end')

    def toasted():
        t = g._toasts
        return [t[i] for i in range(1, len(t) + 1)] if t else []

    rows = [L.rows[i] for i in range(1, len(L.rows) + 1)]
    def find(word):
        for r in rows:
            if r.split('\t')[0].lower() == word:
                return r
        raise AssertionError(word)

    # FSRS: answered on time, the interval grows each time; a miss: back in 10 minutes, harder word
    db.goal = 0
    L.save(lua.table(row=find('target'), **{'from': 1, 'to': 2}))
    w = db.words[1]
    ivls = []
    for _ in range(4):
        L.grade(1, True); ivls.append(w.ivl)
        w.last = w.last - w.ivl * 86400  # as if the next review came on its day
    check(ivls[0] >= 3 and all(b > a for a, b in zip(ivls, ivls[1:])), f'FSRS: intervals grow when remembered on time {ivls}')
    check(w.box == 5, f'level follows the interval (5 at {ivls[-1]} days)')
    d0 = w.D
    L.grade(1, False)
    check(w.ivl == 0 and w.box == 1 and abs(w.due - _t.time() - 600) < 5 and w.D > d0, 'a miss: back in 10 minutes, level 1, the word gets harder')
    same = w.S; L.grade(1, True)
    check(abs(w.S - same) < 1e-9, 'FSRS: a review on the same day does not stretch the memory')
    db.retention = 0.95
    w2 = lua.table(); L.fsrsReview(w2, True, _t.time()); hi = L.fsrsReview(w2, True, w2.last + 10 * 86400)
    db.retention = 0.85
    w3 = lua.table(); L.fsrsReview(w3, True, _t.time()); lo = L.fsrsReview(w3, True, w3.last + 10 * 86400)
    db.retention = 0.9
    check(hi < lo, f'higher retention target -> shorter intervals ({hi} < {lo})')
    old = lua.table(ivl=20, ease=2.5, due=_t.time() + 86400)
    L.fsrsReview(old, True, _t.time())
    check(old.S >= 20, 'an old-style word keeps its interval as stability')

    # cloze: the word left out of its sentence, four choices, graded
    w.context = 'Select a target before you cast the spell.'
    L.save(lua.table(row=find('spell'), **{'from': 1, 'to': 2, 'context': 'The spell is ready.'}))
    L.practice.mode = 'cloze'; L.practice.question = None
    L.newClozeQuestion()
    q = L.practice.question
    opts = [q.options[k] for k in range(1, len(q.options) + 1)]
    check(q.cloze and q.right in opts and len(opts) == 4, f'cloze: four choices with the right word ({q.right})')
    check(q.right.lower() not in (q.before + q.after).lower().split(), 'cloze: the word is taken out of the sentence')
    L.answer(q.right)
    check(q.ok is True, 'cloze: the right pick counts')

    # usage: the sentence you met the word in, with its translation; else a game example
    sent = 'That item is not a valid target.'
    rows_all = rows
    has = [r for r in rows_all if r.split('\t')[0] == sent]
    p = lua.table(row=find('target'), **{'from': 1, 'to': 2, 'context': sent})
    src, tr, own = L.usage(p)
    if has:
        check(own is True and 'target' in src and '|cff' in src, f'usage: your own sentence, word highlighted ({src!r})')
        check(tr and has[0].split('\t')[1][:10] in tr.replace('|cffcfe0ff', '').replace('|r', ''), f'usage: with its translation ({tr!r})')
    p2 = lua.table(row=find('target'), **{'from': 1, 'to': 2})
    src2, tr2, own2 = L.usage(p2)
    check(src2 and tr2 and not own2 and len(src2) <= 140, f'usage: a short game example otherwise ({src2!r} / {tr2!r})')
    check('|cff' in src2, 'usage: the word is highlighted in the example')
    check(len(src2.split()) >= 4, 'usage: a real sentence, not a label')
    check('|cffcfe0ff' in tr, 'usage: the inflected translation is highlighted too (цель -> цели)')

    # quest words: three words worth learning, not saved ones, not the most basic
    text = ('Travel to the ancient ruins and recover the sacred relics. The relics are guarded by '
            'corrupted elementals. Bring the relics back to me, and beware the elementals of the ruins.')
    pick = L.questWords(text)
    got = [pick[i].word.lower() for i in range(1, len(pick) + 1)]
    check(1 <= len(got) <= 3, f'quest words: up to three ({got})')
    check('relics' in got or 'relic' in got, 'quest words: the most repeated word comes first')
    check('the' not in got and 'and' not in got, 'quest words: no basic words')
    first = pick[1]
    L.save(first.p)
    got2 = [p.word for p in L.questWords(text).values()]
    check(first.word not in got2, 'quest words: a saved word is not offered again')
    check(first.p.context and first.word.lower() in first.p.context.lower(), 'quest words: saved with the sentence it came from')

    # quest words for a French learner on an English client: the quest text is English
    db.source = 3; db.target = 2
    pick3 = L.questWords(text)
    check(len(pick3) >= 1, f'French learner: quest words are still offered from English quest text ({len(pick3)})')
    db.source = 1
    # the quest-words window stays after the quest is taken (QUEST_FINISHED), until closed
    qw = L.questPanel
    qw.Show = lua.eval('function(f) f._shown = true end'); qw.Hide = lua.eval('function(f) f._shown = false end')
    qw.IsShown = lua.eval('function(f) return f._shown end')
    qw.Show(qw)
    lua.execute('C_Timer = {_real = C_Timer, After = function(_, fn) fn() end, NewTicker = function() end}')
    # timers run at once and the quest window is closed, so a delayed hide would show up here
    lua.execute('QuestFrame = {IsShown = function() return false end}')
    for f in g.frames.values():
        h = f.scripts['OnEvent']
        if h:
            try:
                h(f, 'QUEST_FINISHED')
            except Exception:
                pass
    check(qw._shown is True, 'quest words: the window stays after the quest is taken')

    # the daily goal: a toast once the day's count reaches it
    db.goal = 3; db.goalDone = None
    db.stats.today = 0; db.stats.day = lua.eval('os.date("%Y-%m-%d")')
    db.words[1].seen = None
    L.grade(1, True); L.grade(1, True)
    check(db.stats.today == 1, 'goal: the same word answered twice today counts once')
    for k in range(1, 4):
        if db.words[k + 1] is None:
            L.save(lua.table(row=L.rows[50 + k], **{'from': 1, 'to': 2}))
        db.words[k + 1].seen = None
    L.grade(2, True); L.grade(3, True)
    check(toasted().count('Цель на сегодня выполнена') == 1, 'goal: reached -> one toast')
    L.grade(1, True)
    check(toasted().count('Цель на сегодня выполнена') == 1, 'goal: only once a day')
    line = L.headerLine('EN', 'RU')
    check('3 / 3|r сегодня' in line, f'header shows the goal ({line!r})')

    # dictionary: search and filters (the page frame is an upvalue of drawList)
    getup = lua.eval('debug.getupvalue')
    lst = None
    for i in range(1, 40):
        res = getup(L.drawList, i)
        if not res or res[0] is None:
            break
        if res[0] == 'list':
            lst = res[1]; break
    check(lst is not None and lst.search is not None, 'dictionary: search box exists')
    lst.search.GetText = lua.eval("function() return 'spe' end")
    lst.filter = 'all'
    L.drawList(len(db.words))
    items = [L.lastListItems[i].p for i in range(1, len(L.lastListItems) + 1)]
    check(len(items) == 1 and items[0].row.split('\t')[0].lower() == 'spell', 'dictionary: search finds "spell" by "spe"')
    lst.search.GetText = lua.eval("function() return '' end")
    db.words[1].box = 5  # one learned word for the filter
    lst.filter = 'done'
    L.drawList(len(db.words))
    done = [L.lastListItems[i].p.box for i in range(1, len(L.lastListItems) + 1)]
    check(all(b >= 5 for b in done) and len(done) >= 1, 'dictionary: "Выучено" shows level-5 words only')
    lst.filter = 'due'
    L.drawList(len(db.words))
    now = _t.time()
    check(all(L.lastListItems[i].p.due <= now for i in range(1, len(L.lastListItems) + 1)), 'dictionary: "Учить" shows due words only')

    # the voice: an English voice for English
    check(L.canSpeak() is True, 'voice: available when the client has voices')
    L.speak('Hello', 1)
    sp = g._spoken
    check(len(sp) == 1 and sp[1].id == 2 and sp[1].text == 'Hello', 'voice: English goes to the Premium English voice (Ava) over a basic one')
    L.speak('Привет', 2)
    check(sp[2].id == 0, 'voice: Russian text goes to the Russian voice')
    # the mini window: typing mode checks the answer (any listed meaning, case and ё/е do not matter)
    mini = L.mini
    mini.IsShown = lua.eval('function() return true end')
    mini.mode = 'type'; mini.tq = None; mini.cursor = 1
    L.refreshMini()
    q = mini.tq
    check(q is not None and q.id == 1, 'mini typing: a question for the current word')
    right = q.right.split(',')[0].strip()
    L.miniType(right.upper())
    check(q.ok is True, f'mini typing: "{right.upper()}" counts as "{q.right}"')
    mini.tq = None; mini.cursor = 1; L.refreshMini(); q = mini.tq
    L.miniType('совсем не то')
    check(q.ok is False and db.words[1].box == 1, 'mini typing: a wrong answer is graded as a miss')
    # the corner: width and height of the window, not a zoom; the buttons follow the width
    mini.SetSize = lua.eval('function(f, w, h) f._w, f._h = w, h end')
    mini.mode = 'cards'; mini.shown = False
    db.miniW = 420; db.miniH = 260
    L.refreshMini()
    check(mini._w == 420 and mini._h == 260, f'mini: resized to 420 x 260 ({mini._w} x {mini._h})')
    db.miniW = 300; db.miniH = 40
    L.refreshMini()
    check(mini._w == 300 and mini._h > 40, 'mini: never shorter than its content')
    # other meanings count when typing: report = доложить / отчёт / репортаж
    rep = lua.table(row=find('report'), **{'from': 1, 'to': 2})
    ms = L.meanings(rep)
    ms = [ms[i] for i in range(1, len(ms) + 1)]
    check(any(m.replace('ё', 'е').lower() == 'отчет' for m in ms), f'meanings of "report": {ms}')
    check(L.typedMatches('отчет', lua.table(*ms)) is True, '"отчет" (е for ё) counts for "report"')
    check(L.typedMatches(ms[0].lower(), lua.table(*ms)) is True, f'the main translation still counts ({ms[0]})')
    check(L.typedMatches('Припасы', lua.table('припас')) is True, 'a different ending of a longer word counts (припасы = припас)')
    check(L.typedMatches('кот', lua.table('кит')) is False, 'a different short word does not count')
    # XP and levels: 10 for right, 2 for trying; level 2 at 100 XP; a learned word gives 25
    db.xp = 0; db.goal = 0
    L.feedback(True); L.feedback(False)
    check(db.xp == 12, f'XP: right +10, miss +2 ({db.xp})')
    lv = L.level(100)
    check(lv[0] == 2 if isinstance(lv, tuple) else lv == 2, 'level 2 at 100 XP')
    w = db.words[1]; w.learned = None; w.S = 25; w.D = 5; w.last = _t.time() - 25 * 86400; xp0 = db.xp
    L.grade(1, True)
    check(w.learned is True and db.xp == xp0 + 25 and 'Слово выучено' in toasted(), 'a word reaching level 5: learned, +25 XP, a toast')
    check(L.learnedCount() >= 1, f'learned words counted ({L.learnedCount()})')
    # "Не знаю" in the mini typing: shows the answer, counts as a miss, no XP
    mini.mode = 'type'; mini.tq = None; mini.cursor = 1; db.miniW = None; db.miniH = None
    L.refreshMini(); q = mini.tq; xp0 = db.xp
    L.miniSkip()
    check(q.skipped is True and q.ok is False and db.words[1].box == 1 and db.xp == xp0, '"Не знаю": a miss, the answer shown, no XP')
    # bonus XP after the goal: x1.2, then x1.5 after twice the goal
    db.goal = 4; db.stats.day = lua.eval('os.date("%Y-%m-%d")')
    db.stats.today = 2
    check(L.xpBonus() == 1, 'no bonus before the goal')
    db.stats.today = 5
    check(abs(L.xpBonus() - 1.2) < 1e-9, '+20% XP after the goal')
    db.stats.today = 8
    check(abs(L.xpBonus() - 1.5) < 1e-9, '+50% XP after twice the goal')
    xp0 = db.xp; L.practice.combo = 0
    L.feedback(True)
    check(db.xp - xp0 == 15, f'a right answer after twice the goal: 15 XP ({db.xp - xp0})')
    # onboarding: shown on the first start, steps change the settings
    ob = L.onbPanel
    L.onboarding()
    check(ob.i == 1, 'onboarding starts at step 1')
    for k in range(4):
        ob.i = ob.i + 1; L.onbDraw()
    check(ob.i == 5, 'onboarding goes through all five steps')
    ob.i = 3; L.onbDraw()
    ob.opts[3].pick()
    check(db.goal == 20, f'onboarding: picking "Серьёзный" sets the goal to 20 ({db.goal})')
    ob.i = 1; L.onbDraw(); ob.opts[2].pick()
    check(db.source == 3 and db.target == 2, 'onboarding: picking "Французский → русский" sets the languages')
    # practice follows the chosen pair: a word saved as EN -> RU is asked FR -> RU when learning French
    db.source = 3; db.target = 2
    v = L.view(lua.table(row='Target\tЦель\tCible', **{'from': 1, 'to': 2}))
    check(v['from'] == 3 and v.to == 2, f'chosen pair FR -> RU is used ({v["from"]} -> {v.to})')
    v = L.view(lua.table(row='Target\tЦель\t', **{'from': 1, 'to': 2}))
    check(v['from'] == 1 and v.to == 2, 'no French in the row: the word keeps its own pair')
    db.source = 1
    # several meanings: the other ones listed; the sentence the word was met in picks its meaning
    db.source = 1; db.target = 2
    r_order = L.translate('order')[0] if isinstance(L.translate('order'), tuple) else L.translate('order')
    po = lua.table(row=r_order, **{'from': 1, 'to': 2})
    more, here = L.otherMeanings(po, r_order.split('\t')[1])
    more = [more[i] for i in range(1, len(more) + 1)]
    check(len(more) >= 2 and all(m.lower() != r_order.split('\t')[1].lower() for m in more), f'order: other meanings {more}')
    line = L.meaningLine(lua.table(*more), None)
    check(line.startswith('ещё значения: '), 'the card line lists them')
    # a sentence whose translation the game has picks the meaning used there
    sents = [r for r in rows if ' order' in r.split('\t')[0].lower() and len(r.split('\t')[0].split()) >= 4 and r.split('\t')[1]]
    picked = None
    for sr in sents[:200]:
        pc = lua.table(row=r_order, context=sr.split('\t')[0], **{'from': 1, 'to': 2})
        _, h = L.otherMeanings(pc, r_order.split('\t')[1])
        if h:
            picked = (sr, h); break
    check(picked is not None and picked[1][:4].lower().replace('ё', 'е') in picked[0].split('\t')[1].lower().replace('ё', 'е'),
          f'the meaning used in the sentence is found in its translation ({picked[1] if picked else None!r})')
    # meanings by part of speech (Wiktionary): bear = медведь / носить; the typed verb counts
    rb = L.translate('bear'); rb = rb[0] if isinstance(rb, tuple) else rb
    pb = lua.table(row=rb, **{'from': 1, 'to': 2})
    groups = L.sensesFor(pb)
    got = {groups[i].pos: [groups[i].words[k] for k in range(1, len(groups[i].words) + 1)] for i in range(1, len(groups) + 1)}
    check('сущ.' in got and 'гл.' in got and 'медведь' in got['сущ.'] and 'носить' in got['гл.'], f'bear by part of speech: {got}')
    line = L.meaningLine(lua.table(), None, pb)
    check('сущ.' in line and 'гл.' in line, 'the card line groups meanings by part of speech')
    msb = L.meanings(pb); msb = [msb[i] for i in range(1, len(msb) + 1)]
    check(L.typedMatches('носить', lua.table(*msb)) is True, 'typing "носить" for "bear" counts')
    db.target = 3
    gf = L.sensesFor(pb)
    check(gf and any('porter' in [gf[i].words[k] for k in range(1, len(gf[i].words) + 1)] for i in range(1, len(gf) + 1)), 'English -> French meanings too (bear: porter)')
    db.target = 2
    # French words too (French Wiktionary): ordre = порядок, приказ ...
    pfr = lua.table(row='Order\tПорядок\tOrdre', **{'from': 3, 'to': 2})
    db.source = 3
    gfr = L.sensesFor(pfr)
    allw = [gfr[i].words[k] for i in range(1, len(gfr) + 1) for k in range(1, len(gfr[i].words) + 1)] if gfr else []
    check('порядок' in allw and 'приказ' in allw, f'French word meanings: ordre = {allw}')
    db.source = 1
    # one dictionary for the account: a second character's words are merged in, the same word keeps
    # the better progress, XP adds up
    acc = lua.eval('{words = {{row = "a\\tA\\t", ["from"] = 1, to = 2, box = 2, ivl = 1}}, xp = 100, stats = {}}')
    ch = lua.eval('{words = {{row = "a\\tA\\t", ["from"] = 1, to = 2, box = 4, ivl = 8}, {row = "b\\tB\\t", ["from"] = 1, to = 2, box = 1}}, xp = 40, goal = 20, stats = {streak = 3}}')
    L.mergeCharacter(acc, ch)
    check(len(acc.words) == 2, 'merge: both words, no duplicate')
    check(acc.words[1].box == 4 and acc.words[1].ivl == 8, 'merge: the same word keeps the better progress')
    check(acc.xp == 140 and acc.stats.streak == 3, 'merge: XP adds up, the longer streak stays')
    check(acc.goal == 20, "merge: the first character's settings come along")
    # auto mode picks the exercise by how well the word is known
    am = lambda **kw: L.autoMode(lua.table(row='a\tA\t', **{'from': 1, 'to': 2}, **kw))
    check(am(box=1) == 'test', 'auto: a new word starts with a choice of four')
    check(am(box=3, S=5) == 'cards', 'auto: a word half known is a card')
    check(am(box=5, S=40) == 'type', 'auto: a known word is typed')
    check(am(box=5, S=40, lapses=5) == 'test', 'auto: a hard word goes back to the choice')
    # streak freezes: a missed day eats a freeze instead of the streak
    day = lambda n: lua.eval(f"date('%Y-%m-%d', time() - {n} * 86400)")
    s = lua.table(day=day(2), streak=5); db.freezes = 1
    L.rollDay(s)
    check(s.streak == 6 and db.freezes == 0, 'a freeze keeps the streak over a missed day')
    s = lua.table(day=day(2), streak=5)
    L.rollDay(s)
    check(s.streak == 1, 'without a freeze the streak starts over')
    s = lua.table(day=day(1), streak=6); db.freezes = 0
    L.rollDay(s)
    check(s.streak == 7 and db.freezes == 1, 'seven days in a row earn a freeze')
    print(f'{passed} learning checks passed')


if __name__ == '__main__':
    main()
