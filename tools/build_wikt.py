#!/usr/bin/env python3
"""Stream Kaikki.org English Wiktionary JSONL (CC-BY-SA) and extract clean EN/RU/FR
bilingual dictionaries + French noun genders into tools/.cache/wikt.json.

    tools/.venv/bin/python tools/build_wikt.py

Streams directly over HTTP+gzip without saving the ~534 MB archive to disk.
"""
import gzip
import json
import os
import re
import subprocess
import sys
import time
from collections import defaultdict

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.join(REPO, 'WordLens')  # the addon folder
CACHE = os.path.join(REPO, 'tools', '.cache')
URL = 'https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl.gz'

UPPER = 'АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯÀÂÄÆÇÉÈÊËÎÏÔÖÙÛÜŸŒ'
LOWER = 'абвгдеёжзийклмнопрстуфхцчшщъыьэюяàâäæçéèêëîïôöùûüÿœ'
FOLD = str.maketrans(UPPER + 'ABCDEFGHIJKLMNOPQRSTUVWXYZ’', LOWER + 'abcdefghijklmnopqrstuvwxyz\'')

BAD_TAGS = {
    'archaic', 'obsolete', 'dated', 'slang', 'vulgar', 'offensive', 'derogatory',
    'dialectal', 'rare', 'poetic', 'humorous', 'colloquial', 'informal', 'nonstandard',
    'proscribed', 'regional', 'Switzerland', 'Belgium', 'Quebec', 'Canada', 'Louisiana',
    'Louisiana-French', 'Acadia', 'Belgium-French', 'Swiss', 'historical', 'jocular',
    'pejorative', 'euphemistic', 'childish', 'literary', 'formal',
}
KEEP_POS = {'noun', 'verb', 'adj', 'adv', 'prep', 'conj', 'pron', 'det', 'intj', 'num', 'article', 'particle'}

# Only keep characters present in our bundled Geist font + basic punctuation
CLEAN_EN = re.compile(r"^[A-Za-z][A-Za-z '\-]{0,28}$")
CLEAN_FR = re.compile(r"^[A-Za-zÀ-ÿœŒ][A-Za-zÀ-ÿœŒ '\-]{0,30}$")
CLEAN_RU = re.compile(r"^[А-Яа-яЁё][А-Яа-яЁё \-]{0,30}$")


def fold(s):
    return s.translate(FOLD)


def clean_ru(s):
    # Strip combining acute/grave stress marks used in Russian Wiktionary
    s = s.replace('\u0301', '').replace('\u0300', '').strip()
    return s


def load_corpus_words():
    """All folded forms & lemmas from Lexicon.lua (via cached lemmas.json if present)."""
    words = {'en': set(), 'ru': set(), 'fr': set()}
    lem_path = os.path.join(CACHE, 'lemmas.json')
    if os.path.exists(lem_path):
        lem = json.load(open(lem_path, encoding='utf-8'))
        for lang in ('en', 'ru', 'fr'):
            for toks in lem[lang]:
                for form, lemma, _, _ in toks:
                    words[lang].add(form)
                    words[lang].add(lemma)
    return words


def rank_tr(tr, idx):
    """Lower score = cleaner, more standard translation (preserves Wiktionary's primary-first order)."""
    tags = set(tr.get('tags') or [])
    pen = 0
    if tags & BAD_TAGS:
        pen += 10
    if 'plural' in tags:
        pen += 3
    w = tr.get('word', '').strip()
    if ' ' in w:
        pen += 2
    return (pen, idx)


def extract_gender(tr):
    tags = set(tr.get('tags') or [])
    m = 'masculine' in tags
    f = 'feminine' in tags
    if m and not f:
        return 'm'
    if f and not m:
        return 'f'
    return None


