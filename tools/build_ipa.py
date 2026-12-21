#!/usr/bin/env python3
"""Stream Kaikki.org Wiktionary dumps (EN, RU, FR) and extract IPA pronunciations
for all words in WordLens's vocabulary into tools/.cache/ipa.json.

    tools/.venv/bin/python tools/build_ipa.py
"""
import gzip
import json
import os
import re
import struct
import subprocess
import time

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.join(REPO, 'WordLens')  # the addon folder
CACHE = os.path.join(REPO, 'tools', '.cache')

URLS = {
    'fr': 'https://kaikki.org/dictionary/French/kaikki.org-dictionary-French.jsonl.gz',
    'ru': 'https://kaikki.org/dictionary/Russian/kaikki.org-dictionary-Russian.jsonl.gz',
    'en': 'https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl.gz',
}

UPPER = 'АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯÀÂÄÆÇÉÈÊËÎÏÔÖÙÛÜŸŒ'
LOWER = 'абвгдеёжзийклмнопрстуфхцчшщъыьэюяàâäæçéèêëîïôöùûüÿœ'
FOLD = str.maketrans(UPPER + 'ABCDEFGHIJKLMNOPQRSTUVWXYZ’', LOWER + 'abcdefghijklmnopqrstuvwxyz\'')

BAD_IPA_TAGS = {
    'Quebec', 'Canada', 'Switzerland', 'Belgium', 'Louisiana', 'Acadia', 'obsolete',
    'archaic', 'dated', 'dialectal', 'regional', 'nonstandard', 'rare', 'Scotland',
    'Ireland', 'Australia', 'New-Zealand', 'India', 'South-Africa', 'Cockney',
    'phoneme', 'letter-name', 'unstressed', 'weak', 'fast', 'casual', 'allegro',
}
GOOD_EN_TAGS = {'General-American', 'US', 'Received-Pronunciation', 'UK'}
GOOD_FR_TAGS = {'France', 'Paris', 'Standard'}


def fold(s):
    return s.translate(FOLD)


def font_cmap(path):
    data = open(path, 'rb').read()
    num_tables = struct.unpack('>H', data[4:6])[0]
    cmap_off = None
    for i in range(num_tables):
        tag, _, off, _ = struct.unpack('>4sIII', data[12 + i * 16:28 + i * 16])
        if tag == b'cmap':
            cmap_off = off; break
    num_sub = struct.unpack('>H', data[cmap_off + 2:cmap_off + 4])[0]
    chars = set()
    for i in range(num_sub):
        _, _, sub_off = struct.unpack('>HHI', data[cmap_off + 4 + i * 8:cmap_off + 12 + i * 8])
        o = cmap_off + sub_off
        if struct.unpack('>H', data[o:o + 2])[0] == 4:
            sc = struct.unpack('>H', data[o + 6:o + 8])[0] // 2
            ends = struct.unpack(f'>{sc}H', data[o + 14:o + 14 + sc * 2])
            starts = struct.unpack(f'>{sc}H', data[o + 16 + sc * 2:o + 16 + sc * 4])
            for a, b in zip(starts, ends):
                if a != 0xFFFF:
                    chars.update(range(a, b + 1))
    return chars


def load_vocab():
    """Collect every word & lemma WordLens can look up or display (EN, RU, FR)."""
    vocab = {'en': set(), 'ru': set(), 'fr': set()}

    def add_text(lang, s):
        s = fold(s.strip())
        if not s:
            return
        if ' ' not in s:
            vocab[lang].add(s)
        else:
            vocab[lang].add(s)
            for w in re.findall(r"[^\W\d_]+(?:'[^\W\d_]+)*", s):
                vocab[lang].add(w)
                if lang == 'fr' and "'" in w:
                    vocab[lang].add(w.split("'", 1)[1])

    # 1. Lexicon.lua + lemmas.json
    lem_path = os.path.join(CACHE, 'lemmas.json')
    if os.path.exists(lem_path):
        lem = json.load(open(lem_path, encoding='utf-8'))
        for lang in ('en', 'ru', 'fr'):
            for toks in lem[lang]:
                for form, lemma, _, _ in toks:
                    vocab[lang].add(form)
                    vocab[lang].add(lemma)

    # 2. wikt.json
    wikt_path = os.path.join(CACHE, 'wikt.json')
    if os.path.exists(wikt_path):
        wdata = json.load(open(wikt_path, encoding='utf-8'))
        for k, d in wdata['pairs'].items():
            a, b = k.split('_')
            for src, dst in d.items():
                add_text(a, src)
                add_text(b, dst)

    # 3. WordLens.lua basic & extra
    wl = open(os.path.join(ROOT, 'WordLens.lua'), encoding='utf-8').read()
    for name in ('basic', 'extra'):
        m = re.search(rf'local {name}=loadDict\(\[\[\n(.*?)\n\]\]\)', wl, re.S)
        if m:
            for line in m.group(1).splitlines():
                parts = line.split('\t')
                if len(parts) >= 3:
                    add_text('en', parts[0])
                    add_text('ru', parts[1])
                    add_text('fr', parts[2])

    return vocab


