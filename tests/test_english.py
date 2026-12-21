#!/usr/bin/env python3
"""English for learners and the packed data: python3 tests/test_english.py

Runs the real addon files (in .toc order) through tests/test_lookup.py's WoW API mock."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_lookup import load, ROOT  # noqa: E402

lua, L = load()
db = L.db
db.source, db.target = 1, 2


def ru(text):
    res = L.translate(text)
    row = res[0] if isinstance(res, tuple) else res
    return row.split('\t')[1] if row else None


cases = [
    # frequent words: the everyday sense, not a UI label of the game
    ('you', 'ты'), ('your', 'твой'), ('more', 'больше'), ('up', 'вверх'), ('away', 'прочь'),
    ('out', 'наружу'), ('need', 'нужно'), ('must', 'должен'), ('spell', 'заклинание'),
    # contractions
    ("can't", 'не могу'), ("I'll", 'я'), ('you’re', 'ты'), ("won't", 'не'),
    # phrasal verbs, also with the verb inflected
    ('pick up', 'подобрать'), ('picks up', 'подобрать'), ('handed in', 'сдать'),
    ('turning in', 'сдать'), ('look for', 'искать'),
    # irregular plurals
    ('teeth', 'зуб'), ('children', 'дет'),
    # the game's own data still works
    ('Wolf', 'Волк'), ('Linen Cloth', None),
]
fails = 0
for text, want in cases:
    got = ru(text)
    ok = got is not None and (want is None or want.lower() in got.lower())
    fails += not ok
    print(('ok   ' if ok else 'FAIL ') + f'{text!r:14} -> {got!r}')

# packed Forms.lua: read by key exactly like plain tables, misses are nil
checks = [
    (L.wikt[1][2]['library'] == 'библиотека', 'wikt packed lookup'),
    (L.wikt[1][2]['no-such-word-x'] is None, 'wikt miss is nil'),
    (L.ipa[1]['dictionary'] is not None, 'ipa packed lookup'),
    (L.forms[1]['wolves'] == 'wolf', 'forms packed lookup'),
    (L.wiktGender['épée'] == 'f', 'gender packed lookup'),
    (os.path.getsize(os.path.join(ROOT, 'Forms.lua')) < 7_000_000, 'Forms.lua under 7 MB'),
    (not os.path.exists(os.path.join(ROOT, 'tools', '.venv')) or os.environ.get('WL_DEV'), 'no Python environment inside the addon folder'),
]
for ok, what in checks:
    fails += not ok
    print(('ok   ' if ok else 'FAIL ') + what)
print(f'{len(cases) + len(checks) - fails}/{len(cases) + len(checks)} English and data checks passed')
sys.exit(1 if fails else 0)