def main():
    t0 = time.time()
    os.makedirs(CACHE, exist_ok=True)
    corpus = load_corpus_words()
    print(f'corpus words: en={len(corpus["en"])}, ru={len(corpus["ru"])}, fr={len(corpus["fr"])}', flush=True)

    # Best translation per (src_lang, dst_lang, src_word) -> (score, dst_word)
    best = {
        ('en', 'ru'): {},
        ('en', 'fr'): {},
        ('ru', 'en'): {},
        ('ru', 'fr'): {},
        ('fr', 'en'): {},
        ('fr', 'ru'): {},
    }
    fr_gender = {}
    fr_gender_votes = defaultdict(lambda: [0, 0])  # [m, f]

    def put(pair, src, dst, score):
        d = best[pair]
        cur = d.get(src)
        if cur is None or score < cur[0]:
            d[src] = (score, dst)

    proc = subprocess.Popen(
        ['curl', '-sL', URL],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    n_lines = 0
    n_used = 0
    with gzip.GzipFile(fileobj=proc.stdout) as gz:
        for raw in gz:
            n_lines += 1
            if n_lines % 200000 == 0:
                print(f'  scanned {n_lines // 1000}k entries ({n_used} kept) in {time.time() - t0:.0f}s', flush=True)
            if b'"translations"' not in raw:
                continue
            try:
                entry = json.loads(raw)
            except Exception:
                continue
            pos = entry.get('pos', '')
            if pos not in KEEP_POS:
                continue
            en_raw = (entry.get('word') or '').strip()
            if not CLEAN_EN.match(en_raw) or ' ' in en_raw:
                continue
            en = fold(en_raw)
            trs = list(entry.get('translations') or [])
            for si, s_obj in enumerate(entry.get('senses') or []):
                for t in (s_obj.get('translations') or []):
                    if not t.get('sense'):
                        t = dict(t, sense=f'__s{si}')
                    trs.append(t)
            if not trs:
                continue

            # Richness = how many distinct languages translate this English entry (proxy for commonness)
            n_langs = len({t.get('lang_code') for t in trs if t.get('lang_code')})
            in_corpus_en = en in corpus['en']

            # Group fr & ru translations by sense, also track how many languages translate each sense
            by_sense = defaultdict(lambda: {'fr': [], 'ru': [], 'langs': set()})
            for ti, t in enumerate(trs):
                lc = t.get('lang_code')
                if not lc:
                    continue
                sense = t.get('sense') or ''
                by_sense[sense]['langs'].add(lc)
                if lc not in ('fr', 'ru'):
                    continue
                w = (t.get('word') or '').strip()
                if not w:
                    continue
                if lc == 'ru':
                    w = clean_ru(w)
                    if not CLEAN_RU.match(w):
                        continue
                else:
                    if not CLEAN_FR.match(w):
                        continue
                by_sense[sense][lc].append((rank_tr(t, ti), w, t))

            # Skip obscure entries that aren't in corpus and aren't widely translated
            any_corpus = in_corpus_en
            if not any_corpus:
                for grp in by_sense.values():
                    for _, w, _ in grp['fr']:
                        if fold(w) in corpus['fr']:
                            any_corpus = True; break
                    if any_corpus:
                        break
                    for _, w, _ in grp['ru']:
                        if fold(w) in corpus['ru']:
                            any_corpus = True; break
                    if any_corpus:
                        break
            if not any_corpus and n_langs < 12:
                continue

            n_used += 1
            pos_pen = 0 if pos in ('noun', 'verb', 'adj', 'adv', 'prep', 'conj', 'pron') else 2

            # Sort senses by how many languages translate that sense (most central meaning first!)
            ordered_senses = sorted(by_sense.values(), key=lambda g: -len(g['langs']))
            for sense_idx, grp in enumerate(ordered_senses):
                sense_langs = len(grp['langs'])
                grp['fr'].sort(key=lambda x: x[0])
                grp['ru'].sort(key=lambda x: x[0])

                # Record French noun genders
                if pos == 'noun':
                    for (pen, _), fw, tobj in grp['fr']:
                        if ' ' not in fw and pen < 10:
                            g = extract_gender(tobj)
                            if g:
                                fr_gender_votes[fold(fw)][0 if g == 'm' else 1] += 1

                fr_top = grp['fr'][0] if grp['fr'] else None
                ru_top = grp['ru'][0] if grp['ru'] else None
                rich = -sense_langs

                # EN -> RU and RU -> EN
                if ru_top and (in_corpus_en or n_langs >= 12 or fold(ru_top[1]) in corpus['ru']):
                    rpen, rw, _ = ru_top
                    sc = (rpen[0] + pos_pen, rich, sense_idx, rpen[1])
                    if in_corpus_en or n_langs >= 12:
                        put(('en', 'ru'), en, rw, sc)
                    if ' ' not in rw:
                        rk = fold(rw)
                        if rk in corpus['ru'] or n_langs >= 12:
                            put(('ru', 'en'), rk, en_raw, (rpen[0] + pos_pen, rich, sense_idx, len(en_raw)))

                # EN -> FR and FR -> EN
                if fr_top and (in_corpus_en or n_langs >= 12 or fold(fr_top[1]) in corpus['fr']):
                    fpen, fw, _ = fr_top
                    sc = (fpen[0] + pos_pen, rich, sense_idx, fpen[1])
                    if in_corpus_en or n_langs >= 12:
                        put(('en', 'fr'), en, fw, sc)
                    if ' ' not in fw:
                        fk = fold(fw)
                        if fk in corpus['fr'] or n_langs >= 12:
                            put(('fr', 'en'), fk, en_raw, (fpen[0] + pos_pen, rich, sense_idx, len(en_raw)))

                # FR <-> RU via shared English sense!
                if fr_top and ru_top:
                    fpen, fw, _ = fr_top
                    rpen, rw, _ = ru_top
                    sc = (fpen[0] + rpen[0] + pos_pen, rich, sense_idx, len(fw) + len(rw))
                    if ' ' not in fw:
                        fk = fold(fw)
                        if fk in corpus['fr'] or n_langs >= 12:
                            put(('fr', 'ru'), fk, rw, sc)
                    if ' ' not in rw:
                        rk = fold(rw)
                        if rk in corpus['ru'] or n_langs >= 12:
                            put(('ru', 'fr'), rk, fw, sc)

    proc.wait()

    for fw, (m_v, f_v) in fr_gender_votes.items():
        if m_v > f_v * 2:
            fr_gender[fw] = 'm'
        elif f_v > m_v * 2:
            fr_gender[fw] = 'f'

    out = {
        'pairs': {f'{a}_{b}': {k: v[1] for k, v in d.items()} for (a, b), d in best.items()},
        'fr_gender': fr_gender,
    }
    out_path = os.path.join(CACHE, 'wikt.json')
    json.dump(out, open(out_path, 'w', encoding='utf-8'), ensure_ascii=False)
    print(f'Done in {time.time() - t0:.0f}s! Scanned {n_lines} entries, used {n_used}.')
    for k, d in out['pairs'].items():
        print(f'  wikt {k}: {len(d)} words')
    print(f'  wikt fr_gender: {len(fr_gender)} nouns')
    print(f'Wrote {out_path} ({os.path.getsize(out_path) // 1024} KB)')


if __name__ == '__main__':
    main()
