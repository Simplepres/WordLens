-- The light bulb: a small card that ties a word to what you already know. A memory hook, two game
-- phrases (with your other words first), a pair (opposite or close) and your own association.
-- Part of WordLens: shares the addon table L with the other files (see README, «Устройство»).
local _,L=...
local U,C,lang=L.ui,L.ui.C,L.lang
local fold,split,words=lang.fold,lang.split,L.learn.words
local practice,mini=L.practice,L.mini

local hooks={}
local function load(text)
 local t={}
 for w,h,rel,x,ru in (text or ''):gmatch('([^|\n]+)|([^|\n]*)|([~=])([^:\n]+):([^\n]+)') do t[w]={hook=h,opposite=rel=='~',word=x,ru=ru} end
 return t
end
-- the hook of a word in the language it is learned from (English or French)
local function hookOf(p)
 local from=p.from
 if from~=1 and from~=3 then return end
 hooks[from]=hooks[from] or load(from==1 and L.hintsText or L.hintsTextFR)
 local w=words(p); if not w then return end
 local h=hooks[from][fold(w)]
 if not h then local st=lang.stems(fold(w),from); if type(st)=='table' then for _,v in ipairs(st) do h=h or hooks[from][fold(v)] end end end
 return h
end
L.hookOf=hookOf

-- "candle" -> "[Cc]andle": the rows are searched as they are, without lowering 76 000 strings
local function anyCase(w)
 local a=w:sub(1,1); if not a:find('%a') then return (w:gsub('%p','%%%0')) end
 return '['..a:upper()..a:lower()..']'..w:sub(2):lower():gsub('%p','%%%0')
