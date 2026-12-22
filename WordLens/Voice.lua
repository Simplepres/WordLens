-- The voice: words and sentences read aloud with the game's text-to-speech.
-- Part of WordLens: shares the addon table L with the other files (see README, «Устройство»).
--
-- C_VoiceChat.SpeakText is called directly. The game's own helper TextToSpeech_Speak keeps a
-- "speech is playing" flag that only the FINISHED event clears; when any addon stops a speech
-- (DialogueUI does), that event never comes and everything sent through the helper waits in a
-- queue forever, without a sound or an error.
local _,L=...
local fold=L.lang.fold
local V={status='idle'}
L.voice=V

-- How a voice of each language is recognised by its name (macOS and Windows names)
local LANGUAGE={{'english','английск','en-','en_'},{'russian','русск','ru-','ru_'},{'french','français','francais','французск','fr-','fr_'}}
local NAMES={
 {'samantha','alex','daniel','karen','moira','david','zira','ava','zoe','evan','allison','susan','serena','jamie','oliver','kate','nathan','joelle','noelle','aria','jenny','guy'},
 {'milena','yuri','irina','pavel','katya'},
 {'thomas','amélie','amelie','audrey','aurélie','aurelie','hortense','paul','marie','julie'}}
local SAMPLE={'Hello, adventurer!','Привет, путник!','Bonjour, aventurier !'}
local STATUS={[1]='движок речи не поддерживается',[2]='движок речи не запустился',[3]='голос не поддерживается',[4]='слишком длинный текст',
 [5]='слишком короткий текст',[7]='голосовая служба игры не запущена',[8]='очередь речи переполнена',[11]='движок речи не найден',[12]='неверные параметры',[13]='внутренняя ошибка речи'}

local function has(name,list) for _,h in ipairs(list) do if name:find(h,1,true) then return true end end end
function V.voices()
 if not (C_VoiceChat and C_VoiceChat.SpeakText and C_VoiceChat.GetTtsVoices) then return {} end
 local ok,v=pcall(C_VoiceChat.GetTtsVoices)
 return ok and type(v)=='table' and v or {}
end
-- voices for a language, the best first; an empty list if the system has none for it
function V.forLanguage(lang)
 local out={}
 local chosen=L.db and L.db.voice and L.db.voice[lang]
 for i,v in ipairs(V.voices()) do
  local name=fold(v.name or '')
  local score=0
  if has(name,LANGUAGE[lang]) then score=10 end
  -- "Daniel (French)" is not an English voice
  local other=false
  for l=1,3 do if l~=lang and has(name,LANGUAGE[l]) then other=true end end
  if score==0 and not other and has(name,NAMES[lang]) then score=10 end
  if score>0 then
   if name:find('premium',1,true) then score=score+5
   elseif name:find('enhanced',1,true) or name:find('natural',1,true) or name:find('neural',1,true) then score=score+3 end
   if v.name==chosen then score=score+100 end
   out[#out+1]={voiceID=v.voiceID,name=v.name,score=score,i=i}
  end
 end
 table.sort(out,function(a,b) if a.score~=b.score then return a.score>b.score end return a.i<b.i end)
 -- Latin text is still worth hearing with whatever voice there is; Cyrillic is not
 if #out==0 and lang~=2 then for i,v in ipairs(V.voices()) do out[i]={voiceID=v.voiceID,name=v.name,score=0,i=i} end end
 return out
end
function L.canSpeak() return C_VoiceChat~=nil and C_VoiceChat.SpeakText~=nil end

local function clean(text)
 return (text:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''):gsub('|T.-|t',''):gsub('%s*/%s*',', '):gsub('^%s+',''):gsub('%s+$',''))
end
local function say(try)
 local v=try.list[try.n]
 V.current=try; V.status='wait'; V.name=v.name
 -- since 12.0 (and in Forever): voice, text, rate, volume, overlap; older clients take a destination third
 local rate=(L.db and L.db.voiceSlow) and -4 or 0
 local ok,err
 if Enum and Enum.VoiceTtsDestination then ok,err=pcall(C_VoiceChat.SpeakText,v.voiceID,try.text,Enum.VoiceTtsDestination.LocalPlayback or 1,rate,100)
 else ok,err=pcall(C_VoiceChat.SpeakText,v.voiceID,try.text,rate,100,true) end
 if not ok then V.status='failed'; V.reason=tostring(err); return end
 C_Timer.After(3,function() if V.current==try and V.status=='wait' then V.status='silent'; V.reason='игра не ответила на запрос речи' end end)
