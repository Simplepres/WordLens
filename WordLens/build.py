import re,zlib,base64,cbor2
from pathlib import Path
root=Path(__import__('sys').argv[1])
def chunks(lang):
 s=(root/('ForeverRosettaStone_Data_'+lang)/'data.lua').read_text()
 for k,v in re.findall(lang+r'-(.*?)-\d+"\] = "([^"]+)',s):
  yield k,cbor2.loads(zlib.decompress(base64.b64decode(v)))

import json
def read(lang):
 d={}
 for k,x in chunks(lang):
  if k not in 'items spells areas npcs quests maps classes races creaturetypes globalstrings itemsubclasses factions talents'.split():continue
  if k=='quests':
   for i,t in zip(x[0],x[2]):
    if isinstance(t,bytes) and len(t)<700:
     d['objective',i]=' '.join(t.decode().split())
   for i,parts in zip(x[0],x[5]):
    if isinstance(parts,list):
     for n,part in enumerate(parts):
      if isinstance(part,dict) and isinstance(part.get(b'text'),bytes):
       d['goal',i,n]=' '.join(part[b'text'].decode().split())
  for i,t in zip(x[0],x[1]):
   if isinstance(t,bytes):
    v=' '.join(t.decode().split())
    if v and len(v)<120 and not any(c in v for c in '|%$'):d[k,i]=v
 return d
a,b,c=map(read,['enUS','ruRU','frFR'])
rows=sorted(set((v,b[i],c[i]) for i,v in a.items() if i in b and i in c and v and c[i] and not any(ch in v+b[i]+c[i] for ch in '|$%') and len({v,b[i],c[i]})>1 and re.search('[а-яА-Я]',b[i])))
with open('Lexicon.lua','w') as f:
 print('local _,L=...\nL.rows={',file=f)
 for row in rows:print(json.dumps('\t'.join(row),ensure_ascii=False)+',',file=f)
 print('}\nL.index={',file=f)
 for j in range(3):
  ix={}
  for n,row in enumerate(rows,1):
   key=re.sub('[A-ZА-ЯЁÀ-ÖØ-ÞŒ]',lambda m:m.group().lower(),row[j])
   ix.setdefault(key,[]).append(n)
  print('{',file=f)
  for key,ids in sorted(ix.items()):
   for n in ids:print(str(n)+',',end='',file=f)
  print('\n},',file=f)
 print('}',file=f)
print(len(rows))

