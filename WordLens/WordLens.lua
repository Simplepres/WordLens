-- WordLens: hold a key, point at text, see the word highlighted with its translation,
-- other meanings and examples from the game. Save words, review them as cards or a test.
local _,L=...
local db
local langs={'EN','RU','FR'}
local langNames={'английский','русский','французский'}
local locale=({ruRU=2,frFR=3})[GetLocale()] or 1
local keys={IsAltKeyDown,IsControlKeyDown,IsShiftKeyDown}
local keyNames={'Alt','Ctrl','Shift'}
-- Bundled Geist (OFL): the client's own font file lacks some of the characters shown
-- (·, —, accents, Cyrillic in some clients) and a font file never falls back to another.
local FONT='Interface\\AddOns\\WordLens\\Fonts\\Geist-Regular.ttf'
local FONT_MEDIUM='Interface\\AddOns\\WordLens\\Fonts\\Geist-Medium.ttf'
-- Fonts are loaded during the loading screen, not on the first hover (where the first
-- card would be measured before its font is ready and redraw a moment later).
do
 local warm=CreateFrame('Frame',nil,UIParent); warm:SetSize(1,1); warm:SetPoint('TOPLEFT',-100,100); warm:SetAlpha(0)
 for _,file in ipairs({FONT,FONT_MEDIUM}) do
  for _,size in ipairs({11,12,13,17,19,24}) do
   local t=warm:CreateFontString(nil,'OVERLAY'); t:SetFont(file,size,''); t:SetText('Aa Яя Éé 0'); t:SetPoint('TOPLEFT')
  end
 end
end

-- Text helpers ----------------------------------------------------------------------
local accents={}
local upper='АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯÀÂÄÆÇÉÈÊËÎÏÔÖÙÛÜŸŒ'
local lower='абвгдеёжзийклмнопрстуфхцчшщъыьэюяàâäæçéèêëîïôöùûüÿœ'
for i=1,#upper,2 do accents[upper:sub(i,i+1)]=lower:sub(i,i+1) end
-- Same fold as tools/build_examples.py and the sort order of L.index.
local function fold(s)
 return (s:gsub('[A-Z]',string.lower):gsub('[\194-\223][\128-\191]',accents))
end
local function split(s) return {strsplit('\t',s)} end
local function field(row,lang) return split(row)[lang] end
-- Game text without its escape codes: colours, |n line breaks, icons, links, ||.
local function plain(s)
 return (s:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''):gsub('|n','\n'):gsub('|T.-|t',''):gsub('|A.-|a',''):gsub('|H.-|h(.-)|h','%1'):gsub('|K.-|k','?'):gsub('||','|'))
end

-- A few everyday words the game data lacks or translates oddly.
local basic={}
for line in ([[
Damage	Урон	Dégâts
Armor	Броня	Armure
Strength	Сила	Force
Agility	Ловкость	Agilité
Intellect	Интеллект	Intelligence
Stamina	Выносливость	Endurance
Spirit	Дух	Esprit
Requires Level	Требуется уровень	Niveau requis
Sell Price	Цена продажи	Prix de vente
Binds when equipped	Становится персональным при надевании	Lié quand équipé
Binds when picked up	Становится персональным при поднятии	Lié quand ramassé
Accept	Принять	Accepter
Decline	Отклонить	Refuser
Quest Log	Журнал заданий	Journal des quêtes
Sword	Меч	Épée
Kill	Убить	Tuer
Slain	Убито	Tué
Bring	Принести	Apporter
Collect	Собрать	Ramasser
Find	Найти	Trouver
Return	Вернуться	Retourner
Speak	Говорить	Parler
Talk	Поговорить	Discuter
Deliver	Доставить	Livrer
Defeat	Победить	Vaincre
Gather	Собирать	Récolter
Travel	Путешествовать	Voyager
Report	Доложить	Faire un rapport
Destroy	Уничтожить	Détruire
Search	Искать	Chercher
Protect	Защищать	Protéger
Recover	Вернуть	Récupérer
Boar	Кабан	Sanglier
Wild	Дикий	Sauvage
Forest	Лес	Forêt
North	Север	Nord
South	Юг	Sud
West	Запад	Ouest
East	Восток	Est
Near	Рядом с	Près de
Behind	Позади	Derrière
Between	Между	Entre
With	С	Avec
From	Из	De
Meat	Мясо	Viande
Hide	Шкура	Peau
Reward	Награда	Récompense
Help	Помощь	Aide
Wolf	Волк	Loup
Chest	Грудь	Torse
Head	Голова	Tête
Health	Здоровье	Vie
Level	Уровень	Niveau
Backpack	Рюкзак	Sac à dos
]]):gmatch('[^\n]+') do
 for lang,s in ipairs(split(line)) do basic[lang]=basic[lang] or {}; basic[lang][fold(s)]=line end
end
-- Extra meanings for frequent EN words (shown before the ones found in the data).
local extraRU={boar='вепрь',bring='доставить',collect='собирать',find='отыскать',kill='убивать',['return']='вернуть',hide='прятаться',chest='сундук',damage='повреждение',slain='убит'}

-- Exact lookup: row and its position in L.index[lang] (for neighbouring meanings).
local function lookup(s,lang)
 local k=fold(s)
 if basic[lang] and basic[lang][k] then return basic[lang][k] end
 local ix=L.index[lang]
 local lo,hi=1,#ix
 while lo<=hi do
  local m=math.floor((lo+hi)/2)
  local row=L.rows[ix[m]]
  local v=fold(field(row,lang))
  if v==k then
   -- several entries with the same text: the sense the game's own texts use most
   local to=db and db.target
   local id=to and L.prefer and L.prefer[lang] and L.prefer[lang][to] and L.prefer[lang][to][k]
   if id then return L.rows[id],m end
   return row,m
  elseif v<k then lo=m+1 else hi=m-1 end
 end
end
-- Dictionary forms to try for an inflected word: wolves → wolf, killed → kill,
-- волков → волк, loups → loup. Order: most likely first; the exact form is tried before.
local endings={
 {'ies','y'},{'ves','f'},{'ves','fe'},{'es',''},{'s',''},{"'s",''},{'ied','y'},{'ed',''},{'ed','e'},{'ing',''},{'ing','e'},{'er',''},{'est',''},
 {'ами',''},{'ями','ь'},{'ями','я'},{'ого',''},{'его',''},{'ому',''},{'ему',''},{'ыми',''},{'ими',''},{'ах',''},{'ях','ь'},{'ях','я'},
 {'ов',''},{'ев','ь'},{'ей','ь'},{'ей','я'},{'ой','а'},{'ою','а'},{'ом',''},{'ем','ь'},{'ам',''},{'ям','ь'},{'ую','ая'},{'ый',''},{'ий',''},{'ая',''},{'ое',''},{'ые',''},{'ие',''},
 {'ы',''},{'ы','а'},{'и','ь'},{'и','а'},{'и','я'},{'у',''},{'у','а'},{'ю','ь'},{'ю','я'},{'е','а'},{'е',''},{'а',''},{'я','ь'},
 {'aux','al'},{'eaux','eau'},{'x',''},{'es','e'},
}
local function stems(word)
 local out={}
 for _,e in ipairs(endings) do
  local tail=e[1]
  if #word>#tail+2 and word:sub(-#tail)==tail then out[#out+1]=word:sub(1,-#tail-1)..e[2] end
 end
 return out
end
-- Ordinary words (Examples.lua, L.auto): learned from the 76k parallel rows. A row is built
-- on the fly and marked with a 4th field "~" so the card can say where it comes from.
local function autoRow(word,lang)
 local to=db and db.target
 local table_=to and L.auto and L.auto[lang] and L.auto[lang][to]
 if not table_ then return end
 local key=fold(word)
 local t=table_[key]
 if not t then
  for _,form in ipairs(stems(key)) do t=table_[form]; if t then key=form break end end
 end
 if not t then return end
 local fields={'','',''}
 fields[lang]=word; fields[to]=t
 for other=1,3 do
  if other~=lang and other~=to then fields[other]=L.auto[lang][other] and L.auto[lang][other][key] or '' end
 end
 return table.concat(fields,'\t')..'\t~'
end
local function lookupWord(word,lang)
 local to=db and db.target
 local learned=to and L.auto and L.auto[lang] and L.auto[lang][to]
 local function exact(form)
  local row,pos=lookup(form,lang)
  -- a direct entry that means something else in game texts ("Seal" the animal, while
  -- spells say "Печать"): the learned sense wins, the entry stays among "also"
  if row and pos and learned and learned[fold(form)] then return autoRow(form,lang),pos end
  return row,pos
 end
 local row,pos=exact(word)
 if row then return row,pos end
 for _,form in ipairs(stems(fold(word))) do
  row,pos=exact(form)
  if row then return row,pos end
 end
 return autoRow(word,lang)
end

