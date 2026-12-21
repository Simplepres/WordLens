#!/usr/bin/env python3
"""Build Forms.lua from Lexicon.lua: real lemmas and aligned word translations.

    tools/.venv/bin/python tools/build_forms.py

Step 1 (lemmas): every word form of the game's EN/RU/FR texts gets its dictionary form
from a real morphological analyser instead of suffix rules:
  EN, FR  spaCy (en_core_web_sm, fr_core_news_sm): reads the whole row, so it knows that
          "est" in "La cible est étourdie" is the verb être, not the noun "Est" (east)
  RU      pymorphy3 (OpenCorpora dictionary): волков -> волк, шла -> идти, людей -> человек
The lemma that the game's own sentences use most for a form wins. Forms whose usual
reading is a conjugated verb, while the lexicon has a different word spelled the same
("est" = East, "sont"), are marked with "!" so the addon tries the lemma first.

Step 2 (alignment): word translations learned from the 76k parallel rows with IBM Model 1
(EM) in both directions on lemmas, keeping a pair only when both directions agree. This
replaces the co-occurrence guesses of L.auto (maintenez -> "кланом", acquire -> "вместе").

Output: Forms.lua with
  L.forms[lang][form] = "lemma" | "!lemma"
  L.align[from][to][lemma] = "translation (dictionary form)"
  L.wikt[from][to][word] = "Wiktionary translation" (when tools/.cache/wikt.json exists)
  L.wiktGender[word] = "m" | "f" (French noun genders from Wiktionary)
  L.ipa[lang][word] = "IPA" (when tools/.cache/ipa.json exists)
"""
import json
import math
import os
import re
import sys
import time
from collections import Counter, defaultdict

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.join(REPO, 'WordLens')  # the addon folder
CACHE = os.path.join(REPO, 'tools', '.cache')
LANGS = ('en', 'ru', 'fr')


# --- Lexicon.lua -------------------------------------------------------------------------
def lua_unescape(s):
    out, i = [], 0
    while i < len(s):
        c = s[i]
        if c != '\\':
            out.append(c); i += 1; continue
        n = s[i + 1]
        if n.isdigit():
            j = i + 1
            while j < len(s) and j < i + 4 and s[j].isdigit():
                j += 1
            out.append(chr(int(s[i + 1:j]))); i = j; continue
        out.append({'n': '\n', 't': '\t', 'r': '\r', '\\': '\\', '"': '"', "'": "'"}.get(n, n))
        i += 2
    return ''.join(out)


def read_rows():
    text = open(os.path.join(ROOT, 'Lexicon.lua'), encoding='utf-8').read()
    body = text[text.index('L.rows={'):text.index('L.index={')]
    rows = []
    for m in re.finditer(r'^"((?:[^"\\]|\\.)*)",$', body, re.M):
        parts = lua_unescape(m.group(1)).split('\t')
        if len(parts) >= 3:
            rows.append(parts[:3])
    return rows


# Same fold as WordLens.lua (A-Z, Cyrillic and French accents only) plus ’ -> '.
UPPER = 'АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯÀÂÄÆÇÉÈÊËÎÏÔÖÙÛÜŸŒ'
LOWER = 'абвгдеёжзийклмнопрстуфхцчшщъыьэюяàâäæçéèêëîïôöùûüÿœ'
FOLD = str.maketrans(UPPER + 'ABCDEFGHIJKLMNOPQRSTUVWXYZ’', LOWER + 'abcdefghijklmnopqrstuvwxyz\'')


def fold(s):
    return s.translate(FOLD)


def clean(s):
    """Game text without markup, placeholders and numbers."""
    s = re.sub(r'\|c[0-9a-fA-F]{8}|\|cn[^:]+:|\|r', '', s)
    s = re.sub(r'\|H.*?\|h(.*?)\|h', r'\1', s)
    s = re.sub(r'\|[TA].*?\|[ta]|\|K.*?\|k', ' ', s)
    s = s.replace('|n', ' ').replace('||', '|')
    s = re.sub(r'\{[^}]*\}|<[^>]*>|\$\w+|%\d*\$?[sd]', ' ', s)
    s = s.replace('\u00a0', ' ').replace('\u202f', ' ')
    return s


WORD = re.compile(r"^[^\W\d_]+(?:['’\-][^\W\d_]+)*$")


# --- Step 1: lemmas ---------------------------------------------------------------------
def lemmatize_spacy(lang, texts):
    import spacy
    nlp = spacy.load({'en': 'en_core_web_sm', 'fr': 'fr_core_news_sm'}[lang], disable=['ner', 'parser'])
    out = []
    for doc in nlp.pipe(texts, batch_size=512):
        toks = []
        for t in doc:
            if not WORD.match(t.text):
                continue
            fin = 'Fin' in t.morph.get('VerbForm')
            toks.append((fold(t.text), fold(t.lemma_), t.pos_, fin))
        out.append(toks)
    return out


