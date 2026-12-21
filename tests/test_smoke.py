#!/usr/bin/env python3
"""Every page, practice mode and mini-window mode is drawn without a Lua error: with an empty
dictionary, with words, in each language pair, reversed and not.

    python3 tests/test_smoke.py
"""
import itertools
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_lookup  # noqa: E402


def main():
    lua, L = test_lookup.load()
    db = L.db
    g = lua.globals()
    runs = 0
    errors = []
    lua.execute('_try = function(f, ...) local ok, err = pcall(f, ...) return ok, tostring(err) end')
    try_ = g._try

    def run(what, f, *args):
        nonlocal runs
        runs += 1
        ok, err = try_(f, *args)
        if not ok:
            errors.append(f'{what}: {err}')

    rows = [L.rows[i] for i in range(1, 400)]
    sentences = [r for r in rows if len(r.split('\t')[0].split()) >= 5][:3]
    words = [r for r in rows if ' ' not in r.split('\t')[0] and all(r.split('\t')[:3])][:12]
    mini = L.mini
    mini.IsShown = lua.eval('function() return true end')
    for filled in (False, True):
        if filled:
            for i, r in enumerate(words):
                ctx = sentences[i % len(sentences)] .split('\t')[0] if i % 2 else None
                L.save(lua.table(row=r, context=ctx, **{'from': 1, 'to': 2}))
        for (src, tgt), rev in itertools.product([(1, 2), (3, 2), (2, 1), (1, 3), (0, 2)], (False, True)):
            db.source, db.target = src, tgt
            L.practice.reverse = rev
            for page in (1, 2, 3, 4):
                run(f'page {page} words={filled} {src}->{tgt} rev={rev}', L.open, page)
            for mode in ('cards', 'test', 'type', 'cloze', 'gender', 'verbs'):
                L.practice.mode = mode; L.practice.question = None
                run(f'practice {mode} words={filled} {src}->{tgt} rev={rev}', L.refresh)
                q = L.practice.question
                if q and not q.empty and q.right:
                    run(f'answer {mode}', L.answer, q.right)
                    run(f'after answer {mode}', L.refresh)
            for mode in ('cards', 'test', 'type', 'dict'):
                mini.mode = mode; mini.q = None; mini.tq = None; mini.shown = False
                run(f'mini {mode} words={filled} {src}->{tgt} rev={rev}', L.refreshMini)
                if mode == 'cards':
                    mini.shown = True; run('mini cards shown', L.refreshMini)
                if mode == 'type' and mini.tq:
                    run('mini type answer', L.miniType, 'x'); run('mini type next', L.miniType, 'x')
                    mini.tq = None; L.refreshMini(); run('mini skip', L.miniSkip)
                if mode == 'test' and mini.q:
                    run('mini choose', L.miniChoose, mini.q.right)
    db.source, db.target = 1, 2
    run('onboarding', L.onboarding)
    for i in range(1, 6):
        L.onbPanel.i = i; run(f'onboarding step {i}', L.onbDraw)
    run('quest words', L.showQuestWords, 'Bring me ten wolf pelts from the forest. The wolves are hungry this winter.')
    run('header', L.headerLine, 'EN', 'RU')
    run('goal ring', L.updateGoalRing)
    if errors:
        print('\n'.join(errors[:20])); print(f'FAIL {len(errors)} of {runs}'); sys.exit(1)
    print(f'{runs} screens and answers drawn without errors')


if __name__ == '__main__':
    main()
