-- Layout dumps for tools/preview_layout.py (development only, not in-game images).
dofile("tests/wow_mock.lua"); dofile("tests/dump_layout.lua")
local L={}
for _,n in ipairs({"Lexicon.lua","Examples.lua","WordLens.lua"}) do assert(loadfile("WordLens/"..n))("WordLens",L) end
MOCK.fire("PLAYER_LOGIN"); local db=L.db; db.source=1; db.target=2
GameTooltip.shown=true; GameTooltip.lines=3; GameTooltip.rect={100,400,600,700}; GameTooltip.w=300; GameTooltip.h=100
local function tipLine(side,i,text,size,color)
    local f=MOCK.make("FontString","GameTooltipText"..side..i,GameTooltip)
    f.shown=true; f.text=text; f.font={"x",size,""}; f.color=color; return f
end
tipLine("Left",1,"Blessing of Might",14,{1,1,1})
tipLine("Left",2,"17 Mana",12,{1,1,1}); tipLine("Right",2,"30 yd range",12,{1,1,1})
tipLine("Left",3,"Places a Blessing on the friendly target, increasing melee attack power by 14 for 1 hour.",12,{1,.82,0})
MOCK.keys.alt=true; MOCK.cursor={2000,2000}; L.update(nil,.2)
DumpLayout(L.pin,"/tmp/wl_pin.txt")
-- a card for a French noun
db.target=3
local t=MOCK.make("FontString",nil,L.pin); t.text="Sword"; t.rect={0,40,0,14}; t.w=40; t.h=14; t.font={"x",12,""}
L.update(nil,.2)
for _,fs in ipairs({L.pin:GetRegions()}) do if fs.text and fs.text:find("^Places") then fs.rect={114,514,560,600}; fs.w=400; fs.h=40 end end
MOCK.cursor={114+6*27,595}; L.update(nil,.2)
L.card.points={{"TOPLEFT",UIParent,"TOPLEFT",0,0}}
DumpLayout(L.card,"/tmp/wl_card.txt")
MOCK.keys.alt=false; L.update(nil,.2)
db.source=2; db.target=3; db.words={}
for _,w in ipairs({"Волк","Лес","Меч","Сила","Голова"}) do db.words[#db.words+1]={row=L.translate(w),from=2,to=3,box=(#w%3)+1,due=0,right=0,wrong=0,context="Убейте волков в лесу."} end
L.practice.mode="cards"; L.practice.shown=true; L.practice.cursor=2; L.open(2); DumpLayout(L.book,"/tmp/wl_cards.txt")
L.practice.mode="test"; L.practice.question=nil; L.open(2); DumpLayout(L.book,"/tmp/wl_test.txt")
L.open(1); DumpLayout(L.book,"/tmp/wl_list.txt")
L.open(3); DumpLayout(L.book,"/tmp/wl_settings.txt")
