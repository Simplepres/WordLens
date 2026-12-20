local _,L=...
local db
local langs={'EN','RU','FR'}
local locale=({ruRU=2,frFR=3})[GetLocale()] or 1
local keys={IsAltKeyDown,IsControlKeyDown,IsShiftKeyDown}
local accents={}
local upper='АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯÀÂÄÆÇÉÈÊËÎÏÔÖÙÛÜŸŒ'
local lower='абвгдеёжзийклмнопрстуфхцчшщъыьэюяàâäæçéèêëîïôöùûüÿœ'
for i=1,#upper,2 do accents[upper:sub(i,i+1)]=lower:sub(i,i+1) end
local function fold(s)
 return (s:gsub('[A-Z]',string.lower):gsub('[\194-\223][\128-\191]',accents))
end
local function split(s) return {strsplit('\t',s)} end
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
 for _,s in ipairs(split(line)) do basic[fold(s)]=line end
end
local function lookup(s,lang)
 local k=fold(s)
 if basic[k] then return basic[k] end
 local ix=L.index[lang]
 local lo,hi=1,#ix
 while lo<=hi do
  local m=math.floor((lo+hi)/2)
  local row=L.rows[ix[m]]
  local v=fold(split(row)[lang])
  if v==k then return row elseif v<k then lo=m+1 else hi=m-1 end
 end
end
local function variants(pair)
 local w=split(pair.row)
 local _,_,m=lookup(w[pair.from],pair.from)
 local ix=L.index[pair.from]
 local key=fold(w[pair.from])
 local seen={[fold(w[pair.to])]=true}
 local out={}
 local function add(v)
  if v and not seen[fold(v)] and #out<2 and #v<62 then
   out[#out+1]=v
   seen[fold(v)]=true
  end
 end
 if pair.from==1 and pair.to==2 then
  add(({boar='вепрь',bring='доставить',collect='собирать',find='отыскать',kill='убивать',['return']='вернуть',hide='прятаться',chest='сундук',damage='повреждение',slain='убит'})[key])
 end
 if m then
  for _,step in ipairs({1,-1}) do
   for i=m+step,m+step*8,step do
    if not ix[i] then break end
    local v=split(L.rows[ix[i]])
    if fold(v[pair.from])~=key then break end
    add(v[pair.to])
   end
  end
 end
 return table.concat(out,'  /  ')
end
local function translate(s)
 if type(s)~='string' or issecretvalue and issecretvalue(s) then return end
 s=s:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''):gsub('|T.-|t',''):gsub('|A.-|a',''):gsub('|H.-|h(.-)|h','%1'):gsub('[ \t\r\n]+',' '):match('^[ \t\r\n]*(.-)[ \t\r\n]*$')
 if s=='' or #s>500 then return end
 local lang=db.source==0 and locale or db.source
 local function find(t)
  local row=lookup(t,lang)
  if row then return row,lang end
 end
 s=s:gsub('^%[%d+%+?%][ ]*',''):gsub('^%d+/%d+[ ]*',''):gsub('[ ]*[:%-]?[ ]*%d+/%d+$','')
 local r=find(s)
 if r then return r,lang end
 local label=s:match('^([^:]+):') or s:match('^%+?[%d.,]+[ \t\r\n]+(.+)$') or s:match('^(.+)[ \t\r\n]+%d+$')
 if label then return find(label) end
end
L.translate=translate
local function panel(w,h)
 local f=CreateFrame('Frame',nil,UIParent,'BackdropTemplate')
 f:SetSize(w,h)
 f:SetClampedToScreen(true)
 f:SetBackdrop({bgFile='Interface\\Buttons\\WHITE8X8',edgeFile='Interface\\Tooltips\\UI-Tooltip-Border',edgeSize=12})
 f:SetBackdropColor(.045,.065,.09,.97)
 f:SetBackdropBorderColor(.85,.65,.32)
 f:Hide()
 return f
end
local function label(f,x,y,w,font)
 local t=f:CreateFontString(nil,'OVERLAY',font or 'GameFontNormal')
 t:SetPoint('TOPLEFT',x,-y)
 t:SetWidth(w)
 t:SetJustifyH('LEFT')
 return t
