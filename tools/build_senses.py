#!/usr/bin/env python3
"""Meanings of English words by part of speech, with Russian and French translations, from the
English Wiktionary (Kaikki.org JSONL, CC BY-SA), kept to the words the game uses.

    python3 tools/build_senses.py            # streams ~530 MB, nothing big is saved
    python3 tools/build_senses.py dump.jsonl.gz

Writes WordLens/Senses.lua with two texts, read on demand:
  L.sensesText    English words (English Wiktionary):  word \\t ru \\t fr
  L.sensesTextFR  French words (French Wiktionary):    word \\t ru \\t en
each field "pos:w1,w2;pos:w3" (pos: n v a r = noun verb adj adverb), one word per sense.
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
URL_FR = 'https://kaikki.org/frwiktionary/Fran%C3%A7ais/kaikki.org-dictionary-Fran%C3%A7ais.jsonl.gz'
POS = {'noun': 'n', 'verb': 'v', 'adj': 'a', 'adv': 'r'}
BAD_TAGS = {'archaic', 'obsolete', 'dated', 'slang', 'vulgar', 'offensive', 'derogatory', 'dialectal', 'rare',
            'poetic', 'humorous', 'colloquial', 'nonstandard', 'proscribed', 'regional', 'historical',
            'jocular', 'pejorative', 'euphemistic', 'childish', 'literary'}
CLEAN = {'ru': re.compile(r'^[А-Яа-яЁё][А-Яа-яЁё \-]{0,24}$'), 'fr': re.compile(r"^[A-Za-zÀ-ÿœŒ][A-Za-zÀ-ÿœŒ '\-]{0,24}$"),
         'en': re.compile(r"^[A-Za-z][A-Za-z '\-]{0,24}$")}
MAX_POS, MAX_WORDS = 3, 4
CODE = re.compile(r'"(?:lang_)?code": ?"(?:ru|fr)"')
ACCENTS = re.compile('[\u0300\u0301]')


def vocabulary(col=0, pattern=r"[A-Za-z][a-z']+"):
    """Words of the game in one language: every word of that column of the lexicon."""
    text = open(os.path.join(ROOT, 'Lexicon.lua'), encoding='utf-8').read()
    words = set()
    for line in text.split('\n'):
        cols = line.split('\\t')  # the lexicon keeps tabs as the escape \\t inside Lua strings
        if len(cols) > col:
            for w in re.findall(pattern, cols[col]):
                words.add(w.lower())
    return words


def stream(path, url=URL):
    if path:
        return gzip.open(path, 'rt', encoding='utf-8')
    req = urllib.request.Request(url, headers={'User-Agent': 'WordLens build_senses'})
    raw = urllib.request.urlopen(req, timeout=120)
    return io.TextIOWrapper(gzip.GzipFile(fileobj=raw), encoding='utf-8')


def collect(lines, vocab, lang, codes):
    """meanings by part of speech: one translation per sense, the senses kept in order"""
    out = defaultdict(lambda: {c: OrderedDict() for c in codes})
    t0, n = time.time(), 0
    code_re = re.compile(r'"(?:lang_)?code": ?"(?:%s)"' % '|'.join(codes))
    for line in lines:
        n += 1
        if n % 300000 == 0:
            print(f'  {lang}: {n} entries, {len(out)} words, {time.time() - t0:.0f}s', flush=True)
        if not code_re.search(line):
            continue
        e = json.loads(line)
        if e.get('lang_code') != lang:
            continue
        word = e.get('word', '')
        key = word.lower()
        pos = POS.get(e.get('pos'))
        if not pos or key not in vocab or (word != key and word != key[:1].upper() + key[1:]):
            continue
        groups = OrderedDict()
        for i, sense in enumerate(e.get('senses', [])):
            if BAD_TAGS & set(sense.get('tags', [])):
                continue
            for tr in sense.get('translations', []):
                groups.setdefault(('s', i), []).append(tr)
        for tr in e.get('translations', []):
            groups.setdefault(('t', tr.get('sense_index') or tr.get('sense') or ''), []).append(tr)
        for trs in groups.values():
            for code in codes:
                for tr in trs:
                    if (tr.get('code') or tr.get('lang_code')) != code or BAD_TAGS & set(tr.get('tags', [])):
                        continue
                    w = ACCENTS.sub('', (tr.get('word') or '').strip())
                    if not CLEAN[code].match(w):
                        continue
                    slot = out[key][code].setdefault(pos, [])
                    if w.lower() not in [x.lower() for x in slot] and len(slot) < MAX_WORDS:
                        slot.append(w)
                    break
    lines_out = []
    for key in sorted(out):
        fields = [';'.join(f'{p}:{",".join(ws)}' for p, ws in list(out[key][c].items())[:MAX_POS] if ws) for c in codes]
        if any(fields):
            lines_out.append(key + '\t' + '\t'.join(fields))
    print(f'  {lang}: {n} entries read, {len(lines_out)} words, {time.time() - t0:.0f}s', flush=True)
    return '\n'.join(lines_out)


def main():
    en = collect(stream(sys.argv[1] if len(sys.argv) > 1 else None), vocabulary(0), 'en', ('ru', 'fr'))
    fr = collect(stream(sys.argv[2] if len(sys.argv) > 2 else None, URL_FR),
                 vocabulary(2, r"[A-Za-zÀ-ÿœŒ][a-zà-ÿœ'\-]+"), 'fr', ('ru', 'en'))
    lua = ('-- Meanings by part of speech, one translation per sense, read on demand.\n'
           '-- English words: English Wiktionary; French words: French Wiktionary (both via Kaikki.org, CC BY-SA 4.0).\n'
           '-- Built by tools/build_senses.py.  word \\t ru \\t fr  /  word \\t ru \\t en,  each "pos:w1,w2;pos:w3".\n'
           'local L=select(2,...)\n'
           'L.sensesText="\\n"..[[\n' + en + '\n]]\n'
           'L.sensesTextFR="\\n"..[[\n' + fr + '\n]]\n')
    open(os.path.join(ROOT, 'Senses.lua'), 'w', encoding='utf-8').write(lua)
    print(f'done: {len(lua) / 1e6:.2f} MB')


if __name__ == '__main__':
    main()
