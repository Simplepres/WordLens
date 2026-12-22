#!/usr/bin/env python3
"""A small WoW frame simulator: runs the real addon files and draws its windows to PNG.

Unlike the stub in test_lookup.py this one is strict: frames have real sizes, anchors, text
widths (from the addon's own fonts), scripts, strata and alpha; calling a method that the
simulator does not know raises an error, and so does reading an unknown global that looks
like one of the addon's own names. Timers run on a virtual clock.

    from wowsim import Sim
    s = Sim(); s.login(); s.L.toggleBook(); s.run(1); s.shot('/tmp/book.png', s.L.book)
"""
import os
import re
import sys

from lupa.lua51 import LuaRuntime
from PIL import Image, ImageDraw, ImageFont

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.join(REPO, 'WordLens')

LUA = r'''
local measure, SCREENW, SCREENH = ...
SIM = {frames = {}, timers = {}, now = 1000, spoken = {}, chat = {}, unknown = {}, mouse = {-100, -100}, all = {}}
local M = {}          -- methods of every object
local textOnly = {GetStringWidth = 1, GetStringHeight = 1, GetUnboundedStringWidth = 1, SetText = 1, SetFont = 1, GetText = 1, SetWordWrap = 1}
local mt = {__index = function(t, k) local m = M[k]; if m and textOnly[k] and (rawget(t, '_kind') == 'Texture' or rawget(t, '_kind') == 'Frame') then return nil end; if m then return m end
  if type(k) == 'string' and k:match('^[SGIEDRHPUC][a-z]+[A-Z]') then SIM.unknown[k] = (SIM.unknown[k] or 0) + 1; return nil end end}
local function new(kind, parent, name)
  local o = setmetatable({_kind = kind, _parent = parent, _points = {}, _w = 0, _h = 0, _shown = true, _alpha = 1, _scale = 1,
    _scripts = {}, _kids = {}, _regions = {}, _level = parent and (parent._level or 0) + 1 or 0, _name = name, _enabled = true}, mt)
  SIM.all[#SIM.all + 1] = o
  if name then _G[name] = o end
  return o
end
SIM.new = new
function CreateFrame(kind, name, parent)
  local f = new(kind, parent, name)
  if parent then parent._kids[#parent._kids + 1] = f end
  SIM.frames[#SIM.frames + 1] = f
  if kind == 'EditBox' then f._text = ''; f._font = {'', 12}; f._color = {1, 1, 1, 1}; f._just = 'LEFT'; f._ins = {0, 0, 0, 0} end
  return f
end
local function fire(f, n, ...) local h = f._scripts[n]; if h then h(f, ...) end
  for _, g in ipairs(f._hooks and f._hooks[n] or {}) do g(f, ...) end end
SIM.fire = fire
-- geometry -------------------------------------------------------------------------
local P = {TOPLEFT = {0, 1}, TOP = {.5, 1}, TOPRIGHT = {1, 1}, LEFT = {0, .5}, CENTER = {.5, .5}, RIGHT = {1, .5}, BOTTOMLEFT = {0, 0}, BOTTOM = {.5, 0}, BOTTOMRIGHT = {1, 0}}
local rect
local function scale(o) local s = 1; while o do s = s * (o._scale or 1); o = o._parent end return s end
local function natural(o)
  local w, h = o._w, o._h
  if o._kind == 'FontString' then
    local tw, th = measure(o, w > 0 and w or nil)
    if w == 0 then w = tw end
    if h == 0 then h = th end
  end
  return w, h
end
-- left, bottom, width, height in screen units
function rect(o, depth)
  if o == UIParent then return 0, 0, SCREENW, SCREENH end
  depth = (depth or 0) + 1; if depth > 60 then error('anchor loop') end
  local s = scale(o)
  local xs, ys = {}, {}
  if #o._points == 0 then return nil end
  for _, p in ipairs(o._points) do
    local rl, rb, rw, rh = rect(p[2] or o._parent or UIParent, depth)
    if not rl then return nil end
    local a, r = P[p[1]], P[p[3]]
    xs[a[1]] = rl + rw * r[1] + p[4] * s; ys[a[2]] = rb + rh * r[2] + p[5] * s
  end
  local w, h
  if xs[0] and xs[1] then w = xs[1] - xs[0] elseif xs[0] and xs[.5] then w = (xs[.5] - xs[0]) * 2 end
  if ys[0] and ys[1] then h = ys[1] - ys[0] end
  if o._kind == 'FontString' and w and o._h == 0 and not h then local _, th = measure(o, w / s); h = th * s end
  local nw, nh = natural(o)
  w = w or nw * s; h = h or nh * s
  local l = xs[0] or (xs[1] and xs[1] - w) or (xs[.5] - w / 2)
  local b = ys[0] or (ys[1] and ys[1] - h) or (ys[.5] - h / 2)
  return l, b, w, h
end
SIM.rect = rect; SIM.scale = scale
local function visible(o) while o do if not o._shown then return false end o = o._parent end return true end
SIM.visible = visible
-- methods --------------------------------------------------------------------------
function M:SetPoint(p, a, b, c, d)
  local rel, rp, x, y
  if type(a) == 'number' then x, y = a, b
  elseif type(a) == 'table' then rel = a; if type(b) == 'number' then x, y = b, c else rp, x, y = b, c, d end
  elseif type(a) == 'string' then rp, x, y = a, b, c
  else rp, x, y = b, c, d end
  assert(P[p], 'bad point ' .. tostring(p)); assert(rel ~= self, 'anchored to itself')
  for i, q in ipairs(self._points) do if q[1] == p then table.remove(self._points, i) break end end
  self._points[#self._points + 1] = {p, rel, rp or p, x or 0, y or 0}
end
function M:ClearAllPoints() self._points = {} end
function M:SetAllPoints(r) self._points = {{'TOPLEFT', r, 'TOPLEFT', 0, 0}, {'BOTTOMRIGHT', r, 'BOTTOMRIGHT', 0, 0}} end
function M:GetPoint(i) local p = self._points[i or 1]; if p then return p[1], p[2], p[3], p[4], p[5] end end
function M:GetNumPoints() return #self._points end
function M:SetSize(w, h) self:SetWidth(w); self:SetHeight(h) end
function M:SetWidth(w) assert(type(w) == 'number'); local o = self._w; self._w = w; if o ~= w then fire(self, 'OnSizeChanged', w, self._h) end end
function M:SetHeight(h) assert(type(h) == 'number'); local o = self._h; self._h = h; if o ~= h then fire(self, 'OnSizeChanged', self._w, h) end end
function M:GetWidth() local _, _, w = rect(self); return w and w / scale(self) or self._w end
function M:GetHeight() local _, _, _, h = rect(self); return h and h / scale(self) or self._h end
function M:GetSize() return self:GetWidth(), self:GetHeight() end
function M:GetLeft() local l = rect(self); return l and l / scale(self) end
function M:GetRight() local l, _, w = rect(self); return l and (l + w) / scale(self) end
function M:GetBottom() local _, b = rect(self); return b and b / scale(self) end
function M:GetTop() local _, b, _, h = rect(self); return b and (b + h) / scale(self) end
function M:GetCenter() local l, b, w, h = rect(self); if l then local s = scale(self); return (l + w / 2) / s, (b + h / 2) / s end end
function M:GetRect() local l, b, w, h = rect(self); if l then local s = scale(self); return l / s, b / s, w / s, h / s end end
function M:SetScale(s) self._scale = s end
function M:GetScale() return self._scale end
function M:GetEffectiveScale() return scale(self) end
function M:SetAlpha(a) self._alpha = a end
function M:GetAlpha() return self._alpha end
local function tree(o, n) if o._shown then fire(o, n); for _, k in ipairs(o._kids) do tree(k, n) end end end
function M:Show() if not self._shown then self._shown = true; if visible(self) then tree(self, 'OnShow') end end end
function M:Hide() if self._shown then local v = visible(self); if v then for _, k in ipairs(self._kids) do tree(k, 'OnHide') end end self._shown = false; if v then fire(self, 'OnHide') end end end
function M:SetShown(b) if b then self:Show() else self:Hide() end end
function M:IsShown() return self._shown end
function M:IsVisible() return visible(self) end
function M:SetParent(p) if self._parent then for i, k in ipairs(self._parent._kids) do if k == self then table.remove(self._parent._kids, i) break end end end
  self._parent = p; if p then p._kids[#p._kids + 1] = self; self._level = p._level + 1 end end
function M:GetParent() return self._parent end
function M:GetChildren() return unpack(self._kids) end
function M:GetRegions() return unpack(self._regions) end
function M:GetNumRegions() return #self._regions end
function M:GetNumChildren() return #self._kids end
function M:GetName() return self._name end
function M:GetObjectType() return self._kind end
function M:IsObjectType(k) return self._kind == k end
function M:SetFrameStrata(s) self._strata = s end
function M:GetFrameStrata() local o = self; while o do if o._strata then return o._strata end o = o._parent end return 'MEDIUM' end
function M:SetFrameLevel(n) local d = n - self._level; self._level = n; for _, k in ipairs(self._kids) do k:SetFrameLevel(k._level + d) end end
function M:GetFrameLevel() return self._level end
function M:SetScript(n, f) self._scripts[n] = f end
function M:GetScript(n) return self._scripts[n] end
function M:HasScript() return true end
function M:HookScript(n, f) self._hooks = self._hooks or {}; self._hooks[n] = self._hooks[n] or {}; table.insert(self._hooks[n], f) end
function M:RegisterEvent(e) self._ev = self._ev or {}; self._ev[e] = true end
function M:UnregisterEvent(e) if self._ev then self._ev[e] = nil end end
function M:UnregisterAllEvents() self._ev = {} end
function M:IsMouseOver() local l, b, w, h = rect(self); if not l then return false end local x, y = SIM.mouse[1], SIM.mouse[2]; return x >= l and x <= l + w and y >= b and y <= b + h end
function M:Enable() self._enabled = true end
function M:Disable() self._enabled = false end
function M:SetEnabled(b) self._enabled = b and true or false end
function M:IsEnabled() return self._enabled end
function M:Click(btn) if self._enabled then fire(self, 'OnClick', btn or 'LeftButton') end end
for _, n in ipairs({'SetClampedToScreen', 'EnableMouse', 'SetMovable', 'SetResizable', 'SetResizeBounds', 'SetMinResize', 'RegisterForDrag', 'RegisterForClicks', 'StartMoving', 'StopMovingOrSizing',
  'StartSizing', 'EnableKeyboard', 'SetPropagateKeyboardInput', 'EnableMouseWheel', 'SetToplevel', 'Raise', 'Lower', 'SetHitRectInsets', 'SetUserPlaced', 'SetAutoFocus', 'SetMaxLetters', 'HighlightText',
  'SetMouseClickEnabled', 'SetMouseMotionEnabled', 'SetPropagateMouseClicks', 'SetPropagateMouseMotion', 'SetClampRectInsets', 'SetDontSavePosition', 'SetSnapToPixelGrid', 'SetTexelSnappingBias', 'SetMultiLine', 'SetCursorPosition', 'SetFlattensRenderLayers', 'SetIgnoreParentAlpha', 'SetIgnoreParentScale'}) do M[n] = function() end end
function M:IsMouseEnabled() return true end
function M:IsForbidden() return false end
function M:SetClipsChildren(b) self._clip = b end
-- regions
local function region(self, kind, layer, sub) local r = new(kind, self); r._layer = layer or 'ARTWORK'; r._sub = sub or 0; self._regions[#self._regions + 1] = r; return r end
function M:CreateTexture(n, layer, tpl, sub) local t = region(self, 'Texture', layer, sub); t._vc = {1, 1, 1, 1}; t._tc = {0, 1, 0, 1}; return t end
function M:CreateFontString(n, layer) local t = region(self, 'FontString', layer or 'OVERLAY'); t._text = ''; t._color = {1, 1, 1, 1}; t._just = 'CENTER'; t._justv = 'MIDDLE'; t._wrap = true; return t end
function M:SetDrawLayer(l, s) self._layer = l; self._sub = s or 0 end
function M:SetTexture(f, ...) self._tex = f; self._solid = nil end
function M:GetTexture() return self._tex end
function M:SetColorTexture(r, g, b, a) self._solid = {r, g, b, a or 1}; self._tex = nil end
function M:SetVertexColor(r, g, b, a) assert(r and g and b, 'colour'); self._vc = {r, g, b, a or 1} end
function M:SetTexCoord(...) local a = {...}; if #a == 4 then self._tc = a else self._tc = {a[1], a[5], a[2], a[4]} end end
function M:SetBlendMode(m) self._blend = m end
function M:SetGradient(o, a, b) self._grad = {o, a, b} end
function M:SetRotation(r) self._rot = r end
function M:SetDesaturated() end
function M:SetHorizTile() end
function M:SetVertTile() end
function M:AddMaskTexture(m) self._mask = m end
function M:CreateMaskTexture() local t = region(self, 'Mask'); return t end
function CreateColor(r, g, b, a) return {r = r, g = g, b = b, a = a or 1, GetRGBA = function(s) return s.r, s.g, s.b, s.a end} end
-- text
function M:SetFont(f, s, fl) assert(type(f) == 'string' and type(s) == 'number', 'SetFont'); self._font = {f, s, fl}; return true end
function M:GetFont() if self._nofile then return nil, self._font[2], '' end if self._font then return self._font[1], self._font[2], self._font[3] or '' end end
function M:SetFontObject(o) self._fobj = o; self._font = o and o._font and {unpack(o._font)} or self._font or {'', 12, ''} end
function M:GetFontObject() return self._fobj end
function M:SetTextScale(k) self._tsc = k end
function M:FindCharacterIndexAtCoordinate(x, y)
  local l, b, w, h = rect(self); local sc = scale(self); x, y = x * sc, y * sc
  if x < l or x > l + w or y < b or y > b + h then return 1, false end
  local i = SIM.letter(self, w / sc, (x - l) / sc, (b + h - y) / sc); return i, i ~= nil end
function M:SetText(t) assert(self._font or self._kind == 'EditBox' or self._tip or self._kind == 'Button', 'SetText before SetFont'); self._text = t ~= nil and tostring(t) or ''
  if self._kind == 'EditBox' then fire(self, 'OnTextChanged', false) end end
function M:SetFormattedText(f, ...) self:SetText(f:format(...)) end
function M:GetText() if self._kind == 'FontString' and self._text == '' then return nil end return self._text end
function M:SetTextColor(r, g, b, a) assert(r and g and b, 'colour'); self._color = {r, g, b, a or 1} end
function M:GetTextColor() return unpack(self._color) end
function M:SetShadowColor(r, g, b, a) self._shc = {r, g, b, a or 1} end
function M:SetShadowOffset(x, y) self._sho = {x, y} end
function M:SetJustifyH(j) self._just = j end
function M:SetJustifyV(j) self._justv = j end
function M:GetJustifyH() return self._just end
function M:GetJustifyV() return self._justv end
function M:GetSpacing() return self._sp or 0 end
function M:GetMaxLines() return self._max or 0 end
function M:CanWordWrap() return self._wrap ~= false end
function M:GetTextScale() return 1 end
function M:GetEffectiveAlpha() local a, o = 1, self; while o do a = a * o._alpha; o = o._parent end return a end
function M:SetWordWrap(b) self._wrap = b end
function M:SetNonSpaceWrap() end
function M:SetMaxLines(n) self._max = n end
function M:SetSpacing(n) self._sp = n end
function M:SetIndentedWordWrap() end
function M:GetStringWidth() return (measure(self, nil, true)) end
function M:GetUnboundedStringWidth() return (measure(self, nil, true)) end
function M:GetWrappedWidth() return (measure(self, self:GetWidth())) end
function M:GetStringHeight() local _, _, w = rect(self); w = w and w / scale(self) or (self._w > 0 and self._w or nil); local _, h = measure(self, w); return h end
function M:GetNumLines() local _, _, w = rect(self); local _, _, n = measure(self, w and w / scale(self)); return n end
function M:IsTruncated() return measure(self, nil, true) > self:GetWidth() + .5 end
-- button textures
for _, n in ipairs({'Normal', 'Pushed', 'Highlight', 'Disabled'}) do
  M['Set' .. n .. 'Texture'] = function(self, f) local t = self['_t' .. n] or self:CreateTexture(nil, n == 'Highlight' and 'HIGHLIGHT' or 'ARTWORK'); t:SetAllPoints(self); t:SetTexture(f); self['_t' .. n] = t end
  M['Get' .. n .. 'Texture'] = function(self) return self['_t' .. n] end
end
-- edit box
function M:SetTextInsets(a, b, c, d) self._ins = {a, b, c, d} end
function M:GetTextInsets() return unpack(self._ins) end
function M:SetFocus() if SIM.focus ~= self then if SIM.focus then SIM.focus:ClearFocus() end SIM.focus = self; fire(self, 'OnEditFocusGained') end end
function M:ClearFocus() if SIM.focus == self then SIM.focus = nil; fire(self, 'OnEditFocusLost') end end
function M:HasFocus() return SIM.focus == self end
function M:Insert(t) self:SetText(self._text .. t) end
-- scroll frame
function M:SetScrollChild(c) self._child = c end
function M:GetScrollChild() return self._child end
function M:SetVerticalScroll(v) self._vs = v end
function M:GetVerticalScroll() return self._vs or 0 end
-- animations: only the calls, nothing moves
function M:CreateAnimationGroup() local g = new('AnimationGroup', nil); return g end
function M:CreateAnimation(k) return new(k or 'Animation', nil) end
for _, n in ipairs({'Play', 'Stop', 'Finish', 'Pause', 'Restart', 'SetDuration', 'SetSmoothing', 'SetEndDelay', 'SetStartDelay', 'SetOrder', 'SetLooping', 'SetFromAlpha', 'SetToAlpha', 'SetScaleFrom', 'SetScaleTo', 'SetOrigin', 'SetOffset', 'SetToFinalAlpha', 'SetDegrees', 'SetTarget', 'SetChange'}) do M[n] = function() end end
function M:IsPlaying() return false end
-- tooltip
local function tip(name) local t = CreateFrame('GameTooltip', name, UIParent); t._shown = false; t._tip = true; t._font = {'', 12}; t._lines = {}
  t.SetOwner = function(s) s._lines = {} end; t.AddLine = function(s, x) s._lines[#s._lines + 1] = x end; t.AddDoubleLine = t.AddLine
  t.SetText = function(s, x) s._lines = {x} end; t.NumLines = function(s) return #s._lines end; t.GetUnit = function() end; t.GetItem = function() end; t.GetSpell = function() end; t.GetOwner = function() end; t.SetPadding = function() end; return t end
UIParent = new('Frame', nil, 'UIParent'); UIParent._w, UIParent._h = SCREENW, SCREENH; UIParent._strata = 'MEDIUM'; UIParent._level = 0
WorldFrame = new('Frame', nil, 'WorldFrame')
for _, n in ipairs({'GameTooltip', 'ItemRefTooltip', 'ShoppingTooltip1', 'ShoppingTooltip2'}) do tip(n) end
Minimap = CreateFrame('Frame', 'Minimap', UIParent); Minimap:SetSize(140, 140); Minimap:SetPoint('TOPRIGHT', -20, -20)
-- the client --------------------------------------------------------------------------
function GetLocale() return 'enUS' end
function GetTime() return SIM.now end
time = function(t) if t then return os.time(t) end return os.time() + math.floor(SIM.now - 1000) end
date = os.date; tinsert = table.insert; tremove = table.remove; format = string.format
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strtrim(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end
function strsplit(sep, s) local out, pos = {}, 1
  while true do local a, b = s:find(sep, pos, true); if not a then out[#out + 1] = s:sub(pos) break end out[#out + 1] = s:sub(pos, a - 1); pos = b + 1 end
  return unpack(out) end
function hooksecurefunc(a, b, c) local t, n, f = a, b, c; if type(a) == 'string' then t, n, f = _G, a, b end local o = t[n]; if o then t[n] = function(...) local r = {o(...)}; f(...); return unpack(r) end end end
-- errors that the addon catches itself are kept, so that a test can see them
local rawpcall = pcall
SIM.errors = {}
pcall = function(f, ...) local r = {rawpcall(f, ...)}; if not r[1] then SIM.errors[#SIM.errors + 1] = tostring(r[2]) end return unpack(r, 1, 12) end
debugprofilestop = function() return os.clock() * 1000 end
C_Timer = {After = function(d, f) SIM.timers[#SIM.timers + 1] = {SIM.now + d, f} end}
C_Timer.NewTicker = function(d, f) local t = {}; local function go() if not t.off then f(t); C_Timer.After(d, go) end end C_Timer.After(d, go); t.Cancel = function() t.off = true end return t end
C_Timer.NewTimer = function(d, f) local t = {}; C_Timer.After(d, function() if not t.off then f(t) end end); t.Cancel = function() t.off = true end return t end
UISpecialFrames, SlashCmdList = {}, {}
Enum = {}
function IsAltKeyDown() return SIM.alt end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return SIM.ctrl or false end
function IsMetaKeyDown() return false end
function IsMouseButtonDown(b) return SIM.down == b end
function GetCursorPosition() return SIM.mouse[1], SIM.mouse[2] end
function InCombatLockdown() return SIM.combat end
function UnitOnTaxi() return SIM.taxi end
function UnitName() return 'Tester' end
function UnitClass() return 'Paladin', 'PALADIN' end
function GetMouseFoci() return {} end
function GetMouseFocus() end
function EnumerateFrames(f) if not f then return SIM.frames[1] end for i, g in ipairs(SIM.frames) do if g == f then return SIM.frames[i + 1] end end end
function PlaySound() end
function PlaySoundFile() end
function GetBuildInfo() return '1.60.1', '1', '', 16001 end
function GetCVar() return '1' end
function GetQuestText() return '' end
function GetObjectiveText() return '' end
SIM.bind = {}
function GetBindingKey(a) for k, v in pairs(SIM.bind) do if v == a then return k end end end
function GetBindingAction(k) return SIM.bind[k] or '' end
function SetBinding(k, a) SIM.bind[k] = a return true end
function SaveBindings() SIM.saved = true end
function GetCurrentBindingSet() return 1 end
function IsKeyDown(k) return SIM.key == k end
function GetCurrentKeyBoardFocus() return SIM.focus end
function GetScreenWidth() return SCREENW end
function GetScreenHeight() return SCREENH end
DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) SIM.chat[#SIM.chat + 1] = m end}
print = function(...) SIM.chat[#SIM.chat + 1] = tostring((...)) end
C_VoiceChat = {GetTtsVoices = function() return SIM.voices or {{voiceID = 0, name = 'Samantha'}, {voiceID = 1, name = 'Milena'}, {voiceID = 2, name = 'Thomas'}} end,
  SpeakText = function(id, text, rate, volume, overlap)
    assert(type(id) == 'number' and type(text) == 'string' and type(rate) == 'number' and type(volume) == 'number', 'SpeakText arguments')
    SIM.spoken[#SIM.spoken + 1] = {id = id, text = text, rate = rate, volume = volume}
    local mode = SIM.ttsMode and SIM.ttsMode(id) or 'ok'
    if mode == 'ok' then C_Timer.After(.1, function() SIM.event('VOICE_CHAT_TTS_PLAYBACK_STARTED', 1, #SIM.spoken, 800) end); C_Timer.After(.9, function() SIM.event('VOICE_CHAT_TTS_PLAYBACK_FINISHED', 1, #SIM.spoken) end)
    elseif mode ~= 'silent' then C_Timer.After(.05, function() SIM.event('VOICE_CHAT_TTS_PLAYBACK_FAILED', #SIM.spoken, mode) end) end
  end, StopSpeakingText = function() SIM.stopped = (SIM.stopped or 0) + 1 end}
C_TTSSettings = {GetVoiceOptionID = function() return 0 end, GetSpeechRate = function() return 0 end, GetSpeechVolume = function() return 100 end}
function SIM.event(e, ...) for _, f in ipairs({unpack(SIM.frames)}) do if f._ev and f._ev[e] and f._scripts.OnEvent then f._scripts.OnEvent(f, e, ...) end end end
-- advance the clock: due timers, then OnUpdate of every visible frame
function SIM.run(sec, step)
  step = step or .05
  local stop = SIM.now + sec
  while SIM.now < stop - 1e-9 do
    SIM.now = SIM.now + step
    local due = {}
    for i = #SIM.timers, 1, -1 do if SIM.timers[i][1] <= SIM.now + 1e-9 then table.insert(due, 1, table.remove(SIM.timers, i)) end end
    table.sort(due, function(a, b) return a[1] < b[1] end)
    for _, t in ipairs(due) do t[2]() end
    for _, f in ipairs({unpack(SIM.frames)}) do if f._scripts.OnUpdate and visible(f) then f._scripts.OnUpdate(f, step) end end
  end
end
setmetatable(_G, {__index = function(_, k) if type(k) == 'string' and not SIM.quiet then SIM.nilreads = SIM.nilreads or {}; SIM.nilreads[k] = (SIM.nilreads[k] or 0) + 1 end end})
'''

