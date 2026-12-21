#!/usr/bin/env python3
"""Meanings of English words by part of speech, with Russian and French translations, from the
English Wiktionary (Kaikki.org JSONL, CC BY-SA), kept to the words the game uses.

    python3 tools/build_senses.py            # streams ~530 MB, nothing big is saved
    python3 tools/build_senses.py dump.jsonl.gz

Writes WordLens/Senses.lua: L.senses (packed text, read on demand):
  word \\t ru \\t fr      where ru/fr = "pos:w1,w2;pos:w3"  (pos: n v a r = noun verb adj adverb)
"""
import gzip
import io
import json
import os
import re
import sys
import time
import urllib.request
from collections import OrderedDict, defaultdict

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.join(REPO, 'WordLens')
URL = 'https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl.gz'
POS = {'noun': 'n', 'verb': 'v', 'adj': 'a', 'adv': 'r'}
BAD_TAGS = {'archaic', 'obsolete', 'dated', 'slang', 'vulgar', 'offensive', 'derogatory', 'dialectal', 'rare',
            'poetic', 'humorous', 'colloquial', 'nonstandard', 'proscribed', 'regional', 'historical',
            'jocular', 'pejorative', 'euphemistic', 'childish', 'literary'}
CLEAN = {'ru': re.compile(r'^[А-Яа-яЁё][А-Яа-яЁё \-]{0,24}$'), 'fr': re.compile(r"^[A-Za-zÀ-ÿœŒ][A-Za-zÀ-ÿœŒ '\-]{0,24}$")}
MAX_POS, MAX_WORDS = 3, 4
CODE = re.compile(r'"(?:lang_)?code": ?"(?:ru|fr)"')
ACCENTS = re.compile('[\u0300\u0301]')


def vocabulary():
    """English words of the game: every word of the lexicon's English texts."""
    text = open(os.path.join(ROOT, 'Lexicon.lua'), encoding='utf-8').read()
    words = set()
    for line in text.split('\n'):
        en = line.split('\t', 1)[0]
        for w in re.findall(r"[A-Za-z][a-z']+", en):
            words.add(w.lower())
    return words


def stream(path):
    if path:
        return gzip.open(path, 'rt', encoding='utf-8')
    req = urllib.request.Request(URL, headers={'User-Agent': 'WordLens build_senses'})
    raw = urllib.request.urlopen(req, timeout=120)
    return io.TextIOWrapper(gzip.GzipFile(fileobj=raw), encoding='utf-8')


def main():
    vocab = vocabulary()
    print('game words:', len(vocab), flush=True)
    out = defaultdict(lambda: {'ru': OrderedDict(), 'fr': OrderedDict()})
    t0, n, kept = time.time(), 0, 0
    for line in stream(sys.argv[1] if len(sys.argv) > 1 else None):
        n += 1
        if n % 200000 == 0:
            print(f'{n} entries, {kept} kept, {time.time() - t0:.0f}s', flush=True)
        if not CODE.search(line):
            continue
        e = json.loads(line)
        if e.get('lang_code') != 'en':
            continue
        word = e.get('word', '')
        key = word.lower()
        pos = POS.get(e.get('pos'))
        if not pos or key not in vocab or (word != key and word != key.capitalize()):
            continue
        # translations grouped by sense: one word per sense, so the meanings differ
        groups = OrderedDict()
        for i, sense in enumerate(e.get('senses', [])):
            if BAD_TAGS & set(sense.get('tags', [])):
                continue
            for tr in sense.get('translations', []):
                groups.setdefault(('s', i), []).append(tr)
        for tr in e.get('translations', []):
            groups.setdefault(('t', tr.get('sense') or ''), []).append(tr)
        got = False
        for trs in groups.values():
            for code in ('ru', 'fr'):
                for tr in trs:
                    if (tr.get('code') or tr.get('lang_code')) != code or BAD_TAGS & set(tr.get('tags', [])):
                        continue
                    w = ACCENTS.sub('', (tr.get('word') or '').strip())
                    if not CLEAN[code].match(w):
                        continue
                    slot = out[key][code].setdefault(pos, [])
                    if w.lower() not in [x.lower() for x in slot] and len(slot) < MAX_WORDS:
                        slot.append(w); got = True
                    break  # the first good word of this sense only
        kept += got
    lines = []
    for key in sorted(out):
        fields = []
        for code in ('ru', 'fr'):
            parts = [f'{p}:{",".join(ws)}' for p, ws in list(out[key][code].items())[:MAX_POS] if ws]
            fields.append(';'.join(parts))
        if any(fields):
            lines.append(key + '\t' + '\t'.join(fields))
    body = '\n'.join(lines)
    lua = ('-- Meanings by part of speech (English Wiktionary via Kaikki.org, CC BY-SA 4.0).\n'
           '-- Built by tools/build_senses.py: word \\t ru \\t fr, each "pos:w1,w2;pos:w3".\n'
           'local L=select(2,...)\n'
           'L.sensesText="\\n"..[[\n' + body + '\n]]\n')
    open(os.path.join(ROOT, 'Senses.lua'), 'w', encoding='utf-8').write(lua)
    print(f'done: {n} entries read, {len(lines)} words, {len(lua) / 1e6:.1f} MB, {time.time() - t0:.0f}s')


if __name__ == '__main__':
    main()