def lemmatize_ru(texts):
    import pymorphy3
    morph = pymorphy3.MorphAnalyzer()
    memo = {}
    out = []
    for text in texts:
        toks = []
        for w in re.findall(r"[^\W\d_]+(?:-[^\W\d_]+)*", text):
            f = fold(w)
            if f not in memo:
                p = morph.parse(f)[0]
                memo[f] = (p.normal_form, str(p.tag.POS or ''), 'VERB' in str(p.tag.POS or ''))
            lemma, pos, fin = memo[f]
            toks.append((f, lemma, pos, fin))
        out.append(toks)
    return out


def lemmatize_all(rows):
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, 'lemmas.json')
    if os.path.exists(path) and os.path.getmtime(path) > os.path.getmtime(os.path.join(ROOT, 'Lexicon.lua')):
        return json.load(open(path, encoding='utf-8'))
    result = {}
    for i, lang in enumerate(LANGS):
        t0 = time.time()
        texts = [clean(r[i]) for r in rows]
        result[lang] = lemmatize_ru(texts) if lang == 'ru' else lemmatize_spacy(lang, texts)
        print(f'  lemmas {lang}: {time.time() - t0:.0f}s', flush=True)
    json.dump(result, open(path, 'w', encoding='utf-8'), ensure_ascii=False)
    return result


# --- Step 2: IBM Model 1 ----------------------------------------------------------------
STOP = {
    'en': set('a an the of to in on at by for with from and or but is are was were be been it its this that these those as into than then'.split()),
    'ru': set('и в во на с со к ко по о об от до из за для у не же ли бы а но или что это как то так'.split()),
    'fr': set("le la les l' un une des du de d' au aux à et ou en dans sur par pour avec ce cet cette ces se sa son ses qui que qu' ne pas".split()),
}


def content(toks, lang):
    return [lem for _, lem, pos, _ in toks if lem not in STOP[lang] and pos not in ('PUNCT', 'NUM', 'DET', 'ADP', 'CCONJ', 'PRON', 'PREP', 'CONJ', 'PRCL', 'NPRO') and len(lem) > 1]


def ibm1(pairs, iters=8):
    """p(t|s) for pairs of (source tokens, target tokens); NULL absorbs unaligned words."""
    t = defaultdict(dict)
    for src, tgt in pairs:
        for s in src + ['<null>']:
            ts = t[s]
            for w in tgt:
                ts[w] = 1.0
    for it in range(iters):
        count = defaultdict(lambda: defaultdict(float))
        total = defaultdict(float)
        for src, tgt in pairs:
            ss = src + ['<null>']
            for w in tgt:
                ps = [t[s].get(w, 1e-6) for s in ss]
                z = sum(ps)
                for s, p in zip(ss, ps):
                    c = p / z
                    count[s][w] += c
                    total[s] += c
        t = defaultdict(dict)
        for s, ws in count.items():
            tot = total[s]
            t[s] = {w: c / tot for w, c in ws.items() if c / tot > 1e-4}
    return t


def best_pairs(fwd, bwd, cooc, keep):
    out = {}
    for s, ws in fwd.items():
        if s == '<null>':
            continue
        best, best_score = None, 0.0
        for w, p in ws.items():
            if w == '<null>':
                continue
            score = math.sqrt(p * bwd.get(w, {}).get(s, 0.0))
            if score > best_score:
                best, best_score = w, score
        if best and best_score >= keep and cooc[s, best] >= 2:
            out[s] = best
    return out


def align(lem, a, b, keep):
    """Word translations a->b and b->a: both IBM 1 directions must agree."""
    pairs, cooc = [], Counter()
    for ta, tb in zip(lem[a], lem[b]):
        sa, sb = content(ta, a), content(tb, b)
        if not sa or not sb or len(sa) > 20 or len(sb) > 20:
            continue
        pairs.append((sa, sb))
        for x in set(sa):
            for y in set(sb):
                cooc[x, y] += 1
    fwd = ibm1(pairs)
    bwd = ibm1([(y, x) for x, y in pairs])
    rcooc = Counter({(y, x): n for (x, y), n in cooc.items()})
    return best_pairs(fwd, bwd, cooc, keep), best_pairs(bwd, fwd, rcooc, keep)


# --- Output -------------------------------------------------------------------------------
def lua_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n') + '"'