end
local function button(f,x,y,w,title,fn)
 local b=CreateFrame('Button',nil,f,'UIPanelButtonTemplate')
 b:SetPoint('TOPLEFT',x,-y)
 b:SetSize(w,26)
 b:SetText(title)
 b:SetScript('OnClick',fn)
 return b
end
local book=panel(426,318)
book:SetPoint('CENTER')
book:SetFrameStrata('DIALOG')
book:EnableMouse(true)
book:SetMovable(true)
book:RegisterForDrag('LeftButton')
book:SetScript('OnDragStart',book.StartMoving)
book:SetScript('OnDragStop',book.StopMovingOrSizing)
label(book,18,16,340,'GameFontNormalLarge'):SetText('WordLens   /   Мой словарь')
button(book,380,10,32,'X',function() book:Hide() end)
local card=panel(300,78)
card:SetFrameStrata('TOOLTIP')
local original=label(card,14,12,230,'GameFontHighlight')
local result=label(card,14,36,270,'GameFontNormalLarge')
local alt=label(card,14,55,270,'GameFontHighlightSmall')
local pages={}
for i=1,3 do
 local page=CreateFrame('Frame',nil,book)
 page:SetAllPoints(book)
 pages[i]=page
end
local list,learn,settings=unpack(pages)
local pageID=1
local rows={}
local size,options
local title=label(learn,18,104,385,'GameFontHighlightLarge')
local answer=label(learn,18,160,385,'GameFontNormalLarge')
local count=label(learn,18,283,185)
local pos,show=1,false
local source,target,key,flip,star
local active
local function refresh()
 source:SetText('С  '..(langs[db.source] or 'WoW'))
 target:SetText('На  '..langs[db.target])
 key:SetText(({'Alt','Ctrl','Shift'})[db.key])
 for i,page in ipairs(pages) do page:SetShown(i==pageID) end
 local scale=db.scale/100
 book:SetScale(scale)
 card:SetScale(scale)
 size:SetText('Размер  '..db.scale..'%')
 for k,b in pairs(options) do b:SetText((db[k] and '[+]  ' or '[ ]  ')..b.caption) end
 local n=#db.words
 pos=math.max(1,math.min(pos,n))
 local start=math.floor((pos-1)/5)*5
 for i,b in ipairs(rows) do
  local p=db.words[start+i]
  b:SetShown(p~=nil)
  if p then
   local v=split(p.row)
   b.id=start+i
   b:SetText(v[p.from]..'   /   '..v[p.to])
  end
 end
 list.info:SetText(n==0 and 'Удерживай клавишу перевода и нажми + на подсказке.' or (math.floor(start/5)+1)..' / '..math.ceil(n/5))
 local pair=db.words[pos]
 local words=pair and split(pair.row)
 title:SetText(words and words[pair.from] or 'Зажми клавишу и наведи курсор на текст.')
 answer:SetText(words and (show and words[pair.to] or 'Вспомни перевод') or 'Нажми + на подсказке, чтобы сохранить слово.')
 count:SetText(n>0 and (pos..' / '..n..'    '..langs[pair.from]..' > '..langs[pair.to]) or 'Словарь пуст')
 flip:SetText(show and 'Скрыть' or 'Перевод')
end
local function change()
 if (db.source==0 and locale or db.source)==db.target then db.target=db.target%3+1 end
 card:Hide()
 refresh()
end
local function open(i)
 pageID=i
 show=false
 refresh()
 book:Show()
end
for i,name in ipairs({'Словарь','Повторение','Настройки'}) do
 local id=i
 button(book,16+(i-1)*134,47,126,name,function() open(id) end)
end
for i=1,5 do
 rows[i]=button(list,16,84+(i-1)*36,394,'',function(b) pos=b.id open(2) end)
