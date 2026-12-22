-- Learning: the word list, FSRS scheduling, streaks and the daily count. No windows here.
-- Part of WordLens: shares the addon table L with the other files (see README, «Устройство»).
local _,L=...
local db
local fold,split,sourceLang=L.lang.fold,L.lang.split,L.lang.sourceLang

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
-- Practice in the pair you chose (settings / onboarding): a row has all three languages, so a word
-- saved as EN -> RU is asked as FR -> RU once you learn French. If the row lacks a language, the
-- word's own pair is kept.
function L.view(p)
 local v=split(p.row)
 local src,tgt=sourceLang(),db.target
 local from,to=p.from,p.to
 local function has(l) return v[l] and v[l]~='' end
 if src~=tgt and has(src) and has(tgt) then from,to=src,tgt
 elseif has(tgt) and tgt~=from then to=tgt end
 if from==p.from and to==p.to then return p end
 return setmetatable({from=from,to=to},{__index=p})
end
local function dueCount()
 local n,now=0,time()
 for _,w in ipairs(db.words) do if (w.due or 0)<=now then n=n+1 end end
 return n
end
local function remember(p)
 -- recent look-ups (newest first, 40 at most) + lookup frequency counter + optional auto-save
 local key=p.from..':'..p.to..':'..fold(split(p.row)[p.from])
 db.seen[key]=(db.seen[key] or 0)+1
 for i,r in ipairs(db.recent) do if r.row==p.row and r.from==p.from and r.to==p.to then table.remove(db.recent,i) break end end
 table.insert(db.recent,1,{row=p.row,from=p.from,to=p.to,context=p.context})
 while #db.recent>40 do table.remove(db.recent) end
 if db.autoSave=='1' or (db.autoSave=='3' and db.seen[key]>=3) then
  local _,new=save(p)
  if new then
   if L.onAutoSaved then L.onAutoSaved() end
   if L.book and L.book:IsShown() and L.refresh then L.refresh() end
  end
 end
end
L.remember=remember
-- FSRS (Free Spaced Repetition Scheduler, as in Anki 23.10+), version 4.5 with its default
-- weights. Each word has a stability S (days until recall drops to 90%) and a difficulty D (1-10).
-- The next review comes when recall would fall to the retention you chose (default 90%):
-- fewer reviews than SM-2 for the same memory. Two answers here: remembered (Good) or not (Again).
do
 local FW={0.4872,1.4003,3.7145,13.8206,5.1618,1.2298,0.8975,0.031,1.6474,0.1367,1.0461,2.1072,0.0793,0.3246,1.587,0.2272,2.8755}
 local DECAY,FACTOR=-0.5,19/81
 local function clampD(d) return math.max(1,math.min(10,d)) end
 local function D0(g) return clampD(FW[5]-math.exp(FW[6]*(g-1))+1) end
 function L.recall(w,now)
  if not w.S then return nil end
  local t=math.max(0,((now or time())-(w.last or now or time()))/DAY)
  return (1+FACTOR*t/w.S)^DECAY
 end
 function L.fsrsReview(w,ok,now)
  local G=ok and 3 or 1
  if not w.S and (w.ivl or 0)>0 then
   -- a word scheduled by the old intervals: carry its interval over as stability
   w.S=w.ivl; w.D=clampD(11-((w.ease or 2.5)-1.3)*5); w.last=(w.due or now)-w.ivl*DAY
  end
  if not w.S then
   w.S=FW[G]; w.D=D0(G)
  else
   local R=L.recall(w,now)
   if ok then
    w.S=w.S*(math.exp(FW[9])*(11-w.D)*w.S^(-FW[10])*(math.exp(FW[11]*(1-R))-1)+1)
   else
    w.S=math.min(w.S,FW[12]*w.D^(-FW[13])*((w.S+1)^FW[14]-1)*math.exp(FW[15]*(1-R)))
   end
   w.D=clampD(FW[8]*D0(4)+(1-FW[8])*(w.D-FW[7]*(G-3)))
  end
  w.last=now
  local r=db.retention or .9
  return ok and math.max(1,math.floor(w.S/FACTOR*(r^(1/DECAY)-1)+.5)) or 0
 end
end
-- A new day of practice: the streak goes on from yesterday; a missed day can be covered by a
-- freeze (one is earned every 7 days of the streak, two at most), otherwise it starts again.
function L.rollDay(s)
 local d=today()
 if s.day==d then return end
 local y=date('%Y-%m-%d',time()-DAY)
 local y2=date('%Y-%m-%d',time()-2*DAY)
 if s.day==y then s.streak=(s.streak or 0)+1
 elseif s.day==y2 and (db.freezes or 0)>0 and (s.streak or 0)>0 then
  db.freezes=db.freezes-1; s.streak=(s.streak or 0)+1
  if L.toast then L.toast.show('Заморозка сохранила серию','Вчера без повторений, но серия идёт: '..s.streak..' дн. Осталось заморозок: '..db.freezes,'flame') end
 else s.streak=1 end
 if s.streak>0 and s.streak%7==0 and (db.freezes or 0)<2 then
  db.freezes=(db.freezes or 0)+1
  if L.toast then L.toast.show('Новая заморозка','7 дней подряд! Пропустишь день — серия не сгорит.','sparkles') end
 end
 s.day=d; s.today=0
end
local function grade(i,ok)
 local w=db.words[i]; if not w then return end
 -- the day's count is words, not clicks: a word answered again today does not count twice
 local firstToday=w.seen~=today()
 w.seen=today(); w.missed=not ok and w.seen or nil
 L.statusVer=(L.statusVer or 0)+1
 local ivl=L.fsrsReview(w,ok,time())
 w.ivl=ivl
 -- the level (1-5) follows the interval: dots, achievements and the list use it
 w.box=(ivl<1 and 1) or (ivl<3 and 2) or (ivl<7 and 3) or (ivl<21 and 4) or 5
 -- first time at level 5: the word is learned (a bonus and a toast)
 if w.box>=5 and not w.learned then w.learned=true; if L.wordLearned then L.wordLearned(w) end end
 w.due=time()+(ivl<1 and 600 or ivl*DAY)
 if ok then w.right=(w.right or 0)+1 else w.wrong=(w.wrong or 0)+1; w.lapses=(w.lapses or 0)+1 end
 -- today's count and the streak of days in a row with practice
 local s=db.stats
 L.rollDay(s)
 if firstToday then s.today=(s.today or 0)+1 end
 if L.goalCheck then L.goalCheck() end
 if L.syncWindows then L.syncWindows(i,L.mini and L.mini.grading) end
end
-- The word's sentence with the word itself in gold.
local function contextLine(p)
 if not p.context then return '' end
 local a=words(p)
 local c=p.context
 -- saved from a tooltip title: the "sentence" is the word itself, nothing to add
 if #fold(c)<=#fold(a)+3 then return '' end
 local s,e=fold(c):find(fold(a),1,true)
 if s then c=c:sub(1,s-1)..'|cff94bcff'..c:sub(s,e)..'|r'..c:sub(e+1) end
 return c
end

L.learn={INTERVAL=INTERVAL,today=today,saved=saved,save=save,words=words,dueCount=dueCount,remember=remember,grade=grade,
 contextLine=contextLine}
function L.learn.bind(saved) db=saved end