local function sourceLang() return db.source==0 and locale or db.source end
-- Whole text (an item, a mob, a button) or its label before ":" / around a number.
local function translate(s)
 if type(s)~='string' or issecretvalue and issecretvalue(s) then return end
 s=plain(s):gsub('[ \t\r\n]+',' '):match('^ *(.-) *$')
 if s=='' or #s>500 then return end
 local lang=sourceLang()
 s=s:gsub('^%[%d+%+?%] *',''):gsub('^%d+/%d+ *',''):gsub(' *[:%-]? *%d+/%d+$','')
 s=s:gsub('^%[(.+)%]$','%1') -- [Item Link]
 local row
 if s:find(' ') then row=lookup(s,lang) else row=lookupWord(s,lang) end
 if row then return row,lang end
 local label=s:match('^([^:]+):') or s:match('^%+?[%d.,]+ +(.+)$') or s:match('^(.+) +%d+$')
 if label then row=lookup(label,lang); if row then return row,lang end end
 if lang==3 then
  -- l'épée, d'or, qu'un: drop the elided word; le/la/les/un/une/des/du/au/aux before a noun
  s=s:gsub('’',"'")
  local rest=s:match("^[%a][%a]?'(.+)$") or s:match("^[Qq]u'(.+)$")
  if rest then row=lookup(rest,lang) or (not rest:find(' ') and lookupWord(rest,lang)); if row then return row,lang end end
  local art,noun=s:match('^(%S+) +(.+)$')
  if noun then
   local ARTICLES={le=1,la=1,les=1,un=1,une=1,des=1,du=1,au=1,aux=1}
   if ARTICLES[fold(art)] then row=lookup(noun,lang) or (not noun:find(' ') and lookupWord(noun,lang)); if row then return row,lang end end
  end
 end
 if not s:find(' ') then row=lookupWord(s,lang); if row then return row,lang end end
end
L.translate=translate

-- Other meanings: rows next to the match in the sorted index with the same source text.
local function variants(pair)
 local w=split(pair.row)
 local key=fold(w[pair.from])
 local _,m=lookup(w[pair.from],pair.from)
 local seen={[fold(w[pair.to])]=true}
 local out={}
 local function add(v)
  if v and v~='' and not seen[fold(v)] and #out<3 and #v<62 then out[#out+1]=v; seen[fold(v)]=true end
 end
 if pair.from==1 and pair.to==2 then add(extraRU[key]) end
 if m then
  local ix=L.index[pair.from]
  add(split(L.rows[ix[m]])[pair.to])
  for _,step in ipairs({1,-1}) do
   for i=m+step,m+step*12,step do
    if not ix[i] then break end
    local v=split(L.rows[ix[i]])
    if fold(v[pair.from])~=key then break end
    add(v[pair.to])
   end
  end
 end
 return out
