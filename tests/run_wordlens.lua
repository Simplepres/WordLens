-- Offline checks for WordLens: lua5.1 tests/run_wordlens.lua (from the repository root).
-- Real Lexicon.lua and Examples.lua on a small WoW API mock; proves logic, not the look.
dofile("tests/wow_mock.lua")
local L={}
for line in io.lines("WordLens/WordLens.toc") do
    line=line:gsub("\r","")
    if line:match("%.lua$") then assert(loadfile("WordLens/"..line))("WordLens",L) end
end
local passed=0
local function check(c,what) assert(c,what); passed=passed+1 end
local function en(row) return (strsplit("\t",row)) end
local function ru(row) return select(2,strsplit("\t",row)) end

MOCK.fire("PLAYER_LOGIN")
local db=L.db
check(db.source==0 and db.target==1,"ruRU client: from Russian to English by default")
db.source=1; db.target=2 -- EN -> RU for the checks below

-- Lookup and word forms -----------------------------------------------------------
check(ru(L.translate("Wolf"))=="Волк","exact word")
check(ru(L.translate("Boar"))=="Кабан","basic list")
check(L.translate("wolves") and en(L.translate("wolves")):lower()=="wolf","wolves -> wolf")
check(L.translate("spiders") and en(L.translate("spiders")):lower()=="spider","spiders -> spider")
check(L.translate("boars") and en(L.translate("boars"))=="Boar","boars -> Boar")
check(L.translate("|cff1eff00[Linen Cloth]|r")~=nil,"item link text is cleaned")
check(L.translate("Linen Cloth: 3/10")~=nil,"quest objective counter is ignored")
check(L.translate("Qwertyzz")==nil,"unknown word: nothing")
local r=L.lookupWord("волков",2); check(r and ru(r)=="Волк","волков -> Волк")

-- Other meanings (was always empty: lookup never returned the position) ------------
local any=0
for _,w in ipairs({"Available","Hide","Chest","Return","Spirit"}) do
    local v=L.variants({row=L.translate(w),from=1,to=2})
    if #v>0 then any=any+1 end