end
list.info=label(list,76,269,275,'GameFontHighlight')
button(list,16,269,48,'<',function() pos=math.max(1,pos-5) refresh() end)
button(list,362,269,48,'>',function() pos=math.min(#db.words,math.floor((pos-1)/5)*5+6) refresh() end)
size=button(settings,16,130,394,'',function()
 db.scale=({[75]=85,[85]=100,[100]=115,[115]=130})[db.scale] or 75
 change()
end)
options={}
for i,opt in ipairs({{'original','Оригинал'},{'variants','Варианты перевода'},{'save','Кнопка добавления'},{'word','Слово под курсором в тексте'}}) do
 local k=opt[1]
 local b=button(settings,16,161+(i-1)*34,394,'',function() db[k]=not db[k] change() end)
 b.caption=opt[2]
 options[k]=b
end
source=button(settings,16,90,123,'',function() db.source=(db.source+1)%4 change() end)
target=button(settings,150,90,123,'',function() repeat db.target=db.target%3+1 until db.target~=(db.source==0 and locale or db.source) change() end)
key=button(settings,284,90,125,'',function() db.key=db.key%3+1 change() end)
local function move(d)
 if #db.words>0 then pos=(pos-1+d)%#db.words+1 end
 show=false refresh()
end
button(learn,16,237,92,'<',function() move(-1) end)
flip=button(learn,116,237,194,'',function() show=not show refresh() end)
button(learn,318,237,91,'>',function() move(1) end)
button(learn,294,276,115,'Удалить',function()
 if db.words[pos] then table.remove(db.words,pos) show=false refresh() end
end)
local function saved()
 for i,p in ipairs(db.words) do
  if p.row==active.row and p.from==active.from and p.to==active.to then return i end
 end
end
star=button(card,252,6,36,'+',function()
 if not active then return end
 pos=saved() or #db.words+1
 db.words[pos]=active
 star:SetText('OK')
 show=false refresh()
end)
local ruler=UIParent:CreateFontString(nil,'OVERLAY','GameFontNormal')
ruler:Hide()
local function under(region)
 if not region or not region.GetText or not region:IsVisible() then return end
 local x,y=GetCursorPosition()
 local scale=region:GetEffectiveScale()
 local top,bottom=region:GetTop(),region:GetBottom()
 if top and bottom and y>=bottom*scale and y<=top*scale and
  (x>=region:GetLeft()*scale and x<=region:GetRight()*scale) then
  local raw=region:GetText()
  if not raw or issecretvalue and issecretvalue(raw) then return end
  local row,lang=translate(raw)
  if not db.word or #raw>3000 then return row,lang end
  local text=raw:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
  if text:find('|',1,true) or not text:find('[ \n]') then return row,lang end
  ruler:SetFont(region:GetFont())
  local width=region:GetWidth()
  local lines={}
  for paragraph in (text..'\n'):gmatch('(.-)\n') do
   local line=''
   for token in paragraph:gmatch('[^ \t]+') do
    local nextLine=line=='' and token or line..' '..token
    ruler:SetText(nextLine)
    if line~='' and ruler:GetStringWidth()>width then
     lines[#lines+1]=line
     line=token
    else line=nextLine end
   end
   lines[#lines+1]=line
  end
  local line=lines[1+math.floor((top-y/scale)*#lines/(top-bottom))]
  if not line then return row,lang end
  ruler:SetText(line)
  local spare=width-ruler:GetStringWidth()
  local align=region:GetJustifyH()
  local dx=x/scale-region:GetLeft()-(align=='CENTER' and spare/2 or align=='RIGHT' and spare or 0)
  for a,b in line:gmatch("()[%a\128-\255'-]+()") do
   ruler:SetText(line:sub(1,b-1))
   if dx<=ruler:GetStringWidth() then
    ruler:SetText(line:sub(1,a-1))
    if dx>=ruler:GetStringWidth() then
     local word,l=translate(line:sub(a,b-1))
     if word then return word,l end
    end
    break
   end
  end
  return row,lang
 end
end
local function scan()
 for _,name in ipairs({'QuestInfoDescriptionText','QuestInfoObjectivesText','QuestProgressText','QuestRewardText','QuestInfoTitleHeader','QuestLogQuestDescription','QuestLogObjectivesText'}) do
  local r,l=under(_G[name])
  if r then return r,l end
 end
 local f=GetMouseFoci and GetMouseFoci()[1] or GetMouseFocus and GetMouseFocus()
 if f==star then return end
 if GameTooltip:IsShown() then
  for i=1,GameTooltip:NumLines() do
   for _,side in ipairs({'Left','Right'}) do
    local r,l=under(_G['GameTooltipText'..side..i])
    if r then return r,l end
   end
  end
 end
 for depth=1,3 do
  if not f or f==UIParent or f==WorldFrame then break end
  if f.GetRegions then
   for _,v in ipairs({f:GetRegions()}) do
    if v:IsObjectType('FontString') then
     local r,l=under(v)
     if r then return r,l end
    end
   end
  end
  if depth==1 and f.GetText and not f:IsObjectType('EditBox') then
   local r,l=translate(f:GetText())
   if r then return r,l end
  end
  f=f:GetParent()
 end
 if GameTooltip:IsShown() and GameTooltipTextLeft1 then return translate(GameTooltipTextLeft1:GetText()) end
end
local elapsed,untilTime=0,0
local function update(_,dt)
 if not keys[db.key]() then
  if card:IsShown() then card:Hide() end
  elapsed=.12
  return
 end
 elapsed=elapsed+dt
 if elapsed<.12 then return end
 elapsed=0
 if card:IsShown() and db.save and star:IsMouseOver() then untilTime=GetTime()+.6 return end
 local ok,row,from
 if keys[db.key]() then ok,row,from=pcall(scan) end
 if not ok or not row then
  if GetTime()>untilTime then card:Hide() end
  return
 end
 untilTime=GetTime()+.38
 if card:IsShown() and active.row==row and active.from==from and active.to==db.target then return end
 active={row=row,from=from,to=db.target}
 local words=split(row)
 original:SetShown(db.original)
 star:SetShown(db.save)
 original:SetText(words[from])
 result:SetText(words[db.target])
 local extra=db.variants and variants(active) or ''
 alt:SetText(extra)
 alt:SetShown(extra~='')
 local width=math.min(310,math.max(164,result:GetStringWidth()+32,db.original and original:GetStringWidth()+76 or 0,alt:GetStringWidth()+30))
 card:SetWidth(width)
 original:SetWidth(width-70)
 result:SetWidth(width-(not db.original and db.save and 70 or 28))
 alt:SetWidth(width-28)
 star:ClearAllPoints()
 star:SetPoint('TOPRIGHT',-8,-5)
 local offset=db.original and math.max(32,original:GetStringHeight()+16) or 12
 result:ClearAllPoints()
 result:SetPoint('TOPLEFT',14,-offset)
 offset=offset+result:GetStringHeight()+5
 alt:ClearAllPoints()
 alt:SetPoint('TOPLEFT',14,-offset)
 card:SetHeight(math.max(40,offset+9+(extra~='' and alt:GetStringHeight() or 0)))
 star:SetText(saved() and 'OK' or '+')
 local x,y=GetCursorPosition()
 local s=UIParent:GetEffectiveScale()
 card:ClearAllPoints()
 card:SetPoint('BOTTOMLEFT',UIParent,'BOTTOMLEFT',x/s/(db.scale/100)-width+26,y/s/(db.scale/100)+12)
 card:Show()
end
local events=CreateFrame('Frame')
events:RegisterEvent('PLAYER_LOGIN')
events:SetScript('OnEvent',function()
 WordLensDB=WordLensDB or {source=0,target=locale==2 and 1 or 2,key=1,words={}}
 db=WordLensDB
 db.scale=db.scale or 85
 for _,k in ipairs({'original','variants','save','word'}) do if db[k]==nil then db[k]=true end end
 local mini=CreateFrame('Button','WordLensMiniButton',Minimap)
 mini:SetSize(30,30)
 mini:SetFrameLevel(Minimap:GetFrameLevel()+12)
 mini:SetNormalTexture('Interface\\Icons\\INV_Misc_Book_09')
 mini:SetHighlightTexture('Interface\\Buttons\\ButtonHilight-Square')
 mini:RegisterForClicks('LeftButtonUp','RightButtonUp')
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
  open(mouse=='RightButton' and 3 or 1)
 end)
 mini:SetScript('OnEnter',function(b)
  GameTooltip:SetOwner(b,'ANCHOR_LEFT')
  GameTooltip:AddLine('WordLens')
  GameTooltip:AddLine('ЛКМ — словарь   ПКМ — настройки')
  GameTooltip:Show()
 end)
 mini:SetScript('OnLeave',function() GameTooltip:Hide() end)
 change()
 SLASH_WORDLENS1='/wl'
 SLASH_WORDLENS2='/wordlens'
 SlashCmdList.WORDLENS=function() if book:IsShown() then book:Hide() else open(1) end end
 events:SetScript('OnUpdate',update)
end)
