#!/usr/bin/env python3
"""Build WordLens/Lexicon.lua from official game text only.

    git clone --depth 1 https://github.com/rphlmr/forever-rosetta-stone rosetta
    python3 tools/build_lexicon.py rosetta forms.json

Forever Rosetta Stone notes the origin of every field in its catalogs. A row is kept only
when all three languages (EN, RU, FR) are the game's own text in that language:
  origin "original", its locale is the row's language, and the source is the game client
  (directly or through Wago.tools), Blizzard's web API, or EG Link's record of what the game shows.
Text from QuestieDB, Wowhead, Icy Veins, other addons and AI is left out.

Rows are of two kinds:
  names      items, spells, talents, zones, factions, quests, interface strings
  sentences  pairs taken from the official quest, item and spell descriptions, for examples.
             Paragraphs and sentences must match one to one in all three languages, and enough
             of the English words must have their translation in the other two.
forms.json is the unpacked word data (lemmas and Wiktionary pairs) that build_forms.py makes.
"""
from collections import Counter, defaultdict
from pathlib import Path
import json
import os
import re
import sys

ROOT = Path(__file__).resolve().parent.parent / 'WordLens'
LANGS = ('enUS', 'ruRU', 'frFR')
SOURCES = {'wowClient', 'wago', 'blizzard', 'egLink', 'wowClientCache', 'nativeContextReuse'}
NAMES = 'items spells areas npcs quests maps classes races creaturetypes globalstrings itemsubclasses factions talents'.split()
TEXTS = {'quests': ('description',), 'items': ('description',), 'spells': ('description', 'auraDescription')}
PER_WORD = 3       # sentences wanted for each word
MARKUP = re.compile(r'[|$%{}<>\[\]\\]|\d\d')

UPPER = 'АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯÀÂÄÆÇÉÈÊËÎÏÔÖÙÛÜŸŒ'
LOWER = 'абвгдеёжзийклмнопрстуфхцчшщъыьэюяàâäæçéèêëîïôöùûüÿœ'
FOLD = str.maketrans(UPPER + 'ABCDEFGHIJKLMNOPQRSTUVWXYZ’', LOWER + "abcdefghijklmnopqrstuvwxyz'")
TOKEN = re.compile(r"[^\W\d_]+")


def fold(s):
    return s.translate(FOLD)


def official(loc, lang, field):
    text = loc.get(field)
    meta = loc.get('translationMetadata', {}).get('fields', {}).get(field, {})
    if isinstance(text, str) and meta.get('origin') == 'original' and meta.get('source') in SOURCES \
            and meta.get('sourceLocale') == lang:
        return text
    return None


def records(root, kind):
    for f in sorted(os.scandir(root / 'catalogs' / kind), key=lambda e: e.name):
        if f.name.endswith('.json'):
            loc = json.load(open(f.path, encoding='utf-8')).get('locales', {})
            if all(l in loc for l in LANGS):
                yield [loc[l] for l in LANGS]


def names(root):
    rows, stats = set(), Counter()
    for kind in NAMES:
        field = 'title' if kind == 'quests' else 'name'
        for loc in records(root, kind):
            t = [official(loc[i], LANGS[i], field) for i in range(3)]
            if None in t:
                stats[kind, 'left out'] += 1
                continue
            t = [' '.join(x.split()) for x in t]
            if not all(t) or len(t[0]) >= 120 or any(c in x for x in t for c in '|%$\\'):
                continue
            if len(set(t)) == 1 or not re.search('[а-яА-Я]', t[1]):
                continue
            rows.add(tuple(t))
            stats[kind, 'kept'] += 1
    return rows, stats


def split_sentences(p):
    return [s.strip() for s in re.split(r'(?<=[.!?…])["»”]?\s+(?=[«"“—–-]?\s?[A-ZА-ЯЁÀ-ÖØ-Þ])', p.strip()) if s.strip()]