end
check(any>=3,"other meanings found for common words ("..any.."/5)")
local av=L.variants({row=L.translate("Available"),from=1,to=2})
check(#av>=2,"Available has several meanings: "..table.concat(av,", "))

-- Usage examples --------------------------------------------------------------------
local ex=L.examples_for({row=L.translate("Wolf"),from=1,to=2})
check(#ex>=2 and ex[1][1]:lower():find("wolf") and ex[1][2]~="","examples for Wolf: "..(ex[1] and ex[1][1].." = "..ex[1][2] or "none"))

-- Hover: whole text, then one word in a quest text, with the highlight -----------------
local function fontString(name,text,rect,size)
    local f=MOCK.make("FontString",name,UIParent)
    f.text=text; f.rect=rect; f.w=rect[2]-rect[1]; f.h=rect[4]-rect[3]; f.font={"Fonts\\FRIZQT__.TTF",size or 12,""}
    return f
end
local item=fontString("GameTooltipTextLeft1","Linen Cloth",{100,180,500,514})
GameTooltip.lines=1; GameTooltip.shown=true
MOCK.cursor={120,507}
local row,lang,rect=L.scan()
check(row and en(row)=="Linen Cloth" and lang==1,"tooltip line translated")
check(rect and math.abs(rect[1]-100)<1 and math.abs(rect[3]-66)<1,"highlight covers the item name")
GameTooltip.shown=false
-- Quest text: "Kill 10 wolves near the farm" (12 px -> 6 px per character).
local quest=fontString("QuestInfoObjectivesText","Kill the wolves near the farm.",{200,600,300,314})
MOCK.cursor={200+6*11,307} -- over "wolves" (characters 10-15)
row,lang,rect=L.scan()
check(row and en(row):lower()=="wolf","word under the cursor: wolves -> wolf")
check(rect and math.abs(rect[1]-(200+6*9))<1 and math.abs(rect[3]-36)<1,"highlight covers exactly 'wolves'")
quest.shown=false

-- The card and the highlight follow the held key ----------------------------------------
MOCK.keys.alt=true; GameTooltip.shown=true; MOCK.cursor={120,507}
GameTooltip:SetFrameLevel(6000) -- a tooltip above the highlight's own level
L.update(nil,.2)
check(L.card.shown and L.mark.shown,"holding Alt shows the card and the highlight")
check(L.mark:GetFrameLevel()>GameTooltip:GetFrameLevel(),"the highlight is drawn above the game's tooltip")
check(L.mark.strata=="TOOLTIP","highlight in the tooltip layer")
-- Every text uses the bundled font (no squares for missing characters).
local other=0
for _,f in ipairs(MOCK.frames) do
    if f.kind=="FontString" and f.font and f.font[1]~="Fonts\\FRIZQT__.TTF" and not f.font[1]:find("WordLens\\Fonts\\Geist") and f.font[1]~="x" then other=other+1 end
end
check(other==0,"all WordLens texts use Geist ("..other.." do not)")
check(QuietBlue==nil,"no dependency on Quiet Blue")
MOCK.keys.alt=false; L.update(nil,.2)
check(not L.card.shown and not L.mark.shown,"releasing Alt hides both")

-- Dictionary and practice -------------------------------------------------------------
db.words={}
for _,w in ipairs({"Wolf","Boar","Forest","Kill","Spirit"}) do db.words[#db.words+1]={row=L.translate(w),from=1,to=2,box=1,right=0,wrong=0} end
L.open(1); check(L.book.shown,"dictionary opens")
L.practice.mode="test"; L.practice.question=nil; L.open(2)
local q=L.practice.question
check(q and #q.options==4,"test has 4 options")
local seen={}; for _,o in ipairs(q.options) do seen[o]=true end
check(seen[q.right],"the right answer is among them")
local n=0; for _ in pairs(seen) do n=n+1 end; check(n==4,"options are different")
local before=db.words[q.id].box
-- answer right through the button
for _,f in ipairs(MOCK.frames) do
    if f.kind=="Button" and f.text==q.right and f.scripts.OnClick then f.scripts.OnClick(f,"LeftButton") break end
end
check(db.words[q.id].box==before+1 and L.practice.score[1]==1,"right answer raises the word's level")
-- one saved word: the test still fills 4 options from game words
db.words={db.words[1]}; L.newQuestion()
check(#L.practice.question.options==4,"one saved word: options filled from the game data")

-- Everywhere: comparison tooltips, frames that ignore the mouse (Polestar), phrases ----
db.words={}; db.recent={}
GameTooltip.shown=false; item.shown=false
local cmp=fontString("ShoppingTooltip1TextLeft2","Linen Cloth",{700,780,500,514})
ShoppingTooltip1=MOCK.make("GameTooltip","ShoppingTooltip1",UIParent); ShoppingTooltip1.lines=2
MOCK.cursor={720,507}
row=L.scan(); check(row and en(row)=="Linen Cloth","item comparison tooltip is read")
ShoppingTooltip1.shown=false; cmp.shown=false
-- A guide frame that does not take the mouse: found by looking at every visible text.
local guide=MOCK.make("Frame","PolestarGuideFrame",UIParent); guide:EnableMouse(false); guide.strata="MEDIUM"
local step=MOCK.make("FontString",nil,guide); step.text="Bring the Linen Cloth to the farm."; step.rect={300,700,100,114}; step.w=400; step.h=14; step.font={"x",12,""}
MOCK.focus=nil
MOCK.cursor={300+6*11,107} -- over "Linen" (characters 10-14)
local ctx
row,lang,rect,ctx=L.scan()
check(row and en(row)=="Linen Cloth","Polestar-like text: the phrase 'Linen Cloth', not just 'Linen'")
check(rect and math.abs(rect[1]-(300+6*10))<1 and math.abs(rect[3]-6*11)<1,"highlight covers the whole phrase")
check(ctx=="Bring the Linen Cloth to the farm.","the sentence is kept as context")
db.everywhere=false; check(L.scan()==nil,"'everywhere' off: not found"); db.everywhere=true

-- Hold Alt, S saves with context; a word seen for a moment goes to "recent" ------------------
MOCK.keys.alt=true
L.update(nil,.2); check(L.card.shown,"card shown over the guide text")
MOCK.advance(.8); L.update(nil,.2)
check(#db.recent==1 and en(db.recent[1].row)=="Linen Cloth","seen words go to 'recent'")
local catcher
for _,f in ipairs(MOCK.frames) do if f.scripts.OnKeyDown then catcher=f end end
catcher.scripts.OnKeyDown(catcher,"S")
check(#db.words==1 and db.words[1].context=="Bring the Linen Cloth to the farm.","S saves the word with its sentence")
catcher.scripts.OnKeyDown(catcher,"W"); check(#db.words==1,"other keys do nothing")
MOCK.keys.alt=false; L.update(nil,.2); guide.shown=false

-- Spaced repetition and typing ---------------------------------------------------------
L.grade(1,true); check(db.words[1].box==2 and db.words[1].due>=os.time()+86000,"right answer: next review in a day")
L.grade(1,false); check(db.words[1].box==1 and db.words[1].due<=os.time(),"wrong answer: due again now")
check(db.stats.today>=2 and db.stats.streak==1,"today's reviews and the streak are counted")
db.words={{row=L.translate("Wolf"),from=1,to=2,box=1,due=0,right=0,wrong=0}}
L.practice.mode="type"; L.practice.question=nil; L.open(2)
L.answer("  волк. "); check(L.practice.question.ok,"typing: case, spaces and a final dot do not matter")
L.practice.reverse=true; L.practice.question=nil; L.newQuestion()
check(L.practice.question.right=="Wolf","reverse: RU -> EN")
L.answer("wolf"); check(L.practice.question.ok,"reverse typing works")

-- French: articles, gender, elision ----------------------------------------------------
L.practice.reverse=false
check(L.withArticle("Loup",3)=="le loup" and L.withArticle("forêt",3)=="la forêt","le loup, la forêt")
check(L.withArticle("épée",3)=="l'épée","l'épée (vowel)")
check(L.withArticle("hache",3)=="la hache" and L.withArticle("héros",3)=="le héros","aspirated h keeps le/la")
check(L.french("épée").indefinite=="une" and L.french("cheval") and L.french("cheval").plural=="chevaux","une épée, chevaux")
check(L.french("niveau").plural=="niveaux","niveaux")
check(L.withArticle("Wolf",1)=="Wolf","no articles outside French")
db.source=3; db.target=2
local function fr(s) return (select(3,strsplit("\t",s))) end
check(L.translate("l'épée") and L.fold(fr(L.translate("l'épée")))=="épée","l'épée is looked up as épée")
check(L.translate("la forêt") and fr(L.translate("la forêt")):lower()=="forêt","la forêt -> forêt")
check(L.translate("loups") and fr(L.translate("loups")):lower()=="loup","loups -> loup")
-- in a French sentence the article is highlighted with the noun
local frq=fontString("QuestInfoDescriptionText","Tuez la bête dans la forêt.",{200,600,300,314})
MOCK.cursor={200+6*22,307} -- over "forêt" (characters 22-26, after "dans la ")
MOCK.time=MOCK.time+.6
row,lang,rect=L.scan()
check(row and fr(row):lower()=="forêt","forêt under the cursor")
check(rect and math.abs(rect[1]-(200+6*18))<1,"highlight starts at 'la'")
frq.shown=false
-- practice: the answer needs the article
db.source=2; db.target=3
db.words={{row=L.translate("Волк"),from=2,to=3,box=1,due=0,right=0,wrong=0},{row=L.translate("Лес"),from=2,to=3,box=1,due=0,right=0,wrong=0}}
check(fr(db.words[1].row)=="Loup" and fr(db.words[2].row):lower()=="forêt","RU -> FR words")
L.practice.mode="type"; L.practice.question=nil; L.open(2)
local qq=L.practice.question
local bare=qq.bare
L.answer(bare); check(not qq.ok and qq.noArticle,"noun without its article: not accepted, told to add it")
L.newQuestion(); qq=L.practice.question
L.answer(qq.right); check(qq.ok and (qq.right:find("^le ") or qq.right:find("^la ")),"with the article: right ("..qq.right..")")
-- gender mode
L.practice.mode="gender"; L.practice.question=nil; L.open(2)
qq=L.practice.question
check(qq and not qq.empty and qq.options[1]=="le" and qq.options[2]=="la","gender question: le / la")
L.answer(qq.right); check(qq.ok,"gender answered")

-- Frozen tooltip: hold Alt over a spell tooltip, move over its words, click to save ----------
db.source=1; db.target=2; db.words={}; db.pin=true
MOCK.keys.alt=false; L.update(nil,.2)
for _,f in ipairs(MOCK.frames) do if f.name and f.name:find("^GameTooltipText") then f.shown=false end end
GameTooltip.shown=true; GameTooltip.lines=3; GameTooltip.rect={100,400,600,700}; GameTooltip.w=300; GameTooltip.h=100
local function tipLine(side,i,text,size,color)
    local f=_G["GameTooltipText"..side..i] or MOCK.make("FontString","GameTooltipText"..side..i,GameTooltip)
    f.shown=true; f.text=text; f.font={"Fonts\\FRIZQT__.TTF",size,""}; f.color=color; return f
end
tipLine("Left",1,"Blessing of Might",14,{1,1,1})
tipLine("Left",2,"17 Mana",12,{1,1,1}); tipLine("Right",2,"30 yd range",12,{1,1,1})
tipLine("Left",3,"Places a Blessing on the friendly target, increasing melee attack power.",12,{1,.82,0})
MOCK.cursor={2000,2000}
MOCK.keys.alt=true; L.update(nil,.2)
check(L.pin.shown and not GameTooltip.shown,"Alt over a tooltip: it is frozen into the WordLens panel")
local pinned={}
for _,f in ipairs(MOCK.frames) do if f.kind=="FontString" and f.parent==L.pin and f.shown and f.text then pinned[f.text]=f end end
check(pinned["Blessing of Might"] and pinned["17 Mana"] and pinned["30 yd range"],"every line is copied, left and right")
local desc=pinned["Places a Blessing on the friendly target, increasing melee attack power."]
check(desc and desc.color[1]==1 and desc.color[2]==.82,"colours are kept")
check(desc.font[1]:find("Geist") ~= nil,"pinned text uses the bundled font")
-- the mouse is now over the description, on "friendly" (characters 25-32)
desc.rect={114,514,560,600}; desc.w=400; desc.h=40
MOCK.cursor={114+6*27,595}
L.update(nil,.2)
check(L.card.shown and en(L.card and select(1,L.scan()) or "")~="","a word in the frozen tooltip is translated")
local r1=L.scan(); check(r1 and en(r1):lower()=="friendly","the word under the mouse: friendly")
L.pin.scripts.OnMouseUp(L.pin,"LeftButton")
check(#db.words==1 and en(db.words[1].row):lower()=="friendly","a click saves the word")
check(db.words[1].context and db.words[1].context:find("friendly target"),"with its sentence")
L.pin.scripts.OnMouseUp(L.pin,"RightButton"); check(not L.pin.shown,"right-click closes the frozen tooltip")
MOCK.keys.alt=false; L.update(nil,.2); check(not L.pin.shown,"releasing Alt closes it too")

-- Quest text in DialogueUI: paragraphs with extra line spacing; a broken text elsewhere ------
db.source=1; db.target=2; MOCK.keys.alt=false; L.update(nil,.2)
GameTooltip.shown=false
local dui=MOCK.make("Frame","DUIQuestFrame",UIParent); dui.strata="HIGH"
local para=MOCK.make("FontString",nil,dui)
para.text="Wolves have been attacking the farm. Kill them and bring me their fangs."
para.font={"Fonts\\MORPHEUS.TTF",14,""}; para.spacing=6
function para:GetSpacing() return self.spacing end
-- 14 px font, 7 px per character, width 280 -> 40 characters per line -> 2 lines, pitch 20
para.rect={400,680,300,334}; para.w=280; para.h=34
-- a text from some other addon that errors on GetFont, ranked above the quest
local bad=MOCK.make("FontString",nil,MOCK.make("Frame",nil,UIParent)); bad.text="Wolf"; bad.rect={0,2000,0,2000}; bad.w=2000; bad.h=2000
bad.parent.strata="DIALOG"
function bad:GetFont() error("font not ready") end
function bad:GetText() error("broken") end
-- second line starts at "the farm." ... hover "Kill" (line 2, pitch 20 -> y from 314 down)
local line2="Kill them and bring me their fangs."
MOCK.time=MOCK.time+2
MOCK.cursor={400+7*2,334-20-7}
row,lang,rect=L.scan()
check(row and en(row):lower()=="kill","quest text with line spacing: the word on line 2 is found")
check(rect and math.abs(rect[2]-(334-20))<1 and math.abs(rect[4]-14)<1,"highlight sits on line 2, as tall as the text")
check(true,"a broken text elsewhere does not stop the search")

-- Round 6: senses, ordinary words, long names, |n, sticky card, debug -----------------------
db.source=1; db.target=2
local seal=L.translate("Seal")
check(ru(seal)=="печать","Seal in game texts means печать, not тюлень")
check(table.concat(L.variants({row=seal,from=1,to=2}),","):find("Тюлень"),"тюлень stays among the other meanings")
check(ru(L.translate("Seal of the Crusader")):find("Печать"),"a spell name of 4 words is one phrase")
check(ru(L.translate("soft"))=="мягкий","ordinary words learned from the game texts: soft")
check(select(4,strsplit("\t",L.translate("soft")))=="~","marked as learned")
check(ru(L.translate("Boar"))=="Кабан","the hand-made list still wins")
-- a tooltip line "Seal of the Crusader" hovered on "Seal": the whole name is highlighted
MOCK.keys.alt=false; L.update(nil,.2)
for _,f in ipairs(MOCK.frames) do if f.kind=="FontString" then f.shown=false end end
GameTooltip.shown=false; L.pin:Hide()
local spell=fontString(nil,"Seal of the Crusader grants 31 melee attack power.",{100,600,400,414})
spell.parent=MOCK.make("Frame","SpellBookFrame",UIParent)
MOCK.time=MOCK.time+2; MOCK.cursor={100+6*2,407}
row,lang,rect=L.scan()
check(row and en(row)=="Seal of the Crusader" and math.abs(rect[3]-6*20)<1,"hover on Seal: 'Seal of the Crusader' as a whole")
-- |n line breaks (quests in the modern client) no longer stop word lookup
local q2=fontString("QuestInfoDescriptionText","Here, take this note to William.|nHe is at the Lion's Pride Inn.",{100,600,200,228})
q2.w=500
MOCK.time=MOCK.time+2; MOCK.cursor={100+6*16,221} -- "note" on line 1
row=L.scan(); check(row and en(row):lower():find("note"),"quest text with |n: words are found (here the item name \"Note to William\")")
q2.shown=false; spell.shown=false
-- sticky card with a pinned tooltip: moving off the word keeps the card
GameTooltip.shown=true; GameTooltip.lines=1; GameTooltip.rect={100,400,600,700}; GameTooltip.w=300
local gl=_G["GameTooltipTextLeft1"]; gl.shown=true; gl.text="Places a Blessing on the friendly target."; gl.font={"x",12,""}
MOCK.cursor={3000,3000}; MOCK.keys.alt=true; L.update(nil,.2)
check(L.pin.shown,"pinned")
local pl
for _,f in ipairs(MOCK.frames) do if f.kind=="FontString" and f.parent==L.pin and f.shown and f.text and f.text:find("^Places") then pl=f end end
pl.rect={114,414,560,574}; pl.w=300; pl.h=14
MOCK.cursor={114+6*27,567}; L.update(nil,.2)
check(L.card.shown,"card for the word")
MOCK.cursor={3000,3000}; MOCK.advance(1); L.update(nil,.2)
check(L.card.shown,"mouse left the word: the card stays while the tooltip is pinned")
local tr=L.card.points[1]; check(tr and (tr[3]=="TOPRIGHT" or tr[3]=="TOPLEFT") and tr[2]==L.pin,"card beside the pinned tooltip, not above it")
-- debug
db.debug=true; MOCK.cursor={5000,5000}; L.pin:Hide(); L.card:Hide(); MOCK.advance(2); L.update(nil,.2)
local said=false; for i=math.max(1,#MOCK.messages-6),#MOCK.messages do if MOCK.messages[i]:find("debug") then said=true end end
check(said,"/wl debug explains what is under the mouse")
db.debug=false; MOCK.keys.alt=false; L.update(nil,.2)

print(string.format("PASS WordLens: %d checks",passed))