end
-- Says a text; returns false and why when it cannot.
function L.speak(text,lang)
 text=text and clean(text) or ''
 if text=='' then return false end
 if not L.canSpeak() then V.status='failed'; V.reason='в этом клиенте нет озвучки'; return false,V.reason end
 local list=V.forLanguage(lang or 1)
 if #list==0 then
  V.status='failed'; V.reason=#V.voices()==0 and 'в системе нет голосов' or 'в системе нет русского голоса'
  return false,V.reason
 end
 local try={text=text,list=list,n=1}
 if V.status=='playing' and C_VoiceChat.StopSpeakingText then
  -- our own previous word is still sounding: cut it, then speak a moment later
  -- through the game's helper where there is one: it also clears its own "playing" flag
  pcall(TextToSpeech_StopAll or C_VoiceChat.StopSpeakingText); V.current=try; V.status='wait'
  C_Timer.After(.06,function() if V.current==try then say(try) end end)
 else say(try) end
 return true
end
-- a click on a speaker: the same, and the reason is said on screen when there is no sound
function L.speakClick(text,lang)
 local ok,why=L.speak(text,lang)
 if not ok and why and L.toast then L.toast.show('Озвучка не работает','Причина: '..why..'. Подробнее: /wl voice','speak') end
end
function V.sample(lang) L.speakClick(SAMPLE[lang] or SAMPLE[1],lang) end
-- the next voice of a language (settings), and hear it
function V.next(lang)
 local list=V.forLanguage(lang)
 if #list==0 then return V.sample(lang) end
 local cur=list[1].name
 table.sort(list,function(a,b) return a.i<b.i end)
 local k=1
 for i,v in ipairs(list) do if v.name==cur then k=i%#list+1 end end
 L.db.voice=L.db.voice or {}; L.db.voice[lang]=list[k].name
 V.sample(lang)
end
function V.label(lang) local v=V.forLanguage(lang)[1]; return v and v.name or 'нет голоса' end

local ev=CreateFrame('Frame')
for _,e in ipairs({'VOICE_CHAT_TTS_PLAYBACK_STARTED','VOICE_CHAT_TTS_PLAYBACK_FINISHED','VOICE_CHAT_TTS_PLAYBACK_FAILED','VOICE_CHAT_TTS_VOICES_UPDATE'}) do pcall(ev.RegisterEvent,ev,e) end
ev:SetScript('OnEvent',function(_,e,_,code)
 if not L.db then return end -- before login
 local try=V.current
 if e=='VOICE_CHAT_TTS_PLAYBACK_STARTED' then if try and (V.status=='wait' or V.status=='silent') then V.status='playing' end
 elseif e=='VOICE_CHAT_TTS_PLAYBACK_FINISHED' then if V.status=='playing' then V.status='done'; V.current=nil end
 elseif e=='VOICE_CHAT_TTS_PLAYBACK_FAILED' then
  if not try or V.status~='wait' then return end
  V.reason=STATUS[code] or ('код '..tostring(code))
  -- a downloaded voice can fail to load: the next one for this language instead (three at most)
  if try.list[try.n+1] and try.n<3 then
   try.n=try.n+1; V.status='retry'
   C_Timer.After(.1,function() if V.current==try then say(try) end end)
  else V.status='failed'; V.current=nil
   if L.toast and not V.told then V.told=true; L.toast.show('Озвучка не работает','Причина: '..V.reason..'. Подробнее: /wl voice','speak') end
  end
 elseif L.db and L.book:IsShown() and L.refresh then L.refresh() end
end)
-- /wl voice: what the game offers, which voice is used, and how a test phrase went
function V.report()
 local function out(t) DEFAULT_CHAT_FRAME:AddMessage('|cff94bcffWordLens:|r '..t) end
 local all=V.voices()
 out('озвучка — '..(L.canSpeak() and ('голосов в системе: '..#all) or 'в этом клиенте её нет'))
 for l,n in ipairs({'английский','русский','французский'}) do out('  '..n..': '..V.label(l)) end
 if not L.canSpeak() or #all==0 then return end
 local lang=L.lang.sourceLang()
 L.speak(SAMPLE[lang],lang)
 C_Timer.After(3.2,function()
  local s=V.status
  out('  проба «'..SAMPLE[lang]..'» — '..((s=='playing' or s=='done') and ('игра говорит голосом '..(V.name or '?')..'. Если не слышно, проверь устройство вывода и громкость.') or ('не прозвучала: '..(V.reason or s))))
 end)
end