def main():
    t0 = time.time()
    rows = read_rows()
    print(f'rows: {len(rows)}', flush=True)
    lem = lemmatize_all(rows)

    print('aligning...', flush=True)
    keep = float(os.environ.get('ALIGN_KEEP', '0.3'))
    aligned = {}
    for a, b in (('en', 'ru'), ('en', 'fr'), ('ru', 'fr')):
        t1 = time.time()
        aligned[a, b], aligned[b, a] = align(lem, a, b, keep)
        print(f'  {a}<->{b}: {len(aligned[a, b])}/{len(aligned[b, a])} words, {time.time() - t1:.0f}s', flush=True)

    wikt_path = os.path.join(CACHE, 'wikt.json')
    wikt_pairs = {}
    wikt_gender = {}
    if os.path.exists(wikt_path):
        wdata = json.load(open(wikt_path, encoding='utf-8'))
        for a in LANGS:
            for b in LANGS:
                if a != b:
                    wikt_pairs[a, b] = wdata['pairs'].get(f'{a}_{b}', {})
        wikt_gender = wdata.get('fr_gender', {})
        print(f'loaded wikt.json: {", ".join(f"{a}->{b}:{len(wikt_pairs[a,b])}" for a in LANGS for b in LANGS if a!=b)}, fr_gender:{len(wikt_gender)}', flush=True)

    # Words the addon can resolve: single-word lexicon entries, Wiktionary, and aligned lemmas.
    single = {l: set() for l in LANGS}
    curated_ru = set()
    for r in rows:
        for i, l in enumerate(LANGS):
            f = fold(r[i].strip())
            if f and ' ' not in f:
                single[l].add(f)
    wl = open(os.path.join(ROOT, 'WordLens.lua'), encoding='utf-8').read()
    for name in ('basic', 'extra'):
        m = re.search(r'local %s=loadDict\(\[\[\n(.*?)\n\]\]\)' % name, wl, re.S)
        if m:
            for line in m.group(1).splitlines():
                parts = line.split('\t')
                for i, l in enumerate(LANGS):
                    k = fold(parts[i])
                    single[l].add(k)
                    if l == 'ru' and ' ' not in k:
                        curated_ru.add(k)
    resolvable = {
        l: single[l]
        | {s for (a, _), d in aligned.items() if a == l for s in d}
        | {s for (a, _), d in wikt_pairs.items() if a == l for s in d}
        for l in LANGS
    }

    forms = {}
    for l in LANGS:
        seen = defaultdict(Counter)
        verbish = defaultdict(Counter)
        for toks in lem[l]:
            for form, lemma, pos, fin in toks:
                seen[form][lemma] += 1
                if fin and pos in ('VERB', 'AUX'):
                    verbish[form][lemma] += 1
        table = {}
        for form, lemmas in seen.items():
            lemma, n = lemmas.most_common(1)[0]
            if lemma == form or lemma not in resolvable[l]:
                continue
            total = sum(lemmas.values())
            # a conjugated verb most of the time, while the lexicon has another word spelled
            # the same way ("est" = East): try the lemma before the exact entry
            v = verbish[form][lemma]
            strong = l != 'ru' and form in single[l] and total >= 3 and v / total >= 0.75
            table[form] = ('!' if strong else '') + lemma
        # Expand inflected Russian forms for curated basic/extra lemmas (e.g. шла -> идти)
        if l == 'ru':
            import pymorphy3
            morph = pymorphy3.MorphAnalyzer()
            for w in sorted(curated_ru):
                if w not in resolvable['ru']:
                    continue
                p = morph.parse(w)[0]
                if p.normal_form != w:
                    continue
                for f_inf in p.lexeme:
                    fw = fold(f_inf.word)
                    if fw != w and fw not in table and fw not in single['ru']:
                        table[fw] = w
        forms[l] = table
        print(f'  forms {l}: {len(table)} ({sum(1 for v in table.values() if v[0] == "!")} preferred)', flush=True)

    path = os.path.join(ROOT, 'Forms.lua')
    with open(path, 'w', encoding='utf-8') as f:
        f.write('-- Generated by tools/build_forms.py from Lexicon.lua. Do not edit.\n')
        f.write('-- L.forms[lang][form] = lemma ("!" = try the lemma first); L.align[from][to][lemma] = word.\n')
        f.write('local _,L=...\nL.forms={\n')
        for l in LANGS:
            f.write('{\n')
            for k in sorted(forms[l]):
                f.write(f'[{lua_str(k)}]={lua_str(forms[l][k])},\n')
            f.write('},\n')
        f.write('}\nL.align={\n')
        for a in LANGS:
            f.write('{\n')
            for b in LANGS:
                d = aligned.get((a, b), {})
                f.write('{\n')
                for k in sorted(d):
                    f.write(f'[{lua_str(k)}]={lua_str(d[k])},\n')
                f.write('},\n')
            f.write('},\n')
        f.write('}\nL.wikt={\n')
        for a in LANGS:
            f.write('{\n')
            for b in LANGS:
                d = wikt_pairs.get((a, b), {})
                f.write('{\n')
                for k in sorted(d):
                    f.write(f'[{lua_str(k)}]={lua_str(d[k])},\n')
                f.write('},\n')
            f.write('},\n')
        f.write('}\nL.wiktGender={\n')
        for k in sorted(wikt_gender):
            f.write(f'[{lua_str(k)}]={lua_str(wikt_gender[k])},\n')
        f.write('}\n')
        ipa_path = os.path.join(CACHE, 'ipa.json')
        ipa_data = json.load(open(ipa_path, encoding='utf-8')) if os.path.exists(ipa_path) else {}
        f.write('L.ipa={\n')
        for l in LANGS:
            d = ipa_data.get(l, {})
            f.write('{\n')
            for k in sorted(d):
                f.write(f'[{lua_str(k)}]={lua_str(d[k])},\n')
            f.write('},\n')
        f.write('}\n')
    print(f'wrote {path} ({os.path.getsize(path) // 1024} KB) in {time.time() - t0:.0f}s')


if __name__ == '__main__':
    main()