end
-- Up to two short game phrases with the word; those with another word of your dictionary first.
local phraseCache={}
function L.phrases(p)
 local a,t=words(p)
 if not a or a:find(' ',1,true) then return {} end
 local key=p.from..':'..p.to..':'..fold(a)..':'..#L.db.words
 if phraseCache[key] then return phraseCache[key] end
 local mine={}
 for _,w in ipairs(L.db.words) do local x=words(L.view(w)); if x and x~='' and fold(x)~=fold(a) then mine[fold(x)]=true end end
 local pat=anyCase(a)
 -- the starts of the translation's words: a phrase that uses them shows the same meaning
 local starts={}
 for x in fold(t or ''):gmatch('[%a\128-\255]+') do if #x>=6 then starts[#starts+1]=x:sub(1,math.max(6,#x-6)) end end
 local best={}
 for _,row in ipairs(L.rows) do
  if row:find(pat) then
   local v=split(row)
   local e,r=v[p.from],v[p.to]
   -- a clean phrase: two to five words, no numbers, brackets or quotes; translated for real
   if e and r and r~='' and #e<=44 and #r<=90 and e~=r and not e:find('[%.!%?]$') and not (e..r):find('[%d%%{}%[%]()"\\:/|<>_]') and not v[4] then
    local n,has,link=0,false,nil
    for tok in e:gmatch("[%a\128-\255'-]+") do
     n=n+1
     local f=fold(tok)
     if f==fold(a) or f==fold(a)..'s' then has=true
     else
      if mine[f] then link=tok
      elseif f:sub(-1)=='s' and mine[f:sub(1,-2)] then link=tok end
     end
    end
    if has and n>=2 and n<=5 then
     local same=false
     for _,x in ipairs(starts) do if fold(r):find(x,1,true) then same=true end end
     local s=(link and 40 or 0)+(same and 25 or 0)-(n-2)*6-#e/10
     best[#best+1]={e,r,s=s,link=link}
    end
   end
  end
 end
 table.sort(best,function(x,y) if x.s~=y.s then return x.s>y.s end return x[1]<y[1] end)
 local out,seen={},{}
 for _,b in ipairs(best) do if #out<2 and not seen[fold(b[1])] and not seen[fold(b[2])] then seen[fold(b[1])]=true; seen[fold(b[2])]=true; out[#out+1]=b end end
 phraseCache[key]=out
 return out
end
-- a hook that names the translation is no clue, it is the answer
local function gives(text,t)
 for w in (fold(t or '')):gmatch('[%a\128-\255]+') do
  if #w>=8 and fold(text):find(w:sub(1,math.max(8,#w-4)),1,true) then return true end
 end
 return false
end
L.hookGives=gives

-- the card ----------------------------------------------------------------------------
local W=300
local card=U.panel(W,120); card:SetFrameStrata('TOOLTIP'); card:SetFrameLevel(5200); card:SetClampedToScreen(true); card:EnableMouse(false); card:Hide()
U.own[card]=true
L.assoc=card
local function line(size,col,medium) local f=U.fontString(card,size,col,nil,medium); f:SetWidth(W-32); f:SetSpacing(3); return f end
card.head=line(16,C.text,true)
card.hook=line(13,C.text)
card.ex={line(12,C.text),line(12,C.text)}
card.pair=line(12,C.sub)
card.note=line(13,C.verb)
card.foot=line(11,C.faint)
local box=CreateFrame('EditBox',nil,card); box:SetSize(W-32,30); box:SetAutoFocus(false); box:SetFont(lang.FONT,13,''); box:SetTextInsets(12,12,0,0); box:SetMaxLetters(120); box:SetTextColor(C.text[1],C.text[2],C.text[3]); box:Hide()
box.fill=U.nineSlice(box,'FillSmall.tga',32,8,0,'BACKGROUND',0)

local function color(c,t) return string.format('|cff%02x%02x%02x%s|r',c[1]*255,c[2]*255,c[3]*255,t) end
local function mark(text,link) if not link then return text end local a,b=text:find(link,1,true); return a and text:sub(1,a-1)..color(C.good,text:sub(a,b))..text:sub(b+1) or text end
-- open: the answer is known. Before that only what does not give it away.
function L.assocLines(w,open)
 local p=L.view(w)
 local a,t=words(p)
 local h=hookOf(p)
 a=L.cap(a)
 local out={head=a,ex={}}
 if open then out.head=a..color(C.sub,' — '..(L.cap(t) or '')) end
 if h and h.hook~='' and (open or not gives(h.hook,t)) then out.hook=h.hook end
 for i,x in ipairs(L.phrases(p)) do out.ex[i]=open and (mark(x[1],x.link)..'  '..color(C.sub,x[2])) or x[1] end
 if h and open then out.pair=(h.opposite and 'Наоборот: ' or 'Рядом: ')..color(C.accentText,h.word)..' — '..h.ru end
 if w.note and w.note~='' then out.note='Твоя: '..w.note end
 return out
end
function L.hasAssoc(w,open) local o=L.assocLines(w,open); return o.hook~=nil or o.note~=nil or #o.ex>0 end
local function draw()
 local w=card.word; if not w then return end
 local o=L.assocLines(w,card.open)
 U.skinPanel(card)
 local y=14
 local function put(f,text,gap)
  f:SetShown(text~=nil); if not text then return end
  f:SetText(text); f:ClearAllPoints(); f:SetPoint('TOPLEFT',16,-y)
  local h=f:GetStringHeight(); y=y+(type(h)=='number' and h>0 and h or 16)+gap
 end
 put(card.head,o.head,9)
 put(card.note,not card.edit and o.note or nil,9)
 put(card.hook,o.hook,10)
 put(card.ex[1],o.ex[1],5); put(card.ex[2],o.ex[2],5)
 if o.ex[1] then y=y+4 end
 put(card.pair,o.pair,9)
 box:SetShown(card.edit and true or false)
 if card.edit then
  box.fill:color(.03,.04,.07,1)
  box:ClearAllPoints(); box:SetPoint('TOPLEFT',16,-y); y=y+38
  put(card.foot,'Чем нелепее, тем крепче. Enter — сохранить',0)
 else put(card.foot,o.note and 'Клик — изменить свою ассоциацию' or 'Клик — придумать свою ассоциацию',0) end
 card:SetHeight(y+13)
end
local function show(lamp,edit)
 local w=lamp.word; if not w then return end
 card.word,card.open,card.lamp,card.edit=w,lamp.open,lamp,edit
 card:SetScale(lamp:GetEffectiveScale()/UIParent:GetEffectiveScale())
 card:ClearAllPoints(); card:SetPoint('BOTTOM',lamp,'TOP',0,8)
 card:EnableMouse(edit and true or false)
 draw(); card:Show()
 if edit then box:SetText(w.note or ''); box:SetFocus() end
end
local function close() card.edit=false; box:ClearFocus(); card:Hide() end
box:SetScript('OnEnterPressed',function(f)
 local t=(f:GetText() or ''):gsub('|',''):match('^%s*(.-)%s*$')
 card.word.note=t~='' and t or nil
 local lamp=card.lamp; close()
 if lamp:IsVisible() and lamp:IsMouseOver() then show(lamp,false) end
end)
box:SetScript('OnEscapePressed',close)

local function lamp(parent,w,h)
 local b=U.button(parent,0,0,w,h,'',function(f) if card:IsShown() and card.edit then close() else show(f,true) end end)
 L.iconize(b,'bulb',true)
 b:HookScript('OnEnter',function(f) if not card.edit then show(f,false) end end)
 b:HookScript('OnLeave',function() if not card.edit then card:Hide() end end)
 b:HookScript('OnHide',function(f) if card.lamp==f then close() end end)
 b:Hide()
 return b
end
practice.lamp=lamp(practice,32,24)
mini.lamp=lamp(mini,20,20); mini.lamp:SetFrameLevel(mini:GetFrameLevel()+6); mini.lamp.kind='ghost'
-- Called when a window has drawn its word: which word, is the answer open, where the bulb goes.
-- Before the answer it is a clue: on cards always, elsewhere only for a hard word (4+ misses).
function L.placeLamp(b,w,open,mode,anchor,gap)
 local on=w~=nil and mode~='gender' and mode~='verbs'
 if on and not open then on=not practice.reverse and mode~='cloze' and (mode=='cards' or (w.lapses or 0)>=4) end
 if on and card.edit and card.lamp==b and card.word~=w then close() end
 b.word,b.open=w,open and true or false
 b:SetShown(on)
 if not on then return end
 b:ClearAllPoints(); b:SetPoint('LEFT',anchor,anchor:IsShown() and 'RIGHT' or 'LEFT',anchor:IsShown() and gap or 0,0)
 b.tint=w.note and C.verb or nil
 L.paint(b)
 if card:IsShown() and card.lamp==b and not card.edit then show(b,false) end
end
-- reading the card: the next word waits
function L.reading() return card:IsShown() end