STRATA = ['BACKGROUND', 'LOW', 'MEDIUM', 'HIGH', 'DIALOG', 'FULLSCREEN', 'FULLSCREEN_DIALOG', 'TOOLTIP']
LAYERS = ['BACKGROUND', 'BORDER', 'ARTWORK', 'OVERLAY', 'HIGHLIGHT']
SS = 2  # pixels per interface unit


class Sim:
    def __init__(self, w=1200, h=800):
        self.w, self.h = w, h
        self.fonts, self.images = {}, {}
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.eval('function(s) return assert(loadstring(s, "wowsim")) end')(LUA)(self.measure, w, h)
        self.g = self.lua.globals()
        self.sim = self.g.SIM
        self.sim.letter = self.letter
        self.L = self.lua.table()

    def load(self):
        for name in [l.strip() for l in open(os.path.join(ROOT, 'WordLens.toc'), encoding='utf-8') if l.strip().endswith('.lua')]:
            src = open(os.path.join(ROOT, name), encoding='utf-8').read()
            self.lua.eval('function(s, n) return assert(loadstring(s, n)) end')(src, '@' + name)('WordLens', self.L)

    def login(self, acc=None):
        if acc is not None:
            self.g.WordLensAccountDB = acc
        self.load()
        self.event('ADDON_LOADED', 'WordLens')
        self.event('PLAYER_LOGIN')
        self.event('PLAYER_ENTERING_WORLD', True, False)
        self.run(.2)

    def event(self, *a):
        self.sim.event(*a)

    def run(self, sec, step=.05):
        self.sim.run(sec, step)

    # text ------------------------------------------------------------------------------
    def font(self, path, size):
        key = (path, round(size * SS))
        if key not in self.fonts:
            p = os.path.join(REPO, *(path or '').replace('\\', '/').split('/')[2:])
            if not os.path.isfile(p):
                p = os.path.join(ROOT, 'Fonts', 'Geist-Regular.ttf')
            self.fonts[key] = ImageFont.truetype(p, max(4, round(size * SS)))
        return self.fonts[key]

    @staticmethod
    def runs(text):
        """[(text, colour or None)] from WoW colour codes; textures become a gap."""
        text = re.sub(r'\|T.-\|t|\|T.*?\|t', '   ', text)
        out, col = [], None
        for part in re.split(r'(\|c[0-9a-fA-F]{8}|\|r)', text):
            if part.startswith('|c') and len(part) == 10:
                col = tuple(int(part[i:i + 2], 16) for i in (4, 6, 8))
            elif part == '|r':
                col = None
            elif part:
                out.append((part, col))
        return out

    def lines(self, o, width):
        """Wrapped lines: each a list of (text, colour) runs; also widths in units."""
        text = o['_text'] or ''
        font = o['_font']
        f = self.font(font[1], font[2]) if font else self.font('', 12)
        wrap = o['_wrap'] is not False and width
        res = []
        for para in text.replace('\\n', '\n').split('\n'):
            words = []
            for t, c in self.runs(para):
                for w in re.findall(r'\s+|\S+', t):
                    words.append((w, c))
            cur, cw = [], 0
            i = 0
            while i < len(words):
                w, c = words[i]
                # a word glued from several coloured runs wraps as one
                j, group, gw = i, [], 0
                while j < len(words) and (j == i or (not w.isspace() and not words[j][0].isspace())):
                    group.append(words[j]); gw += f.getlength(words[j][0]) / SS; j += 1
                if wrap and cur and not w.isspace() and cw + gw > width + .5:
                    while cur and cur[-1][0].isspace():
                        cw -= f.getlength(cur.pop()[0]) / SS
                    res.append((cur, cw)); cur, cw = [], 0
                if not (w.isspace() and not cur and res):
                    cur += group; cw += gw
                i = j
            res.append((cur, cw))
        mx = o['_max']
        if mx and mx > 0 and len(res) > mx and width:
            res = res[:int(mx)]
            res[-1] = self.cut(res[-1][0] + [('…', None)], f, width)
        if o['_wrap'] is False and width:
            res = [self.cut(l, f, width) if lw > width + .5 else (l, lw) for l, lw in res]
        return res, f

    def cut(self, line, f, width):
        line = [r for r in line if r[0] != '…']
        dots = f.getlength('…') / SS
        out, w = [], 0
        for t, c in line:
            k = ''
            for ch in t:
                cw = f.getlength(ch) / SS
                if w + cw + dots > width:
                    out.append((k + '…', c))
                    return out, w + dots
                k += ch; w += cw
            out.append((k, c))
        return out + [('…', None)], w + dots

    def letter(self, o, width, x, y):
        """1-based index of the letter at x, y (units from the top left), as the client finds it."""
        ls, f = self.lines(o, width)
        text = o['_text']; pos = 0; step = o['_font'][2] + (o['_sp'] or 0)
        for n, (line, lw) in enumerate(ls):
            s = ''.join(t for t, _ in line).rstrip()
            pos = text.index(s, pos) if s else pos
            if n == int(y // step):
                for i in range(len(s)):
                    if f.getlength(s[:i + 1]) / SS >= x:
                        return pos + i + 1
                return None
            pos += len(s)

    def measure(self, o, width=None, unbounded=False):
        if not o['_text']:
            return (0, 0, 0)
        ls, f = self.lines(o, None if unbounded else width)
        size = o['_font'][2] if o['_font'] else 12
        n = len(ls)
        return (max(w for _, w in ls), n * size + (n - 1) * (o['_sp'] or 0), n)

    # drawing ---------------------------------------------------------------------------
    def image(self, path):
        if path not in self.images:
            p = os.path.join(REPO, *str(path).replace('\\', '/').split('/')[2:])
            for q in (p, p + '.tga', p + '.blp'):
                if os.path.isfile(q):
                    self.images[path] = Image.open(q).convert('RGBA')
                    break
            else:
                self.images[path] = None
        return self.images[path]

    def shot(self, out, *frames, pad=24, bg=(74, 72, 40)):
        """Draw the given frames (whole trees) cropped to them; None = everything."""
        W, H = self.w * SS, self.h * SS
        canvas = Image.new('RGBA', (W, H), bg + (255,))
        items = []
        order = [0]

        def walk(f, alpha, strata, clip):
            if not f['_shown']:
                return
            strata = f['_strata'] or strata
            alpha *= f['_alpha']
            order[0] += 1
            fo = order[0]
            if f['_clip'] or f['_kind'] == 'ScrollFrame':
                clip = f
            for i, r in enumerate(f['_regions'].values()):
                if r['_shown'] and r['_kind'] != 'Mask' and r['_layer'] != 'HIGHLIGHT':
                    items.append(((STRATA.index(strata), f['_level'], LAYERS.index(r['_layer']), r['_sub'], fo, i), r, alpha * r['_alpha'], clip))
            if f['_kind'] == 'EditBox' and f['_text']:
                items.append(((STRATA.index(strata), f['_level'], 3, 0, fo, 999), f, alpha, clip))
            for k in f['_kids'].values():
                walk(k, alpha, strata, clip)
        roots = frames or [self.g.UIParent]
        for f in roots:
            walk(f, 1, f.GetFrameStrata(f), None)
        for _, r, a, clip in sorted(items, key=lambda t: t[0]):
            self.draw(canvas, r, a, clip)
        if frames:
            bs = [self.sim.rect(f) for f in frames]
            l = min(b[0] for b in bs) - pad; b_ = min(b[1] for b in bs) - pad
            r_ = max(b[0] + b[2] for b in bs) + pad; t = max(b[1] + b[3] for b in bs) + pad
            canvas = canvas.crop((round(l * SS), round((self.h - t) * SS), round(r_ * SS), round((self.h - b_) * SS)))
        canvas.convert('RGB').save(out)
        return out

    def draw(self, canvas, r, alpha, clip):
        if alpha <= 0:
            return
        q = self.sim.rect(r)
        if not isinstance(q, tuple) or q[0] is None:
            return
        l, b, w, h = q
        s = self.sim.scale(r)
        x0, y0, x1, y1 = round(l * SS), round((self.h - b - h) * SS), round((l + w) * SS), round((self.h - b) * SS)
        if x1 <= x0 or y1 <= y0:
            return
        if r['_kind'] in ('FontString', 'EditBox'):
            layer = Image.new('RGBA', canvas.size, (0, 0, 0, 0)) if clip else None
            self.text(layer or canvas, r, l, b, w, h, s, alpha)
            if clip:
                cl, cb, cw, ch = self.sim.rect(clip)
                box = (round(cl * SS), round((self.h - cb - ch) * SS), round((cl + cw) * SS), round((self.h - cb) * SS))
                canvas.alpha_composite(layer.crop(box), box[:2])
            return
        size = (x1 - x0, y1 - y0)
        if r['_solid']:
            c = r['_solid']
            im = Image.new('RGBA', size, tuple(round(255 * min(1, c[i])) for i in (1, 2, 3)) + (255,))
            va = c[4]
            vc = r['_vc']
            va *= vc[4]
        elif r['_tex']:
            src = self.image(r['_tex'])
            if src is None:
                im = Image.new('RGBA', size, (120, 110, 90, 255)); va = 1
            else:
                tc = r['_tc']; W, H = src.size
                u0, u1, v0, v1 = tc[1], tc[2], tc[3], tc[4]
                box = (min(u0, u1) * W, min(v0, v1) * H, max(u0, u1) * W, max(v0, v1) * H)
                im = src.resize(size, Image.BILINEAR, box=box)
                vc = r['_vc']; va = vc[4]
                if tuple(vc[i] for i in (1, 2, 3)) != (1, 1, 1):
                    ch = im.split()
                    im = Image.merge('RGBA', [ch[i].point(lambda v, m=vc[i + 1]: round(v * min(1, m))) for i in range(3)] + [ch[3]])
        else:
            return
        g = r['_grad']
        if g:
            n = 64
            ramp = Image.new('RGBA', (1, n) if g[1] == 'VERTICAL' else (n, 1))
            for i in range(n):
                k = i / (n - 1)
                if g[1] == 'VERTICAL':
                    k = 1 - k
                col = tuple(round(255 * (g[2][c] + (g[3][c] - g[2][c]) * k)) for c in 'rgba')
                ramp.putpixel((0, i) if g[1] == 'VERTICAL' else (i, 0), col)
            ramp = ramp.resize(size, Image.BILINEAR)
            from PIL import ImageChops
            im = ImageChops.multiply(im, ramp)
        a = va * alpha
        if a < .999:
            ch = im.split()
            im.putalpha(ch[3].point(lambda v: round(v * a)))
        box = [max(0, x0), max(0, y0), min(canvas.width, x1), min(canvas.height, y1)]
        if clip:
            cl, cb, cw, ch_ = self.sim.rect(clip)
            box = [max(box[0], round(cl * SS)), max(box[1], round((self.h - cb - ch_) * SS)), min(box[2], round((cl + cw) * SS)), min(box[3], round((self.h - cb) * SS))]
        if box[2] <= box[0] or box[3] <= box[1]:
            return
        canvas.alpha_composite(im.crop((box[0] - x0, box[1] - y0, box[2] - x0, box[3] - y0)), (box[0], box[1]))

    def text(self, canvas, o, l, b, w, h, s, alpha):
        if not o['_text']:
            return
        if o['_kind'] == 'EditBox':
            i = o['_ins']; l += i[1] * s; w -= (i[1] + i[2]) * s
        ls, f = self.lines(o, w / s)
        if s != 1:
            f = self.font(o['_font'][1], o['_font'][2] * s)
        size = o['_font'][2]
        step = (size + (o['_sp'] or 0)) * s
        total = len(ls) * size * s + (len(ls) - 1) * (o['_sp'] or 0) * s
        v = o['_justv'] or 'MIDDLE'
        top = self.h - b - h + (0 if v == 'TOP' else (h - total) if v == 'BOTTOM' else (h - total) / 2)
        layer = Image.new('RGBA', canvas.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        base = tuple(round(255 * min(1, o['_color'][i])) for i in (1, 2, 3))
        al = round(255 * alpha * o['_color'][4])
        asc = f.getmetrics()
        for n, (line, lw) in enumerate(ls):
            lw *= s
            x = l + (0 if o['_just'] == 'LEFT' else (w - lw) if o['_just'] == 'RIGHT' else (w - lw) / 2)
            y = (top + n * step + size * s / 2) * SS
            for t, c in line:
                if o['_shc'] and o['_sho']:
                    sh = o['_shc']
                    d.text((x * SS + o['_sho'][1] * SS, y - o['_sho'][2] * SS), t, font=f, fill=tuple(round(255 * sh[i]) for i in (1, 2, 3)) + (round(al * sh[4]),), anchor='lm')
                d.text((x * SS, y), t, font=f, fill=(c or base) + (al,), anchor='lm')
                x += f.getlength(t) / SS
        canvas.alpha_composite(layer)