end
-- Usage examples from the game (Examples.lua, built by tools/build_examples.py).
local function examples(pair)
 local list=L.examples and L.examples[pair.from]
 local ids=list and list[fold(field(pair.row,pair.from))]
 local out={}
 if not ids then return out end
 for id in ids:gmatch('%d+') do
  local v=split(L.rows[tonumber(id)])
  if v[pair.from]~='' and v[pair.to]~='' then out[#out+1]={v[pair.from],v[pair.to]} end
 end
 return out
end
-- French nouns: article, gender and plural ------------------------------------------
-- Gender comes from Examples.lua (L.gender, read from the game's French texts).
local GENDER_COLOR={m='|cff8ab8ff',f='|cfff59ab8'} -- masculine blue, feminine rose (soft, not neon)
local GENDER_NAME={m='м. р.',f='ж. р.'}
local function french(word)
 if not word or word=='' or word:find(' ') then return end
 local key=fold(word)
 word=key -- with an article a noun is written in lower case: le loup, l'épée
 local raw=L.gender and L.gender[key]
 local vowel=key:find('^[aeiouy\195\197]')~=nil
 if not raw then if vowel or key:sub(1,1)=='h' then return {article="l'"} end return end
 local g=raw:lower()
 local elide=vowel or (key:sub(1,1)=='h' and raw==g) -- aspirated h (M/F) keeps le/la
 local plural
 if key:find('[sxz]$') then plural=word
 elseif key:find('al$') then plural=word:sub(1,-3)..'aux'
 elseif key:find('eau$') or key:find('au$') or key:find('eu$') then plural=word..'x'
 else plural=word..'s' end
 return {article=elide and "l'" or (g=='m' and 'le' or 'la'),gender=g,indefinite=g=='m' and 'un' or 'une',plural=plural}
end
-- "loup" -> "le loup", "épée" -> "l'épée"; color=true paints the article by gender.
local function withArticle(word,lang,color)
 if lang~=3 then return word end
 local f=french(word)
 if not f then return word end
 word=fold(word)
 local art=f.article
 if color and f.gender then art=GENDER_COLOR[f.gender]..art..'|r' end
 if f.article=="l'" then return art..word end
 return art..' '..word
end
local function grammar(word,lang)
 if lang~=3 then return end
 local f=french(word)
 if not f or not f.gender then return end
 word=fold(word)
 return GENDER_COLOR[f.gender]..GENDER_NAME[f.gender]..'|r · '..f.indefinite..' '..word..' · мн.: les '..f.plural
end
L.french,L.withArticle=french,withArticle
L.lookupWord,L.variants,L.examples_for,L.fold=lookupWord,variants,examples,fold

-- Look ------------------------------------------------------------------------------
-- WordLens's own style, after the Blans app: warm neutral greys, one violet accent only
-- for what is selected or active, Geist type, thin 1 px lines, rounded corners (radius 12
-- for panels, 7 for controls), a soft shadow, generous spacing (4/8/12/16/24).
local MEDIA='Interface\\AddOns\\WordLens\\Media\\'
local C={
 panel={.110,.106,.102,.97},   -- warm graphite
 raised={.155,.150,.145,1},    -- controls
 hover={.195,.190,.183,1},
 line={1,1,1,.09},
 text={.93,.925,.918},          -- primary
 sub={.66,.635,.62},            -- secondary
 faint={.47,.44,.42},
 accent={.545,.486,.965},       -- violet
 accentText={.75,.71,1},
 good={.40,.84,.56}, bad={.97,.45,.45},
}
L.C=C
local function fontString(f,size,color,justify,medium)
 local t=f:CreateFontString(nil,'OVERLAY')
 t:SetFont(medium and FONT_MEDIUM or FONT,size,'')
 t:SetShadowOffset(0,-1); t:SetShadowColor(0,0,0,.6)
 t:SetJustifyH(justify or 'LEFT')
 local c=color or C.text
 t:SetTextColor(c[1],c[2],c[3])
 return t
end
-- Nine-slice from one square texture: corners keep their size, edges and centre stretch.
local function nineSlice(f,file,size,corner,outset,layer,sub)
 local set={}
 local k=corner/size
 local cells={ -- point, x, y, left, right, top, bottom of the texture
  {'TOPLEFT',-1,1,0,k,0,k},{'TOPRIGHT',1,1,1-k,1,0,k},{'BOTTOMLEFT',-1,-1,0,k,1-k,1},{'BOTTOMRIGHT',1,-1,1-k,1,1-k,1},
 }
 for i,c in ipairs(cells) do
  local t=f:CreateTexture(nil,layer,nil,sub)
  t:SetTexture(MEDIA..file); t:SetTexCoord(c[4],c[5],c[6],c[7]); t:SetSize(corner,corner)
  t:SetPoint(c[1],f,c[1],c[2]*outset,c[3]*outset)
  set[i]=t
 end
 local tl,tr,bl,br=set[1],set[2],set[3],set[4]
 local function piece(l,r,t2,b2,a1,a2)
  local t=f:CreateTexture(nil,layer,nil,sub)
  t:SetTexture(MEDIA..file); t:SetTexCoord(l,r,t2,b2)
  t:SetPoint('TOPLEFT',a1[1],a1[2]); t:SetPoint('BOTTOMRIGHT',a2[1],a2[2])
  set[#set+1]=t
 end
 piece(k,1-k,0,k,{tl,'TOPRIGHT'},{tr,'BOTTOMLEFT'})         -- top
 piece(k,1-k,1-k,1,{bl,'TOPRIGHT'},{br,'BOTTOMLEFT'})       -- bottom
 piece(0,k,k,1-k,{tl,'BOTTOMLEFT'},{bl,'TOPRIGHT'})         -- left
 piece(1-k,1,k,1-k,{tr,'BOTTOMLEFT'},{br,'TOPRIGHT'})       -- right
 piece(k,1-k,k,1-k,{tl,'BOTTOMRIGHT'},{br,'TOPLEFT'})       -- centre
 function set.color(_,r,g,b,a) for _,t in ipairs(set) do t:SetVertexColor(r,g,b,a or 1) end end
 return set
end
L.nineSlice=nineSlice
local function skinPanel(f)
 f.fill:color(C.panel[1],C.panel[2],C.panel[3],C.panel[4])
 f.edge:color(C.line[1],C.line[2],C.line[3],C.line[4])
 f.shade:color(0,0,0,.55)
end
local function panel(w,h,parent)
 local f=CreateFrame('Frame',nil,parent or UIParent)
 f:SetSize(w,h); f:SetClampedToScreen(true)
 f.shade=nineSlice(f,'Shadow.tga',64,24,14,'BACKGROUND',-8)
 f.fill=nineSlice(f,'Fill.tga',64,16,0,'BACKGROUND',-7)
 f.edge=nineSlice(f,'Line.tga',64,16,0,'BORDER',-7)
 skinPanel(f); f:Hide()
 return f
end
local function control(f)
 f.fill=nineSlice(f,'FillSmall.tga',32,8,0,'BACKGROUND',-6)
 f.edge=nineSlice(f,'LineSmall.tga',32,8,0,'BORDER',-6)
end
local buttons={}
local function paintButton(b)
 local fill,line=C.raised,C.line
 if b.on then fill={C.accent[1]*.32+.06,C.accent[2]*.32+.06,C.accent[3]*.32+.07,1}; line={C.accent[1],C.accent[2],C.accent[3],.75}
 elseif b.hover then fill=C.hover; line={1,1,1,.16} end
 b.fill:color(fill[1],fill[2],fill[3],fill[4]); b.edge:color(line[1],line[2],line[3],line[4])
 local c=b.mark or (b.on and C.accentText) or C.text
 b.label:SetTextColor(c[1],c[2],c[3])
end
local function button(f,x,y,w,h,title,fn)
 local b=CreateFrame('Button',nil,f)
 b:SetPoint('TOPLEFT',x,-y); b:SetSize(w,h)
 control(b)
 b.label=fontString(b,13,nil,'CENTER',true); b.label:SetPoint('LEFT',10,0); b.label:SetPoint('RIGHT',-10,0); b.label:SetWordWrap(false)
 b.label:SetText(title)
 b:RegisterForClicks('LeftButtonUp','RightButtonUp')
 b:SetScript('OnClick',fn)
 b:SetScript('OnEnter',function(s) s.hover=true; paintButton(s); if s.tip then GameTooltip:SetOwner(s,'ANCHOR_RIGHT'); GameTooltip:SetText(s.tip,1,1,1,1,true); GameTooltip:Show() end end)
 b:SetScript('OnLeave',function(s) s.hover=false; paintButton(s); if s.tip then GameTooltip:Hide() end end)
 buttons[#buttons+1]=b; paintButton(b)
 return b
end
local function setOn(b,on) b.on=on and true or false; paintButton(b) end

-- Highlight: a rounded violet lens over exactly the text being translated, drawn above
-- the game's tooltips (their opaque background hid it before).
local mark=CreateFrame('Frame',nil,UIParent)
mark:SetFrameStrata('TOOLTIP'); mark:SetFrameLevel(5200); mark:EnableMouse(false); mark:Hide()
mark.fill=nineSlice(mark,'FillSmall.tga',32,6,0,'BACKGROUND',0)
mark.edge=nineSlice(mark,'LineSmall.tga',32,6,0,'BORDER',0)
local function paintMark(saved)
 local c=saved and C.good or C.accent
 mark.fill:color(c[1],c[2],c[3],.24); mark.edge:color(c[1],c[2],c[3],.9)
end
paintMark(false)
-- rect: left, top, width, height in screen pixels (GetCursorPosition units).
local function showMark(rect)
 if not rect or not db.highlight then mark:Hide() return end
 local s=UIParent:GetEffectiveScale()
 mark:ClearAllPoints()
 mark:SetPoint('TOPLEFT',UIParent,'BOTTOMLEFT',rect[1]/s-3,rect[2]/s+2)
 mark:SetSize(rect[3]/s+6,rect[4]/s+4)
 local top=0
 for _,name in ipairs({'GameTooltip','ItemRefTooltip','ShoppingTooltip1','ShoppingTooltip2'}) do
  local t=_G[name]; if t and t:IsShown() then top=math.max(top,t:GetFrameLevel()) end
 end
 if mark:GetFrameLevel()<=top then mark:SetFrameLevel(top+20) end
 mark:Show()
end
L.mark=mark

-- The hover card --------------------------------------------------------------------
local card=panel(300,80)
card:SetFrameStrata('TOOLTIP'); card:SetFrameLevel(5100)
local original=fontString(card,12,C.sub)
local result=fontString(card,19,C.text,nil,true)
local alt=fontString(card,12,C.sub)
local exTitle=fontString(card,11,C.faint,nil,true)
exTitle:SetText('В игре:')
local exLines={}
for i=1,3 do exLines[i]=fontString(card,12,C.text); exLines[i]:SetWordWrap(true) end
local gram=fontString(card,12,C.sub)
local hint=fontString(card,11,C.faint)
local star
local active

local own={} -- our frames: never scanned for text
own[card]=true; own[mark]=true

-- Learning data -------------------------------------------------------------------------
-- A word: {row, from, to, box 1-5, due (time), right, wrong, added, context}.
-- Review intervals per level (Leitner): 1 → now, 2 → 1 day, 3 → 3 days, 4 → 7, 5 → 21.
local DAY=86400
local INTERVAL={0,DAY,3*DAY,7*DAY,21*DAY}
local function today() return date('%Y-%m-%d') end
local function saved(p)
 for i,w in ipairs(db.words) do if w.row==p.row and w.from==p.from and w.to==p.to then return i end end
end
local function save(p)
 local i=saved(p)
 if i then
  if p.context and not db.words[i].context then db.words[i].context=p.context end
  return i,false
 end
 db.words[#db.words+1]={row=p.row,from=p.from,to=p.to,box=1,due=time(),right=0,wrong=0,added=time(),context=p.context}
 return #db.words,true
end
local function words(p) local v=split(p.row); return v[p.from],v[p.to] end
local function dueCount()
 local n,now=0,time()
 for _,w in ipairs(db.words) do if (w.due or 0)<=now then n=n+1 end end
 return n
end
local function remember(p)
 -- recent look-ups (newest first, 40 at most): one click adds them to the dictionary
 for i,r in ipairs(db.recent) do if r.row==p.row and r.from==p.from and r.to==p.to then table.remove(db.recent,i) break end end
 table.insert(db.recent,1,{row=p.row,from=p.from,to=p.to,context=p.context})
 while #db.recent>40 do table.remove(db.recent) end
end
local function grade(i,ok)
 local w=db.words[i]; if not w then return end
 w.box=ok and math.min(5,(w.box or 1)+1) or 1
 w.due=time()+INTERVAL[w.box]
 if ok then w.right=(w.right or 0)+1 else w.wrong=(w.wrong or 0)+1 end
 -- today's count and the streak of days in a row with practice
 local s=db.stats
 local d=today()
 if s.day~=d then
  s.streak=(s.day==date('%Y-%m-%d',time()-DAY)) and (s.streak or 0)+1 or 1
  s.day=d; s.today=0
 end
 s.today=(s.today or 0)+1
end
-- The word's sentence with the word itself in gold.
local function contextLine(p)
 if not p.context then return '' end
 local a=words(p)
 local c=p.context
 local s,e=fold(c):find(fold(a),1,true)
 if s then c=c:sub(1,s-1)..'|cffbfb5ff'..c:sub(s,e)..'|r'..c:sub(e+1) end
 return c
end

-- Book: dictionary, practice, settings ----------------------------------------------
local W,H=480,540
local book=panel(W,H)
book:SetPoint('CENTER'); book:SetFrameStrata('DIALOG'); book:EnableMouse(true); book:SetMovable(true)
book:RegisterForDrag('LeftButton')
book:SetScript('OnDragStart',book.StartMoving); book:SetScript('OnDragStop',book.StopMovingOrSizing)
_G.WordLensBook=book; tinsert(UISpecialFrames,'WordLensBook')
own[book]=true
local heading=fontString(book,17,C.text,nil,true); heading:SetPoint('TOPLEFT',24,-20); heading:SetText('WordLens')
local sub=fontString(book,12,C.sub); sub:SetPoint('TOPLEFT',24,-42); sub:SetWidth(W-80)
button(book,W-48,16,28,28,'×',function() book:Hide() end)
local pages,tabs={},{}
local pageID=1
for i=1,3 do pages[i]=CreateFrame('Frame',nil,book); pages[i]:SetAllPoints(book) end
local list,practice,settings=pages[1],pages[2],pages[3]
local refresh

-- Dictionary page: my words / recent look-ups
local PER=8
local listRows,listPage,listMode={},1,'mine'
local mineB=button(list,20,100,(W-50)/2,28,'',function() listMode='mine'; listPage=1; refresh() end)
local recentB=button(list,30+(W-50)/2,100,(W-50)/2,28,'',function() listMode='recent'; listPage=1; refresh() end)
local listInfo=fontString(list,12,C.sub); listInfo:SetPoint('TOPLEFT',20,-138); listInfo:SetWidth(W-40)
for i=1,PER do
 local b=button(list,20,158+(i-1)*34,W-40,30,'',function(self,mouse)
  if not self.id then return end
  if listMode=='recent' then
   local r=db.recent[self.id]; if r then save(r) end
  elseif mouse=='RightButton' then table.remove(db.words,self.id)
  else practice.cursor=self.id; practice.mode='cards'; practice.shown=false; pageID=2 end
  refresh()
 end)
 b.label:ClearAllPoints(); b.label:SetPoint('LEFT',12,0); b.label:SetJustifyH('LEFT')
 b.right=fontString(b,12,C.sub,'RIGHT'); b.right:SetPoint('RIGHT',-12,0); b.right:SetWidth(200); b.right:SetWordWrap(false)
 b.label:SetPoint('RIGHT',b.right,'LEFT',-8,0)
 b:HookScript('OnEnter',function(self)
  local p=self.id and (listMode=='recent' and db.recent[self.id] or db.words[self.id])
  if not p then return end
  local a,t=words(p)
  GameTooltip:SetOwner(self,'ANCHOR_RIGHT'); GameTooltip:SetText(a..' — '..t,.93,.925,.918)
  if p.context then GameTooltip:AddLine(contextLine(p),.85,.85,.8,true) end
  GameTooltip:AddLine(listMode=='recent' and 'ЛКМ — добавить в словарь' or 'ЛКМ — повторить, ПКМ — удалить',.6,.7,.8)
  GameTooltip:Show()
 end)
 b:HookScript('OnLeave',function() GameTooltip:Hide() end)
 listRows[i]=b
end
local prevPage=button(list,20,H-48,60,28,'<',function() listPage=listPage-1; refresh() end)
local nextPage=button(list,W-80,H-48,60,28,'>',function() listPage=listPage+1; refresh() end)
local pageText=fontString(list,12,C.faint,'CENTER'); pageText:SetPoint('TOPLEFT',W/2-100,-(H-42)); pageText:SetWidth(200)

-- Practice page: cards, a 4-choice test and typing the answer
practice.mode='cards'; practice.cursor=1; practice.shown=false; practice.score={0,0}; practice.reverse=false
local modeW=(W-70)/4
local function setMode(m) practice.mode=m; practice.question=nil; refresh() end
local modeCards=button(practice,20,100,modeW,28,'Карточки',function() setMode('cards') end)
local modeTest=button(practice,30+modeW,100,modeW,28,'Выбор',function() setMode('test') end)
local modeType=button(practice,40+modeW*2,100,modeW,28,'Впиши',function() setMode('type') end)
local modeGender=button(practice,50+modeW*3,100,modeW,28,'Род (FR)',function() setMode('gender') end)
modeGender.tip='Французский: le или la, un или une'
local dirB=button(practice,20,136,W-40,26,'',function() practice.reverse=not practice.reverse; practice.question=nil; practice.shown=false; refresh() end)
dirB.tip='Направление: с изучаемого языка или на него'
local qWord=fontString(practice,24,C.text,'CENTER',true); qWord:SetPoint('TOPLEFT',20,-180); qWord:SetWidth(W-40)
local qInfo=fontString(practice,12,C.faint,'CENTER'); qInfo:SetPoint('TOPLEFT',20,-212); qInfo:SetWidth(W-40)
local qContext=fontString(practice,13,C.sub,'CENTER'); qContext:SetPoint('TOPLEFT',30,-232); qContext:SetWidth(W-60); qContext:SetWordWrap(true)
local qAnswer=fontString(practice,18,C.accentText,'CENTER',true); qAnswer:SetPoint('TOPLEFT',20,-276); qAnswer:SetWidth(W-40)
local qExample=fontString(practice,12,C.sub,'CENTER'); qExample:SetPoint('TOPLEFT',30,-302); qExample:SetWidth(W-60); qExample:SetWordWrap(true)
local stats=fontString(practice,12,C.faint,'CENTER'); stats:SetPoint('TOPLEFT',20,-(H-34)); stats:SetWidth(W-40)
local cardButtons,testButtons={},{}
-- Next word: due words first (oldest due), else words with a low level more often.
local function pickNext(avoid)
 local n=#db.words
 if n==0 then return end
 local now,best,bestDue=time(),nil,nil
 for i,w in ipairs(db.words) do
  if (w.due or 0)<=now and i~=avoid and (not bestDue or (w.due or 0)<bestDue) then best,bestDue=i,(w.due or 0) end
 end
 if best then return best end
 local total=0
 for i,w in ipairs(db.words) do if i~=avoid or n==1 then total=total+2^(5-math.min(5,w.box or 1)) end end
 local r=math.random()*total
 for i,w in ipairs(db.words) do
  if i~=avoid or n==1 then r=r-2^(5-math.min(5,w.box or 1)); if r<=0 then return i end end
 end
 return n
end
-- What is asked and what is answered, by direction.
-- What is asked and what is answered, by direction. French nouns come with their article.
local function sides(p)
 local a,t=words(p)
 local from,to=p.from,p.to
 if practice.reverse then a,t,from,to=t,a,to,from end
 return withArticle(a,from),withArticle(t,to),from,to,a,t
end
cardButtons.prev=button(practice,20,350,70,30,'<',function() practice.cursor=(practice.cursor-2)%#db.words+1; practice.shown=false; refresh() end)
cardButtons.flip=button(practice,100,350,W-200,30,'',function() practice.shown=not practice.shown; refresh() end)
cardButtons.next=button(practice,W-90,350,70,30,'>',function() practice.cursor=practice.cursor%#db.words+1; practice.shown=false; refresh() end)
cardButtons.no=button(practice,20,390,(W-50)/2,32,'Не помню',function() grade(practice.cursor,false); practice.cursor=pickNext(practice.cursor) or 1; practice.shown=false; refresh() end)
cardButtons.yes=button(practice,30+(W-50)/2,390,(W-50)/2,32,'Помню',function() grade(practice.cursor,true); practice.cursor=pickNext(practice.cursor) or 1; practice.shown=false; refresh() end)
local function randomWord(lang,avoid)
 for _=1,60 do
  local v=split(L.rows[math.random(#L.rows)])
  local t=v[lang]
  if t and t~='' and not t:find(' ') and #t<24 and not avoid[fold(t)] then return t end
 end
end
-- Saved words with a French noun of known gender (for the "Род" mode).
local function frenchNoun(p)
 if p.from~=3 and p.to~=3 then return end
 local word=split(p.row)[3]
 local f=french(word)
 if f and f.gender then return word,f end
end
local function newGenderQuestion()
 local nouns={}
 local last=practice.question and practice.question.id
 for i,w in ipairs(db.words) do if frenchNoun(w) and (i~=last) then nouns[#nouns+1]=i end end
 if #nouns==0 and last and db.words[last] and frenchNoun(db.words[last]) then nouns[1]=last end
 if #nouns==0 then practice.question={empty=true} return end
 local i=nouns[math.random(#nouns)]
 local word,f=frenchNoun(db.words[i])
 local elided=f.article=="l'"
 local opts=elided and {'un','une'} or {'le','la'}
 local right=elided and f.indefinite or f.article
 practice.question={id=i,options=opts,right=right,word=word,gender=f.gender}
 practice.cursor=i
end
local function newQuestion()
 if practice.mode=='gender' then return newGenderQuestion() end
 local i=pickNext(practice.question and practice.question.id); if not i then practice.question=nil return end
 local p=db.words[i]
 local _,right,_,toLang=sides(p)
 local opts,avoid={right},{[fold(right)]=true}
 local pool={}
 for j,w in ipairs(db.words) do
  if j~=i and w.from==p.from and w.to==p.to then local _,t=sides(w); pool[#pool+1]=t end
 end
 for k=#pool,2,-1 do local j=math.random(k); pool[k],pool[j]=pool[j],pool[k] end
 for _,t in ipairs(pool) do if #opts<4 and not avoid[fold(t)] then opts[#opts+1]=t; avoid[fold(t)]=true end end
 while #opts<4 do local t=randomWord(toLang,avoid); if not t then break end; t=withArticle(t,toLang); opts[#opts+1]=t; avoid[fold(t)]=true end
 for k=#opts,2,-1 do local j=math.random(k); opts[k],opts[j]=opts[j],opts[k] end
 local _,_,_,_,_,bare=sides(p)
 practice.question={id=i,options=opts,right=right,bare=bare~=right and bare or nil}
 practice.cursor=i
end
local function answer(text)
 local q=practice.question
 if not q or q.answered then return end
 q.answered=text
 -- typing: case, ё/е, extra spaces and a final dot do not matter
 local function norm(s) return (fold(s or ''):gsub('ё','е'):gsub('’',"'"):gsub("' +","'"):gsub('%s+',' '):gsub('[%s%.!]+$',''):gsub('^%s+','')) end
 q.ok=norm(text)==norm(q.right)
 -- French: the noun alone is not enough, the article is part of the answer
 q.noArticle=(not q.ok and q.bare and norm(text)==norm(q.bare)) or nil
 grade(q.id,q.ok)
 practice.score[1]=practice.score[1]+(q.ok and 1 or 0); practice.score[2]=practice.score[2]+1
 refresh()
end
for k=1,4 do
 testButtons[k]=button(practice,20,250+(k-1)*38,W-40,32,'',function(self) answer(self.text) end)
end
local input=CreateFrame('EditBox',nil,practice)
input:SetPoint('TOPLEFT',60,-300); input:SetSize(W-120,32); input:SetAutoFocus(false)
input:SetFont(FONT,16,''); input:SetTextInsets(10,10,0,0); input:SetJustifyH('CENTER')
control(input)
input.fill:color(.08,.077,.074,1); input.edge:color(C.accent[1],C.accent[2],C.accent[3],.6)
input:SetTextColor(C.text[1],C.text[2],C.text[3])
input:SetScript('OnEnterPressed',function(self)
 if practice.question and practice.question.answered then newQuestion(); self:SetText(''); refresh() else answer(self:GetText()) end
end)
input:SetScript('OnEscapePressed',function(self) self:ClearFocus() end)
testButtons.input=input
own[input]=true
book:HookScript('OnHide',function() input:ClearFocus() end)
testButtons.next=button(practice,W/2-80,410,160,30,'Дальше',function() newQuestion(); input:SetText(''); refresh(); if practice.mode=='type' then input:SetFocus() end end)

-- Settings page
local function setting(y,fn,tip)
 local b=button(settings,20,y,W-40,30,'',fn); b.label:SetJustifyH('LEFT'); b.tip=tip
 return b
end
local function change()
 if sourceLang()==db.target then db.target=db.target%3+1 end
 card:Hide(); mark:Hide()
 refresh()
end
local sourceB=setting(100,function() db.source=(db.source+1)%4; change() end,'Язык текста, который переводится. "Как в игре" берёт язык клиента.')
local targetB=setting(136,function() repeat db.target=db.target%3+1 until db.target~=sourceLang(); change() end)
local keyB=setting(172,function() db.key=db.key%3+1; change() end,'Держи эту клавишу и наводи курсор на текст.')
local sizeB=setting(208,function() db.scale=({[85]=100,[100]=115,[115]=130,[130]=85})[db.scale] or 100; change() end)
local toggles={}
for i,opt in ipairs({{'pin','Закреплять подсказку, пока клавиша зажата'},{'highlight','Подсвечивать переводимый текст'},{'word','Слова и фразы внутри текста'},{'everywhere','Искать текст во всех окнах (Polestar и др.)'},{'original','Показывать оригинал'},{'variants','Другие значения'},{'examples','Примеры из игры'},{'save','Кнопка "+" и клавиша S на подсказке'}}) do
 local k=opt[1]
 local b=setting(252+(i-1)*34,function() db[k]=not db[k]; change() end)
 b.caption=opt[2]
 b.label:SetPoint('RIGHT',-56,0)
 -- a small switch on the right: violet track when on, the knob slides across
 local sw=CreateFrame('Frame',nil,b); sw:SetSize(30,16); sw:SetPoint('RIGHT',-12,0)
 b.track=nineSlice(sw,'FillSmall.tga',32,8,0,'ARTWORK',1)
 local knob=CreateFrame('Frame',nil,sw); knob:SetSize(12,12)
 b.knob=nineSlice(knob,'FillSmall.tga',32,6,0,'OVERLAY',2)
 b.knobFrame=knob
 toggles[k]=b
end

local function open(i)
 pageID=i
 if i==2 and practice.mode~='cards' and not practice.question then newQuestion() end
 refresh(); book:Show()
end
for i,name in ipairs({'Словарь','Практика','Настройки'}) do
 tabs[i]=button(book,20+(i-1)*((W-40)/3),62,(W-40)/3-8,30,name,function() open(i) end)
end

refresh=function()
 skinPanel(book); skinPanel(card)
 for _,b in ipairs(buttons) do paintButton(b) end
 for i,p in ipairs(pages) do p:SetShown(i==pageID); setOn(tabs[i],i==pageID) end
 local n=#db.words
 local due=dueCount()
 sub:SetText(string.format('%s → %s · %s + наведение · в словаре %d · к повторению %d',langs[sourceLang()],langs[db.target],keyNames[db.key],n,due))
 setOn(tabs[2],pageID==2); tabs[2].label:SetText(due>0 and ('Практика ('..due..')') or 'Практика')
 -- dictionary
 local items=listMode=='recent' and db.recent or db.words
 mineB.label:SetText('Мои слова ('..n..')'); recentB.label:SetText('Недавние ('..#db.recent..')')
 setOn(mineB,listMode=='mine'); setOn(recentB,listMode=='recent')
 local pagesN=math.max(1,math.ceil(#items/PER))
 listPage=math.max(1,math.min(listPage,pagesN))
 if listMode=='recent' then
  listInfo:SetText(#items==0 and 'Здесь появятся слова, которые ты смотрел с '..keyNames[db.key]..'.' or 'ЛКМ — добавить в словарь.')
 else
  listInfo:SetText(n==0 and ('Зажми '..keyNames[db.key]..', наведи на слово и нажми S или "+".') or 'ЛКМ — повторить, ПКМ — удалить, наведи — где встретилось.')
 end
 for i,b in ipairs(listRows) do
  local id=(listPage-1)*PER+i
  local p=items[id]
  b:SetShown(p~=nil); b.id=p and id
  if p then
   local a,t=words(p)
   b.label:SetText(a)
   if listMode=='recent' then b.right:SetText(t..(saved(p) and '   в словаре' or ''))
   else b.right:SetText(t..'   ур. '..(p.box or 1)) end
  end
 end
 pageText:SetText(listPage..' / '..pagesN)
 prevPage:SetShown(listPage>1); nextPage:SetShown(listPage<pagesN)
 -- practice
 local mode=practice.mode
 setOn(modeCards,mode=='cards'); setOn(modeTest,mode=='test'); setOn(modeType,mode=='type'); setOn(modeGender,mode=='gender')
 for _,b in pairs(cardButtons) do b:SetShown(mode=='cards' and n>0) end
 for _,b in pairs(testButtons) do b:SetShown(false) end
 for k=1,4 do
  local b=testButtons[k]; b:ClearAllPoints()
  if mode=='gender' then b:SetPoint('TOPLEFT',20+(k-1)*((W-50)/2+10),-330); b:SetSize((W-50)/2,40)
  else b:SetPoint('TOPLEFT',20,-(250+(k-1)*38)); b:SetSize(W-40,32) end
 end
 qExample:SetText(''); qContext:SetText(''); qAnswer:SetText('')
 local s=db.stats
 stats:SetText(string.format('Сегодня: %d повторений · серия: %d дн. · к повторению: %d',s.day==today() and s.today or 0,s.streak or 0,due))
 if n>0 then
  local p=db.words[math.max(1,math.min(practice.cursor,n))]
  dirB.label:SetText(practice.reverse and (langs[p.to]..' → '..langs[p.from]..'  (обратно)') or (langs[p.from]..' → '..langs[p.to]))
 end
 dirB:SetShown(n>0 and mode~='gender')
 -- the asked side, French article coloured by gender
 local function shown(p,which)
  local _,_,from,to,a,t=sides(p)
  if which=='ask' then return withArticle(a,from,true) end
  return withArticle(t,to,true)
 end
 if n==0 then
  qWord:SetText('Словарь пуст'); qInfo:SetText('Зажми '..keyNames[db.key]..', наведи на слово и нажми S.')
 elseif mode=='cards' then
  practice.cursor=math.max(1,math.min(practice.cursor,n))
  local p=db.words[practice.cursor]
  qWord:SetText(shown(p,'ask'))
  qInfo:SetText(string.format('%d из %d · уровень %d из 5',practice.cursor,n,p.box or 1))
  qContext:SetText(practice.reverse and '' or contextLine(p))
  if practice.shown then
   local _,_,from,to,a,t=sides(p)
   qAnswer:SetText(shown(p,'answer'))
   local g=grammar(t,to) or grammar(a,from)
   local ex=examples(p)[1]
   qExample:SetText((g and (g..'\n') or '')..(ex and (ex[1]..'\n'..ex[2]) or ''))
  end
  cardButtons.flip.label:SetText(practice.shown and 'Скрыть' or 'Показать перевод')
 elseif mode=='gender' then
  local q=practice.question
  if not q or (not q.empty and not db.words[q.id]) then newQuestion(); q=practice.question end
  if q.empty then
   qWord:SetText('Нет французских слов'); qInfo:SetText('Сохрани французские существительные: переводи с французского или на него.')
  else
   local p=db.words[q.id]
   local v=split(p.row)
   local other=p.to==3 and v[p.from] or v[p.to]
   qWord:SetText(q.answered and withArticle(q.word,3,true) or ('... '..q.word))
   qInfo:SetText(string.format('%s · верно %d из %d',other,practice.score[1],practice.score[2]))
   for k=1,2 do
    local b=testButtons[k]; local text=q.options[k]
    b:SetShown(true); b.text=text; b.label:SetText(text)
    b.mark=nil
    if q.answered and text==q.right then b.mark=C.good elseif q.answered and text==q.answered then b.mark=C.bad end
    paintButton(b)
   end
   if q.answered then qAnswer:SetText(grammar(q.word,3) or '') end
   testButtons.next:SetShown(q.answered~=nil)
  end
 else
  local q=practice.question
  if not q or not db.words[q.id] then newQuestion(); q=practice.question end
  if q then
   local p=db.words[q.id]
   qWord:SetText(shown(p,'ask'))
   qInfo:SetText(string.format('%s · верно %d из %d',mode=='test' and 'Выбери перевод' or 'Впиши перевод и нажми Enter',practice.score[1],practice.score[2]))
   qContext:SetText(practice.reverse and '' or contextLine(p))
   if mode=='test' then
    for k=1,4 do
     local b=testButtons[k]; local text=q.options[k]
     b:SetShown(text~=nil); b.text=text; b.label:SetText(text or '')
     b.mark=nil
     if q.answered and text==q.right then b.mark=C.good elseif q.answered and text==q.answered then b.mark=C.bad end
     paintButton(b)
    end
   else
    input:Show()
    if q.answered then
     if q.ok then qAnswer:SetText('|cff66d68fВерно!|r  '..shown(p,'answer'))
     elseif q.noArticle then qAnswer:SetText('|cffe8b45aНужен артикль:|r '..shown(p,'answer'))
     else qAnswer:SetText('|cfff07373Правильно:|r '..shown(p,'answer')) end
    end
   end
   testButtons.next:SetShown(q.answered~=nil)
  end
 end
 -- settings
 sourceB.label:SetText('Переводить с:  '..(db.source==0 and ('как в игре ('..langNames[locale]..')') or langNames[db.source]))
 targetB.label:SetText('Переводить на:  '..langNames[db.target])
 keyB.label:SetText('Клавиша:  '..keyNames[db.key])
 sizeB.label:SetText('Размер подсказки и окна:  '..db.scale..'%')
 for k,b in pairs(toggles) do
  local on=db[k]
  b.label:SetText(b.caption); b.label:SetTextColor(C.text[1],C.text[2],C.text[3])
  if on then b.track:color(C.accent[1],C.accent[2],C.accent[3],1) else b.track:color(.30,.29,.28,1) end
  b.knob:color(on and 1 or .78,on and 1 or .76,on and 1 or .74,1)
  b.knobFrame:ClearAllPoints(); b.knobFrame:SetPoint(on and 'RIGHT' or 'LEFT',on and -2 or 2,0)
 end
 local scale=db.scale/100
 book:SetScale(scale); card:SetScale(scale)
end
for _,b in ipairs(buttons) do own[b]=true end
for _,p in ipairs(pages) do own[p]=true end

-- Saving from the card: "+" with the mouse, S on the keyboard (or a key binding) --------
local function saveActive()
 if not active then return end
 local _,new=save(active)
 paintMark(true); C_Timer.After(.6,function() paintMark(false) end)
 star.label:SetText('ok')
 hint:SetText(new and '|cff66d68fДобавлено в словарь|r' or 'Уже в словаре')
 refresh()
end
star=button(card,0,0,30,24,'+',saveActive)
star.tip='Сохранить в словарь (или S)'
own[star]=true
function WordLens_SaveHovered() if card:IsShown() then saveActive() end end
BINDING_HEADER_WORDLENS='WordLens'
BINDING_NAME_WORDLENS_SAVE='Сохранить слово под курсором'
BINDING_NAME_WORDLENS_BOOK='Открыть словарь'
function WordLens_ToggleBook() if book:IsShown() then book:Hide() else open(1) end end
-- While the card is up (and out of combat) S saves; every other key goes on to the game.
local keysCatcher=CreateFrame('Frame',nil,UIParent)
keysCatcher:SetScript('OnKeyDown',function(self,key)
 local mine=key=='S' and card:IsShown() and db.save
 if not InCombatLockdown() then self:SetPropagateKeyboardInput(not mine) end
 if mine then saveActive() end
end)
local function catchKeys(on)
 if InCombatLockdown() or keysCatcher.on==on then return end
 keysCatcher.on=on
 keysCatcher:EnableKeyboard(on)
 if on then keysCatcher:SetPropagateKeyboardInput(true) end
end

-- Finding the text under the cursor -------------------------------------------------
local explain
local ruler=UIParent:CreateFontString(nil,'OVERLAY')
ruler:SetFont(FONT,12,''); ruler:Hide()
local function width(s) ruler:SetText(s); return ruler:GetStringWidth() end
local function regionRect(region,scale)
 local left,top,bottom,w=region:GetLeft(),region:GetTop(),region:GetBottom(),region:GetWidth()
 local sw=region.GetStringWidth and math.min(w,region:GetStringWidth()) or w
 local align=region.GetJustifyH and region:GetJustifyH()
 local dx=align=='CENTER' and (w-sw)/2 or align=='RIGHT' and (w-sw) or 0
 return {(left+dx)*scale,top*scale,sw*scale,(top-bottom)*scale}
end
-- The sentence around position pos of text (for the context of a saved word).
local function sentence(text,pos)
 local s=1
 for i=pos,1,-1 do local c=text:sub(i,i); if c=='.' or c=='!' or c=='?' or c=='\n' then s=i+1 break end end
 local e=text:find('[%.!?\n]',pos) or #text
 local out=text:sub(s,e):gsub('^%s+',''):gsub('%s+$','')
 if #out>160 then out=out:sub(1,157)..'...' end
 return out
end
local FR_ARTICLES={le=1,la=1,les=1,un=1,une=1,des=1,du=1,au=1,aux=1}
local under
local function tryUnder(region)
 local ok,r,l,rect,ctx=pcall(under,region)
 if ok then return r,l,rect,ctx end
end
under=function(region)
 if not region or not region.GetText or not region:IsVisible() then return end
 local x,y=GetCursorPosition()
 local scale=region:GetEffectiveScale()
 local left,right,top,bottom=region:GetLeft(),region:GetRight(),region:GetTop(),region:GetBottom()
 if not (left and right and top and bottom) then return end
 if y<bottom*scale or y>top*scale or x<left*scale or x>right*scale then return end
 local raw=region:GetText()
 if not raw or issecretvalue and issecretvalue(raw) then return end
 local row,lang=translate(raw)
 local whole=row and regionRect(region,scale)
 if not db.word or #raw>3000 then return row,lang,whole end
 local text=plain(raw)
 if text:find('|',1,true) or not text:find('[ \n]') then return row,lang,whole end
 local file,fontSize,flags=region:GetFont()
 if not file then return row,lang,whole end
 ruler:SetFont(file,fontSize or 12,flags or '')
 local w=region:GetWidth()
 -- Re-wrap the text the way the game does (approximately) to know which line is hovered.
 local lines,starts={},{}
 local offset=1
 for paragraph in (text..'\n'):gmatch('(.-)\n') do
  local line,lineStart='',offset
  local pos=offset
  for spaceBefore,token in paragraph:gmatch('( *)([^ ]+)') do
   pos=pos+#spaceBefore
   local nextLine=line=='' and token or line..' '..token
   if line~='' and width(nextLine)>w then lines[#lines+1]=line; starts[#starts+1]=lineStart; line=token; lineStart=pos
   else if line=='' then lineStart=pos end; line=nextLine end
   pos=pos+#token
  end
  lines[#lines+1]=line; starts[#starts+1]=lineStart
  offset=offset+#paragraph+1
 end
 -- line pitch includes the font string's extra spacing (DialogueUI sets it for quest text)
 local spacing=region.GetSpacing and region:GetSpacing() or 0
 local lineH=((top-bottom)+spacing)/#lines
 local index=1+math.floor((top-y/scale)/lineH)
 local line=lines[index]
 if not line then return row,lang,whole end
 local spare=w-width(line)
 local align=region:GetJustifyH()
 local shift=align=='CENTER' and spare/2 or align=='RIGHT' and spare or 0
 local dx=x/scale-left-shift
 -- every word of the line with its byte range
 local toks={}
 for a,b in line:gmatch("()[%a\128-\255'-]+()") do toks[#toks+1]={a,b} end
 local hit
 for i,t in ipairs(toks) do
  if dx>=width(line:sub(1,t[1]-1)) and dx<=width(line:sub(1,t[2]-1)) then hit=i break end
 end
 if not hit then return row,lang,whole end
 -- Longest phrase first: up to 5 words around the hovered one ("Seal of the Crusader",
 -- "Linen Cloth"), then the word itself.
 for size=5,1,-1 do
  for first=hit-size+1,hit do
   local last=first+size-1
   if first>=1 and toks[last] then
    local a,b=toks[first][1],toks[last][2]
    local piece=line:sub(a,b-1):gsub("^'+",''):gsub("['-]+$",'')
    local r,l
    if size==1 then r,l=translate(piece) else r=lookup(piece,sourceLang()); l=r and sourceLang() end
    if r and size==1 and l==3 and first>1 then
     -- "la forêt": the article is part of what is learned, so it is highlighted too
     local prev=fold(line:sub(toks[first-1][1],toks[first-1][2]-1))
     if FR_ARTICLES[prev] then a=toks[first-1][1] end
    end
    if r then
     local before,after=width(line:sub(1,a-1)),width(line:sub(1,b-1))
     local lineTop=top-(index-1)*lineH
     return r,l,{(left+shift+before)*scale,lineTop*scale,(after-before)*scale,(lineH-spacing)*scale},sentence(text,starts[index]+a-1)
    end
   end
  end
 end
 return row,lang,whole
end
-- Tooltips the game uses for items, talents, spells, comparisons and chat links.
local TOOLTIPS={'GameTooltip','ItemRefTooltip','ShoppingTooltip1','ShoppingTooltip2','ItemRefShoppingTooltip1','ItemRefShoppingTooltip2'}
local function scanTooltip(name)
 local tip=_G[name]
 if not tip or not tip:IsShown() then return end
 for i=1,tip:NumLines() do
  for _,side in ipairs({'Left','Right'}) do
   local r,l,rect,ctx=tryUnder(_G[name..'Text'..side..i])
   if r then return r,l,rect,ctx end
  end
 end
end
-- Every visible text on screen (quest log, talents, Polestar, any addon), refreshed at most
-- once a second while the key is held. Frames that ignore the mouse are found this way too.
local STRATA={BACKGROUND=1,LOW=2,MEDIUM=3,HIGH=4,DIALOG=5,FULLSCREEN=6,FULLSCREEN_DIALOG=7,TOOLTIP=8}
local texts,rank,textsAt={}, {}, -10
local function add(f)
 if not f.GetRegions or (f.GetNumRegions and f:GetNumRegions()==0) or (f.IsForbidden and f:IsForbidden()) or not f:IsVisible() then return end
 -- faded out (a panel hidden until hover): nothing readable there
 if f.GetEffectiveAlpha and f:GetEffectiveAlpha()<.05 then return end
 local r
 for _,region in ipairs({f:GetRegions()}) do
  if region.GetObjectType and region:GetObjectType()=='FontString' and region:IsVisible() then
   r=r or (STRATA[f:GetFrameStrata()] or 3)*100000+f:GetFrameLevel()
   texts[#texts+1]=region; rank[region]=r
  end
 end
end
local function collect()
 wipe(texts); wipe(rank)
 local f=EnumerateFrames()
 while f do
  if not own[f] then pcall(add,f) end -- a frame that errors is skipped, never the whole search
  f=EnumerateFrames(f)
 end
 textsAt=GetTime()
end
local function scanScreen(again)
 if GetTime()-textsAt>1 then collect() end
 local x,y=GetCursorPosition()
 local hits={}
 for _,region in ipairs(texts) do
  local ok,s,l,r,b,t=pcall(function() return region:GetEffectiveScale(),region:GetLeft(),region:GetRight(),region:GetBottom(),region:GetTop() end)
  if ok and l and r and b and t and x>=l*s and x<=r*s and y>=b*s and y<=t*s then hits[#hits+1]=region end
 end
 -- topmost first; among equals the smallest text (the most specific)
 table.sort(hits,function(a,b)
  if rank[a]~=rank[b] then return rank[a]>rank[b] end
  return a:GetWidth()*a:GetHeight()<b:GetWidth()*b:GetHeight()
 end)
 for _,region in ipairs(hits) do
  local r,l,rect,ctx=tryUnder(region)
  if r then return r,l,rect,ctx end
 end
 -- a window that just opened is not in the list yet: look again (at most twice a second)
 if not again and GetTime()-textsAt>.5 then collect(); return scanScreen(true) end
end
-- Frozen tooltip ("pin") ------------------------------------------------------------
-- The game hides a spell or item tooltip as soon as the mouse leaves the icon. When the key
-- goes down over a tooltip, its text is copied into a WordLens panel at the same place, so
-- the mouse can move over its words. A click on a word saves it; right-click closes.
local pin=panel(220,80)
pin:SetFrameStrata('TOOLTIP'); pin:SetFrameLevel(5100); pin:EnableMouse(true)
own[pin]=true
local pinLines={}
local pinHint=fontString(pin,11,C.faint)
local function pinLine(i)
 local t=pinLines[i]
 if not t then t=fontString(pin,12); t:SetWordWrap(true); pinLines[i]=t end
 return t
end
local function plainLine(region)
 local t=region and region:IsShown() and region:GetText()
 if not t or t=='' or issecretvalue and issecretvalue(t) then return end
 return t
end
local function freeze(tip)
 local name=tip:GetName()
 local left,top,w=tip:GetLeft(),tip:GetTop(),tip:GetWidth()
 if not (name and left and top and w) then return end
 local pad=14
 w=math.max(w,240)
 local n,y=0,pad
 for i=1,tip:NumLines() do
  local lt,rt=plainLine(_G[name..'TextLeft'..i]),plainLine(_G[name..'TextRight'..i])
  if lt or rt then
   local h=0
   for side,text in pairs({Left=lt,Right=rt}) do
    if text then
     local src=_G[name..'Text'..side..i]
     local _,size=src:GetFont()
     n=n+1
     local fs=pinLine(n)
     fs:SetFont(i==1 and FONT_MEDIUM or FONT,math.max(12,math.floor((size or 12)+.5)),'')
     local r,g,b=src:GetTextColor(); fs:SetTextColor(r or 1,g or 1,b or 1)
     fs:ClearAllPoints()
     local both=lt and rt
     if side=='Left' then fs:SetPoint('TOPLEFT',pad,-y); fs:SetJustifyH('LEFT'); fs:SetWidth(both and (w-2*pad)*.62 or w-2*pad)
     else fs:SetPoint('TOPRIGHT',-pad,-y); fs:SetJustifyH('RIGHT'); fs:SetWidth((w-2*pad)*(lt and .38 or 1)) end
     fs:SetText(text); fs:Show()
     h=math.max(h,fs:GetStringHeight())
    end
   end
   y=y+h+(i==1 and 6 or 3)
  end
 end
 if n==0 then return end
 for i=n+1,#pinLines do pinLines[i]:Hide() end
 pinHint:ClearAllPoints(); pinHint:SetPoint('TOPLEFT',pad,-(y+6)); pinHint:SetWidth(w-2*pad)
 pinHint:SetText('Наведи на слово · клик или S — в словарь · ПКМ — закрыть')
 y=y+6+pinHint:GetStringHeight()+pad
 -- same place and scale as the tooltip it replaces
 local scale=tip:GetEffectiveScale()/UIParent:GetEffectiveScale()
 pin:SetScale(scale); pin:SetSize(w,y)
 pin:ClearAllPoints(); pin:SetPoint('TOPLEFT',UIParent,'BOTTOMLEFT',left,top)
 pin:Show()
 tip:Hide()
 return true
end
pin:SetScript('OnMouseUp',function(_,mouse)
 if mouse=='RightButton' then pin:Hide() elseif card:IsShown() then saveActive() end
end)
L.pin,L.freeze=pin,freeze
local function freezeTooltip()
 for _,name in ipairs({'ItemRefTooltip','GameTooltip','ShoppingTooltip1','ShoppingTooltip2'}) do
  local tip=_G[name]
  if tip and tip:IsShown() and tip:NumLines()>0 and freeze(tip) then return true end
 end
end

-- /wl debug: when nothing is found, say what text is under the mouse and why (once a second).
local explainedAt=0
explain=function()
 if GetTime()-explainedAt<1.2 then return end
 explainedAt=GetTime()
 local out=DEFAULT_CHAT_FRAME
 local foci=GetMouseFoci and GetMouseFoci()
 local f=type(foci)=='table' and foci[1] or GetMouseFocus and GetMouseFocus()
 local fname=f and (f.IsForbidden and f:IsForbidden() and 'защищённое окно игры' or (f.GetName and f:GetName()) or 'окно без имени') or 'мир'
 out:AddMessage('|cffbfb5ffWordLens debug:|r под курсором: '..tostring(fname))
 if GetTime()-textsAt>1 then collect() end
 local x,y=GetCursorPosition()
 local n=0
 for _,region in ipairs(texts) do
  local ok,sc,l,r,b,t=pcall(function() return region:GetEffectiveScale(),region:GetLeft(),region:GetRight(),region:GetBottom(),region:GetTop() end)
  if ok and l and x>=l*sc and x<=r*sc and y>=b*sc and y<=t*sc and n<4 then
   n=n+1
   local okText,text=pcall(region.GetText,region)
   local parent=region:GetParent()
   local pname=parent and parent.GetName and parent:GetName() or 'окно без имени'
   local why
   if not okText then why='текст не читается'
   elseif not text or text=='' then why='пусто'
   elseif issecretvalue and issecretvalue(text) then why='текст скрыт игрой'
   else why=plain(text):find('|',1,true) and 'необычная разметка' or 'нет в словаре' end
   out:AddMessage(string.format('  %s: "%s" — %s',pname,okText and tostring(text or ''):sub(1,50) or '?',why))
  end
 end
 if n==0 then out:AddMessage('  текста под курсором нет (или окно защищено игрой)') end
end
local function scan()
 if pin:IsShown() then
  for _,fs in ipairs(pinLines) do
   if fs:IsShown() then
    local r,l,rect,ctx=tryUnder(fs)
    if r then return r,l,rect,ctx end
   end
  end
  if pin:IsMouseOver() then return end -- over the pin, between words: nothing behind it
 end
 for _,name in ipairs(TOOLTIPS) do
  local r,l,rect,ctx=scanTooltip(name)
  if r then return r,l,rect,ctx end
 end
 local foci=GetMouseFoci and GetMouseFoci()
 local f=type(foci)=='table' and foci[1] or GetMouseFocus and GetMouseFocus()
 if f and own[f] then return end
 local start=f
 for depth=1,3 do
  if not f or f==UIParent or f==WorldFrame then break end
  if f.GetRegions then
   for _,v in ipairs({f:GetRegions()}) do
    if v.IsObjectType and v:IsObjectType('FontString') then
     local r,l,rect,ctx=tryUnder(v)
     if r then return r,l,rect,ctx end
    end
   end
  end
  if depth==1 and f.GetText and not (f.IsObjectType and f:IsObjectType('EditBox')) then
   local r,l=translate(f:GetText())
   if r then
    local s=f:GetEffectiveScale()
    return r,l,{f:GetLeft()*s,f:GetTop()*s,f:GetWidth()*s,f:GetHeight()*s}
   end
  end
  f=f:GetParent()
 end
 if db.everywhere then
  local r,l,rect,ctx=scanScreen()
  if r then return r,l,rect,ctx end
 end
 -- Pointing at a mob or an object in the world: its name is the tooltip's first line.
 if (not start or start==WorldFrame) and GameTooltip:IsShown() and GameTooltipTextLeft1 then
  local r,l=translate(GameTooltipTextLeft1:GetText())
  if r then return r,l,regionRect(GameTooltipTextLeft1,GameTooltipTextLeft1:GetEffectiveScale()) end
 end
end
L.scan=scan

-- Card layout -----------------------------------------------------------------------
local function layout()
 local p=active
 local v=split(p.row)
 local pad=14
 original:SetShown(db.original); star:SetShown(db.save)
 original:SetText(langs[p.from]..'  '..withArticle(v[p.from],p.from,true))
 result:SetText(withArticle(v[p.to],p.to,true))
 local g=grammar(v[p.to],p.to) or grammar(v[p.from],p.from)
 if v[4]=='~' then g=(g and (g..'\n') or '')..'|cff78716c≈ перевод по текстам игры|r' end
 gram:SetText(g or ''); gram:SetShown(g~=nil)
 local more=db.variants and variants(p) or {}
 alt:SetText(#more>0 and ('также: '..table.concat(more,', ')) or '')
 alt:SetShown(#more>0)
 local ex=db.examples and examples(p) or {}
 exTitle:SetShown(#ex>0)
 for i,t in ipairs(exLines) do
  local e=ex[i]
  t:SetShown(e~=nil)
  if e then t:SetText('|cffedecea'..e[1]..'|r  |cffa8a29e'..e[2]..'|r') end
 end
 hint:SetShown(db.save)
 local i=saved(p)
 hint:SetText(i and ('В словаре · уровень '..(db.words[i].box or 1)) or ('S или "+" — в словарь'))
 local cw=math.min(340,math.max(210,result:GetStringWidth()+2*pad+(db.save and 34 or 0),db.original and original:GetStringWidth()+2*pad+34 or 0))
 for _,t in ipairs(exLines) do if t:IsShown() then cw=math.max(cw,math.min(340,t:GetStringWidth()+2*pad)) end end
 card:SetWidth(cw)
 local y=10
 local function place(t,gap)
  if not t:IsShown() then return end
  t:ClearAllPoints(); t:SetPoint('TOPLEFT',pad,-y); t:SetWidth(cw-2*pad-((t==original or t==result) and db.save and 30 or 0))
  y=y+t:GetStringHeight()+(gap or 4)
 end
 place(original,3); place(result,4); place(gram,4); place(alt,6)
 if exTitle:IsShown() then y=y+2; place(exTitle,2); for _,t in ipairs(exLines) do place(t,3) end end
 place(hint,0)
 card:SetHeight(y+10)
 star:ClearAllPoints(); star:SetPoint('TOPRIGHT',-8,-8)
 star.label:SetText(i and 'ok' or '+')
end

local elapsed,untilTime,shownAt=0,0,0
local held=false
local function update(_,dt)
 if not keys[db.key]() then
  if held then held=false; catchKeys(false); pin:Hide() end
  if card:IsShown() then card:Hide() end
  if mark:IsShown() then mark:Hide() end
  elapsed=.1
  return
 end
 if not held then
  held=true; textsAt=-10 -- a fresh look at the screen on every press
  if db.pin then freezeTooltip() end
  elapsed=.1 -- answer in the same frame as the key press, not a tick later
 else
  elapsed=elapsed+dt
 end
 if elapsed<.1 then return end
 elapsed=0
 -- On the card (to press "+") the card stays as it is.
 if card:IsShown() and card:IsMouseOver() then untilTime=GetTime()+.6 return end
 local ok,row,from,rect,ctx=pcall(scan)
 if not ok or not row then
  if db.debug then explain() end
  -- With a pinned tooltip the last word stays until another word is under the mouse,
  -- so the mouse can travel to "+" or click without losing it.
  if pin:IsShown() and card:IsShown() then return end
  if GetTime()>untilTime then card:Hide(); mark:Hide(); catchKeys(false) end
  return
 end
 untilTime=GetTime()+.38
 showMark(rect)
 catchKeys(db.save)
 if card:IsShown() and active and active.row==row and active.from==from and active.to==db.target then
  -- seen for a moment: goes to "recent"
  if not active.noted and GetTime()-shownAt>.6 then active.noted=true; remember(active) end
  return
 end
 active={row=row,from=from,to=db.target,context=ctx}
 shownAt=GetTime()
 layout()
 card:ClearAllPoints()
 if pin:IsShown() then
  -- beside the pinned tooltip (right, or left near the screen edge): never over its words
  local ps,cs=pin:GetEffectiveScale(),card:GetEffectiveScale()
  local right=(pin:GetRight() or 0)*ps
  if right+card:GetWidth()*cs+12<UIParent:GetWidth()*UIParent:GetEffectiveScale() then card:SetPoint('TOPLEFT',pin,'TOPRIGHT',8,0)
  else card:SetPoint('TOPRIGHT',pin,'TOPLEFT',-8,0) end
 else
  local x,y=GetCursorPosition()
  local s=UIParent:GetEffectiveScale()*db.scale/100
  card:SetPoint('BOTTOMLEFT',UIParent,'BOTTOMLEFT',x/s-card:GetWidth()+26,y/s+16)
 end
 card:Show()
 -- text is measured again once drawn (the first measure can come before the font is ready)
 C_Timer.After(0,function() if card:IsShown() and active then layout() end end)
end
L.update=update

-- Start -------------------------------------------------------------------------------
local events=CreateFrame('Frame')
events:RegisterEvent('PLAYER_LOGIN')
events:SetScript('OnEvent',function()
 WordLensDB=WordLensDB or {source=0,target=locale==2 and 1 or 2,key=1,words={}}
 db=WordLensDB
 db.words=db.words or {}
 db.recent=db.recent or {}
 db.stats=db.stats or {}
 db.scale=({[85]=85,[100]=100,[115]=115,[130]=130})[db.scale] or 100
 for _,k in ipairs({'original','variants','save','word','highlight','examples','everywhere','pin'}) do if db[k]==nil then db[k]=true end end
 for _,w in ipairs(db.words) do w.box=w.box or 1; w.right=w.right or 0; w.wrong=w.wrong or 0; w.due=w.due or 0 end
 L.db=db
 local mini=CreateFrame('Button','WordLensMiniButton',Minimap)
 mini:SetSize(30,30)
 mini:SetFrameLevel(Minimap:GetFrameLevel()+12)
 mini:SetNormalTexture('Interface\\Icons\\INV_Misc_Book_09')
 mini:SetHighlightTexture('Interface\\Buttons\\ButtonHilight-Square')
 mini:RegisterForClicks('LeftButtonUp','RightButtonUp')
 own[mini]=true
 local function place()
  local a=db.angle or -.78
  local radius=Minimap:GetWidth()/2+5
  mini:ClearAllPoints()
  mini:SetPoint('CENTER',Minimap,'CENTER',math.cos(a)*radius,math.sin(a)*radius)
 end
 place()
 mini:RegisterForDrag('LeftButton')
 mini:SetScript('OnDragStart',function()
  mini:SetScript('OnUpdate',function()
   local x,y=GetCursorPosition()
   local cx,cy=Minimap:GetCenter()
   local scale=Minimap:GetEffectiveScale()
   db.angle=math.atan2(y/scale-cy,x/scale-cx)
   place()
  end)
 end)
 mini:SetScript('OnDragStop',function() mini:SetScript('OnUpdate',nil) end)
 mini:SetScript('OnClick',function(_,mouse)
  GameTooltip:Hide()
  local page=mouse=='RightButton' and 3 or (dueCount()>0 and 2 or 1)
  if book:IsShown() then book:Hide() else open(page) end
 end)
 mini:SetScript('OnEnter',function(b)
  GameTooltip:SetOwner(b,'ANCHOR_LEFT')
  GameTooltip:AddLine('WordLens')
  local due=dueCount()
  if due>0 then GameTooltip:AddLine('К повторению: '..due,.75,.71,1) end
  GameTooltip:AddLine('Зажми '..keyNames[db.key]..' и наведи на текст, S — сохранить',.8,.85,.95)
  GameTooltip:AddLine('ЛКМ — словарь, ПКМ — настройки',.8,.85,.95)
  GameTooltip:Show()
 end)
 mini:SetScript('OnLeave',function() GameTooltip:Hide() end)
 change()
 SLASH_WORDLENS1='/wl'
 SLASH_WORDLENS2='/wordlens'
 SlashCmdList.WORDLENS=function(msg)
  msg=(msg or ''):lower()
  if msg=='test' then practice.mode='test'; practice.question=nil; open(2)
  elseif msg=='type' then practice.mode='type'; practice.question=nil; open(2)
  elseif msg=='fr' or msg=='gender' then practice.mode='gender'; practice.question=nil; open(2)
  elseif msg=='debug' then
   db.debug=not db.debug
   DEFAULT_CHAT_FRAME:AddMessage('|cffbfb5ffWordLens:|r отладка '..(db.debug and 'включена: держи '..keyNames[db.key]..' над текстом, который не переводится' or 'выключена'))
  elseif book:IsShown() then book:Hide() else open(1) end
 end
 events:SetScript('OnUpdate',update)
 -- a gentle reminder once per session
 local due=dueCount()
 if due>0 then DEFAULT_CHAT_FRAME:AddMessage('|cffbfb5ffWordLens:|r к повторению '..due..' сл. — /wl или книга у миникарты.') end
end)
L.open=function(i) open(i) end
L.book,L.card,L.practice,L.newQuestion,L.answer,L.save,L.grade=book,card,practice,newQuestion,answer,save,grade