class Judge:
    """Does the other language say the same? Counts the words whose translation is there."""

    def __init__(self, path):
        d = json.load(open(path, encoding='utf-8'))
        self.forms = d['forms']
        self.dict = {to: {} for to in ('2', '3')}
        for to in self.dict:
            for src in ('wikt', 'align'):
                table = d[src]['1'].get(to, {}) if isinstance(d[src], dict) else {}
                for w, t in table.items():
                    self.dict[to].setdefault(w, set()).update(x[:5] for x in TOKEN.findall(fold(str(t))) if len(x) > 2)

    def lemma(self, w, lang):
        return str(self.forms[lang].get(w, w)).lstrip('!')

    def share(self, en, other, to):
        have = set()
        for w in TOKEN.findall(fold(other)):
            have.update((w[:5], self.lemma(w, to)[:5]))
        known = hit = 0
        for w in {self.lemma(w, '1') for w in TOKEN.findall(fold(en)) if len(w) > 3}:
            want = self.dict[to].get(w)
            if want:
                known += 1
                hit += bool(want & have)
        return hit / known if known >= 2 else 0


def sentences(root, judge):
    seen, out = set(), []
    for kind, fields in TEXTS.items():
        for loc in records(root, kind):
            for field in fields:
                t = [official(loc[i], LANGS[i], field) for i in range(3)]
                if None in t:
                    continue
                paras = [[p for p in re.split(r'\n+|\|n|\$[bB]', x) if p.strip()] for x in t]
                if len({len(p) for p in paras}) != 1:
                    continue
                for group in zip(*paras):
                    parts = [split_sentences(p) for p in group]
                    if len({len(p) for p in parts}) != 1:
                        continue
                    for s in zip(*parts):
                        s = tuple(' '.join(x.split()) for x in s)
                        if s in seen or any(MARKUP.search(x) for x in s):
                            continue
                        n = len(TOKEN.findall(s[0]))
                        if not (4 <= n <= 16 and all(18 <= len(x) <= 100 and x[-1] in '.!?' for x in s)):
                            continue
                        if not all(.6 <= len(x) / len(s[0]) <= 1.8 for x in s[1:]) or not re.search('[а-я]', s[1]):
                            continue
                        score = min(judge.share(s[0], s[1], '2'), judge.share(s[0], s[2], '3'))
                        if score >= .4:
                            seen.add(s)
                            out.append((score, s))
    return out


def choose(pairs, taken):
    """The best sentences: every word of each language gets up to PER_WORD of them."""
    have = [Counter(), Counter(), Counter()]
    rows = set()
    for score, s in sorted(pairs, key=lambda p: (-round(p[0], 1), abs(len(p[1][0]) - 48), p[1])):
        words = [{w for w in TOKEN.findall(fold(x)) if len(w) > 2} for x in s]
        if s not in taken and any(have[i][w] < PER_WORD for i in range(3) for w in words[i]):
            rows.add(s)
            for i in range(3):
                have[i].update(words[i])
    return rows


def write(rows):
    rows = sorted(rows)
    with open(ROOT / 'Lexicon.lua', 'w', encoding='utf-8') as f:
        f.write('-- Generated by tools/build_lexicon.py: official game text only. Do not edit.\nlocal _,L=...\nL.rows={\n')
        for row in rows:
            f.write(json.dumps('\t'.join(row), ensure_ascii=False) + ',\n')
        f.write('}\nL.index={\n')
        for j in range(3):
            ix = defaultdict(list)
            for n, row in enumerate(rows, 1):
                ix[re.sub('[A-ZА-ЯЁÀ-ÖØ-ÞŒ]', lambda m: m.group().lower(), row[j])].append(n)
            f.write('{\n' + ''.join(f'{n},' for _, ids in sorted(ix.items()) for n in ids) + '\n},\n')
        f.write('}\n')


def main():
    root = Path(sys.argv[1])
    rows, stats = names(root)
    for kind in NAMES:
        print(f'  {kind:15} kept {stats[kind, "kept"]:6}   not official {stats[kind, "left out"]:6}')
    pairs = sentences(root, Judge(sys.argv[2]))
    chosen = choose(pairs, rows)
    write(rows | chosen)
    print(f'names {len(rows)}, sentences {len(chosen)} of {len(pairs)} good ones')


if __name__ == '__main__':
    main()
