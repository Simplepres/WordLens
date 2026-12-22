-- The settings page: three short tabs of full-width rows, all from one table.
-- Part of WordLens: shares the addon table L with the other files (see README, «Устройство»).
local _,L=...
local U,C,lang=L.ui,L.ui.C,L.lang
local W,page=U.W,U.settingsPage
local function change() U.change() end
local function cycle(list,cur) for i,v in ipairs(list) do if v==cur then return list[i%#list+1] end end return list[1] end
local function french() return L.practice.frShown~=false end

-- {tab, caption, tip, value() -> text or true/false, click(), shown()}
local ROWS={
 -- learning
 {1,'Язык текста','Что переводим. «Как в игре» берёт язык клиента.',function() return L.db.source==0 and ('как в игре ('..lang.langNames[lang.locale]..')') or lang.langNames[L.db.source] end,function() L.db.source=(L.db.source+1)%4; change() end},
 {1,'Перевод','На какой язык переводим.',function() return lang.langNames[L.db.target] end,function() repeat L.db.target=L.db.target%3+1 until L.db.target~=lang.sourceLang(); change() end},
 {1,'Цель на день','Сколько слов повторять. Кольцо у миникарты заполняется до цели.',function() local g=L.db.goal or 10; return g>0 and (g..' слов') or 'без цели' end,function() L.db.goal=cycle({5,10,20,30,0},L.db.goal or 10); L.updateGoalRing(); change() end},
 {1,'После ответа','Ждать, пока прочитаешь перевод и пример, или сразу показывать следующее слово.',function() return L.db.autoNext and 'дальше само' or 'ждать «Продолжить»' end,function() L.db.autoNext=not L.db.autoNext; change() end},
 {1,'Насколько крепко помнить','Слово вернётся, когда шанс вспомнить упадёт до этой доли. 95% — повторять чаще, 85% — реже.',function() return math.floor((L.db.retention or .9)*100+.5)..'%' end,function() L.db.retention=cycle({.85,.9,.95},L.db.retention or .9); change() end},
 {1,'Добавлять слова самому','Просмотренные слова сами попадают в словарь: после трёх просмотров или сразу.',function() return ({off='нет',['3']='после 3 просмотров',['1']='сразу'})[L.db.autoSave] or 'нет' end,function() L.db.autoSave=cycle({'off','3','1'},L.db.autoSave); change() end},
 {1,'Предлагать слова из заданий','Когда берёшь задание: три полезных слова из его текста.','questWords'},
 {1,'Предлагать повторение в полёте','Плашка «Повторить / Слушать» на грифоне.',function() return L.db.flightPrompt~=false end,function() L.db.flightPrompt=L.db.flightPrompt==false; change() end},
 {1,'Знакомство с аддоном','Языки, клавиша, цель и окна по шагам.',function() return 'пройти заново' end,function() L.book:Hide(); L.onboarding() end},
 -- translation on hover
 {2,'Клавиша перевода','Держи её и наводи курсор на текст. Нажми строку, затем клавишу или кнопку мыши. Esc — отмена.',function() return L.keys.text('hover') end,function() L.keys.choose('hover') end},
 {2,'Клавиша «в словарь»','Добавляет слово, пока открыта карточка. Нажми строку, затем клавишу. Esc — отмена.',function() return L.keys.text('save') end,function() L.keys.choose('save') end},
 {2,'Клавиша словаря','Открывает и закрывает это окно. Можно с Ctrl, Alt или Shift. Delete — убрать.',function() return L.keys.text('book') end,function() L.keys.choose('book') end},
 {2,'Нажимать, а не держать','Первое нажатие включает перевод, второе выключает.','toggleKey'},
 {2,'Произношение','Как писать транскрипцию.',function() return ({ru='русскими буквами',en='латиницей',ipa='знаками IPA',off='не показывать'})[L.db.ipa] or 'русскими буквами' end,function() L.db.ipa=cycle({'ru','en','ipa','off'},L.db.ipa); change() end},
 {2,'Держать подсказку на месте','Пока клавиша нажата, подсказка игры не убегает и её слова можно навести.','pin'},
 {2,'Подсвечивать слова в тексте',nil,'highlight'},
 {2,'Переводить слова внутри фразы','Выключено — переводится только вся строка.','word'},
 {2,'Показывать исходное слово',nil,'original'},
 {2,'Другие значения',nil,'variants'},
 {2,'Примеры из игры',nil,'examples'},
 {2,function() return 'Кнопка «+» и клавиша '..L.keys.saveName() end,'Добавить слово в словарь прямо с карточки.','save'},
 {2,'Правило рода','Подсказка по окончанию: -tion, -ment…','genderHint',nil,french},
 {2,'Спряжение глаголов',nil,'verbInfo',nil,french},
 -- voice and look
 {3,function() return 'Голос: '..lang.langNames[lang.sourceLang()] end,'Нажми, чтобы выбрать другой голос и услышать его. Голоса берутся из системы.',function() return L.voice.label(lang.sourceLang()) end,function() L.voice.next(lang.sourceLang()); change() end},
 {3,function() return 'Голос: '..lang.langNames[L.db.target] end,'Для перевода в Радио. Нажми, чтобы выбрать другой и услышать.',function() return L.voice.label(L.db.target) end,function() L.voice.next(L.db.target); change() end},
 {3,'Говорить медленнее','Легче расслышать каждый звук.',function() return L.db.voiceSlow==true end,function() L.db.voiceSlow=not L.db.voiceSlow; change(); L.voice.sample(lang.sourceLang()) end},
 {3,'Размер окна и карточки',nil,function() return L.db.scale..'%' end,function() L.db.scale=cycle({85,100,115,130},L.db.scale); change() end},
 {3,'Мини-окно','Маленькое окно практики поверх игры. Ещё: /wl mini',function() return L.mini:IsShown() end,function() L.toggleMini(); change() end},
 {3,'Снег','Сам идёт с 15 декабря по 15 января.',function() return L.snowing() end,function() L.toggleSnow(true); change() end},
 {3,'Нашёл ошибку? Нужен другой язык?','Напиши автору в Telegram: @brunotwin',function() return '@brunotwin' end,function() DEFAULT_CHAT_FRAME:AddMessage('|cff94bcffWordLens:|r ошибки, идеи и новые языки — Telegram @brunotwin') end},
}

local tab=1
local tabs={}
for i,name in ipairs({'Учёба','Перевод','Голос и вид'}) do tabs[i]=U.button(page,0,0,10,10,name,function() tab=i; U.refresh() end); tabs[i].label:SetFont(lang.FONT_MEDIUM,12,'') end
U.segmented(page,20,104,W-40,32,tabs)
local TOP,STEP=146,34
for _,r in ipairs(ROWS) do
 local get,set=r[4],r[5]
 if type(get)=='string' then local k=get; get=function() return L.db[k]==true end; set=function() L.db[k]=not L.db[k]; change() end end
 r.get=get
 local b=U.button(page,20,TOP,W-40,30,'',set)
 b.tip=r[3]; b.label:SetJustifyH('LEFT'); b.label:SetPoint('LEFT',14,0); b.label:SetPoint('RIGHT',-60,0)
 b.value=U.fontString(b,12,C.accentText,'RIGHT'); b.value:SetPoint('RIGHT',-14,0); b.value:SetWordWrap(false); b.value:SetWidth(210)
 -- a switch: the track is lit when on, the knob stands on its side
 b.sw=CreateFrame('Frame',nil,b); b.sw:SetSize(30,16); b.sw:SetPoint('RIGHT',-14,0)
 b.track=U.nineSlice(b.sw,'FillSmall.tga',32,8,0,'ARTWORK',1)
 b.knob=CreateFrame('Frame',nil,b.sw); b.knob:SetSize(12,12); b.knobTex=U.nineSlice(b.knob,'FillSmall.tga',32,6,0,'OVERLAY',2)
 r.b=b
end
L.settingRows=ROWS
function L.drawSettings()
 for i,b in ipairs(tabs) do U.setOn(b,i==tab) end
 local y=TOP
 for _,r in ipairs(ROWS) do
  local b=r.b
  local on=r[1]==tab and (not r[6] or r[6]())
  b:SetShown(on)
  if on then
   b:ClearAllPoints(); b:SetPoint('TOPLEFT',20,-y); y=y+STEP
   b.label:SetText(type(r[2])=='function' and r[2]() or r[2])
   local v=r.get()
   local switch=type(v)=='boolean'
   b.sw:SetShown(switch); b.value:SetShown(not switch)
   if switch then
    if v then b.track:color(C.accent[1],C.accent[2],C.accent[3],1) else b.track:color(.27,.30,.40,1) end
    b.knobTex:color(v and 1 or .75,v and 1 or .78,v and 1 or .86,1)
    b.knob:ClearAllPoints(); b.knob:SetPoint(v and 'RIGHT' or 'LEFT',v and -2 or 2,0)
   else b.value:SetText(v) end
  end
 end
 L.settingsHeight=y+16
end
function L.settingsTab(i) tab=i end
