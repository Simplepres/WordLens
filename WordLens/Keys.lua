-- Choosing keys: click a row in the settings, press the key you want.
--   hover  held (or pressed) to translate: Alt, Ctrl, Shift, any key or an extra mouse button
--   save   adds the word while its card is up: a key of the keyboard
--   book   opens the window: an ordinary game key binding (WORDLENS_BOOK)
-- Part of WordLens: shares the addon table L with the other files (see README, «Устройство»).
local _,L=...
local lang=L.lang
local K={}
L.keys=K

-- db.key is 1, 2, 3 (Alt, Ctrl, Shift) or the game's name of a key: 'F', 'F5', 'BUTTON4'
local MOD={LALT=1,RALT=1,LCTRL=2,RCTRL=2,LSHIFT=3,RSHIFT=3}
local NAMES={BUTTON3='средняя кнопка мыши',BUTTON4='кнопка мыши 4',BUTTON5='кнопка мыши 5',SPACE='пробел',META='Cmd',TAB='Tab',CAPSLOCK='Caps Lock',
 BACKSPACE='Backspace',ENTER='Enter',INSERT='Insert',DELETE='Delete',HOME='Home',END='End',PAGEUP='Page Up',PAGEDOWN='Page Down',
 UP='стрелка вверх',DOWN='стрелка вниз',LEFT='стрелка влево',RIGHT='стрелка вправо'}
local MOUSE={BUTTON3='MiddleButton',BUTTON4='Button4',BUTTON5='Button5'}
local function name(key)
 if not key then return 'не назначена' end
 local out=''
 for mod,label in key:gmatch('(%u+)(%-)') do if label then out=out..(NAMES[mod] or mod:sub(1,1)..mod:sub(2):lower())..'+' end end
 local last=key:match('[^%-]+$') or key
 return out..(NAMES[last] or last)
end
K.name=name
local function typing() return GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()~=nil end
setmetatable(lang.keyNames,{__index=function(_,key) return type(key)=='string' and name(key) or 'Alt' end})
setmetatable(lang.keys,{__index=function(t,key)
 local f
 if type(key)~='string' then return t[1]
 elseif MOUSE[key] then f=function() return IsMouseButtonDown(MOUSE[key]) end
 elseif key=='META' then f=function() return IsMetaKeyDown() end
 else f=function() return not typing() and IsKeyDown(key) end end -- a letter in the chat box is just a letter
 rawset(t,key,f)
 return f
end})
function K.saveKey() return L.db.saveKey or 'S' end
function K.saveName() return name(K.saveKey()) end
local function bookKey() return (GetBindingKey('WORDLENS_BOOK')) end
function K.text(which)
 if K.waiting==which then return K.note or 'нажми клавишу…' end
 if which=='hover' then return lang.keyNames[L.db.key] elseif which=='save' then return K.saveName() end
 return name(bookKey())
end

-- While a key is being chosen this frame covers the screen and takes the next press.
local catch=CreateFrame('Frame',nil,UIParent)
catch:SetFrameStrata('FULLSCREEN_DIALOG'); catch:SetAllPoints(UIParent); catch:Hide()
catch:EnableMouse(true); catch:EnableKeyboard(true)
local function redraw() L.ui.refresh(); if L.onbPanel and L.onbPanel:IsShown() then L.onbDraw() end end
local function stop() K.waiting,K.note=nil,nil; catch:Hide(); redraw() end
K.stop=stop
local function refuse(why) K.note=why; redraw() end
function K.choose(which)
 if InCombatLockdown() then DEFAULT_CHAT_FRAME:AddMessage('|cff94bcffWordLens:|r клавишу можно сменить после боя.') return end
 K.waiting,K.note=which,nil
 catch:Show(); redraw()
end
local function gameUses(key) -- what the game already does with this key
 local action=GetBindingAction(key)
 if not action or action=='' or action:find('^WORDLENS') then return end
 return _G['BINDING_NAME_'..action] or action
end
local function warn(key)
 local action=gameUses(key)
 if action then DEFAULT_CHAT_FRAME:AddMessage('|cff94bcffWordLens:|r '..name(key)..' в игре уже занята: «'..action..'». Сработает и то и другое.') end
end
function K.take(key)
 local which=K.waiting
 if not which then return end
 if key=='ESCAPE' then return stop() end
 if key=='UNKNOWN' or key=='PRINTSCREEN' then return end
 local mod=MOD[key]
 if which=='hover' then
  if key=='LMETA' or key=='RMETA' then key='META' end
  if key=='ENTER' or key=='BUTTON1' or key=='BUTTON2' then return refuse('эту нельзя, другую') end
  if key==K.saveKey() then return refuse('занята словарём') end
  L.db.key=mod or key
  if not mod and key~='META' then warn(key) end
 elseif which=='save' then
  if mod or key=='LMETA' or key=='RMETA' or key=='ENTER' or key:find('^BUTTON') then return refuse('нужна обычная клавиша') end
  if key==L.db.key then return refuse('занята переводом') end
  L.db.saveKey=key
 else
  if mod or key=='LMETA' or key=='RMETA' then return end -- waits for the key that follows
  if key=='BUTTON1' or key=='BUTTON2' then return refuse('эту нельзя, другую') end
  if InCombatLockdown() then return stop() end
  local full=(IsAltKeyDown() and 'ALT-' or '')..(IsControlKeyDown() and 'CTRL-' or '')..(IsShiftKeyDown() and 'SHIFT-' or '')..key
  local old=bookKey()
  if key~='DELETE' and key~='BACKSPACE' then
   if gameUses(full) then return refuse('уже занята игрой') end
   SetBinding(full,'WORDLENS_BOOK')
  end
  if old and old~=full then SetBinding(old) end
  SaveBindings(GetCurrentBindingSet())
 end
 K.waiting,K.note=nil,nil; catch:Hide()
 L.ui.change(); redraw()
end
catch:SetScript('OnKeyDown',function(_,key) K.take(key) end)
catch:SetScript('OnMouseDown',function(_,b)
 local key=({MiddleButton='BUTTON3',Button4='BUTTON4',Button5='BUTTON5'})[b]
 if key then K.take(key) else stop() end -- an ordinary click changes nothing
end)
catch:RegisterEvent('PLAYER_REGEN_DISABLED')
catch:SetScript('OnEvent',function() if K.waiting then stop() end end)