def rank_ipa(lang, ipa_raw, tags, pos):
    tags_set = set(tags or [])
    pen = 0
    if tags_set & BAD_IPA_TAGS:
        pen += 20
    if pos in ('character', 'letter', 'symbol', 'prefix', 'suffix', 'affix'):
        pen += 15
    # Prefer phonemic /.../ over narrow [...] for EN & FR
    if lang in ('en', 'fr'):
        if ipa_raw.startswith('/'):
            pen -= 3
        elif ipa_raw.startswith('['):
            pen += 2
    if lang == 'en' and (tags_set & GOOD_EN_TAGS):
        pen -= 2
    if lang == 'fr' and (tags_set & GOOD_FR_TAGS):
        pen -= 2
    # Avoid abbreviated/partial pronunciations like /-ə/ or /…/
    if ipa_raw.startswith('/-') or ipa_raw.endswith('-/') or '…' in ipa_raw:
        pen += 30
    return (pen, len(ipa_raw))


def clean_ipa(raw, allowed_chars):
    s = raw.strip()
    if (s.startswith('/') and s.endswith('/')) or (s.startswith('[') and s.endswith(']')):
        s = s[1:-1].strip()
    if not s or len(s) > 48:
        return None
    # Strip any character not in NotoSans-Regular (prevents missing-glyph boxes in WoW)
    s = ''.join(ch for ch in s if ord(ch) in allowed_chars)
    s = s.strip()
    return s if s else None


def extract_lang(lang, target_words, allowed_chars):
    t0 = time.time()
    best = {}  # word -> (score, ipa)
    proc = subprocess.Popen(['curl', '-sL', URLS[lang]], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    n = 0
    with gzip.GzipFile(fileobj=proc.stdout) as gz:
        for raw in gz:
            n += 1
            if b'"ipa"' not in raw:
                continue
            try:
                entry = json.loads(raw)
            except Exception:
                continue
            w = fold((entry.get('word') or '').strip())
            if not w or w not in target_words:
                continue
            pos = entry.get('pos', '')
            for snd in (entry.get('sounds') or []):
                ipa_raw = snd.get('ipa')
                if not ipa_raw:
                    continue
                cleaned = clean_ipa(ipa_raw, allowed_chars)
                if not cleaned:
                    continue
                sc = rank_ipa(lang, ipa_raw, snd.get('tags'), pos)
                cur = best.get(w)
                if cur is None or sc < cur[0]:
                    best[w] = (sc, cleaned)
    proc.wait()
    print(f'  ipa {lang}: {len(best)}/{len(target_words)} words from {n // 1000}k entries in {time.time() - t0:.0f}s', flush=True)
    return {k: v[1] for k, v in best.items()}


def main():
    t0 = time.time()
    os.makedirs(CACHE, exist_ok=True)
    allowed = font_cmap(os.path.join(ROOT, 'Fonts', 'NotoSans-Regular.ttf'))
    vocab = load_vocab()
    print(f'vocab targets: en={len(vocab["en"])}, ru={len(vocab["ru"])}, fr={len(vocab["fr"])}', flush=True)
    out = {}
    for lang in ('fr', 'ru', 'en'):
        out[lang] = extract_lang(lang, vocab[lang], allowed)
    path = os.path.join(CACHE, 'ipa.json')
    json.dump(out, open(path, 'w', encoding='utf-8'), ensure_ascii=False)
    print(f'Wrote {path} ({os.path.getsize(path) // 1024} KB) in {time.time() - t0:.0f}s')


if __name__ == '__main__':
    main()
